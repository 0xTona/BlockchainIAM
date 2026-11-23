// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessManaged} from "@openzeppelin/contracts/access/manager/AccessManaged.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {BaseTransactionGuard, ITransactionGuard} from "@safe-global/safe-smart-account/contracts/base/GuardManager.sol";
import {BaseModuleGuard, IModuleGuard} from "@safe-global/safe-smart-account/contracts/base/ModuleManager.sol";
import {IERC165} from "@safe-global/safe-smart-account/contracts/interfaces/IERC165.sol";
import {Enum} from "@safe-global/safe-smart-account/contracts/libraries/Enum.sol";
import {IDAOAccessManager} from "../interfaces/IDAOAccessManager.sol";
import {Roles} from "../iam/Roles.sol";

/**
 * @title TreasurySafetyGuard
 * @notice Layer-4 Independent Safety Guard implementing BOTH Safe v1.5 `ITransactionGuard` (0xe6d7a83a)
 *         and `IModuleGuard` (0x58401ed8).
 *
 *         Enforces 4 hard invariants that CANNOT be bypassed even by a buggy or compromised Safe Module:
 *         1. No Module DELEGATECALL (`ModuleDelegateCallForbidden`)
 *         2. No Module Self-Mutation (`to == safeVault` -> `ModuleCannotMutateSafe`)
 *         3. Emergency Freeze & Hard Single-Tx Cap (`EmergencyFrozen` / `HardSingleTxCapExceeded`)
 *         4. Post-Execution Reserve Floor (`safeVault.balance >= minEthReserve` & monitored ERC-20 floors)
 */
contract TreasurySafetyGuard is AccessManaged, BaseTransactionGuard, BaseModuleGuard {
    uint256 public constant MAX_MONITORED_TOKENS = 16;

    address public immutable safeVault;

    bool public emergencyFrozen;
    bool public multisigEmergencyBypass;
    uint256 public hardSingleTxCap;
    uint256 public minEthReserve;

    mapping(address token => uint256 minReserve) public minTokenReserve;
    mapping(address token => bool) private _isMonitoredToken;
    address[] public monitoredTokens;

    error InvalidSafeVault();
    error OnlySafeVault();
    error ModuleDelegateCallForbidden();
    error ModuleCannotMutateSafe();
    error EmergencyFrozen();
    error HardSingleTxCapExceeded(uint256 value, uint256 cap);
    error ReserveFloorBreached(address asset, uint256 balanceAfter, uint256 minFloor);
    error TooManyMonitoredTokens();
    error UnauthorizedFreezeAction(address caller);

    event EmergencyFreezeUpdated(bool frozen, address indexed actor, bytes32 reasonHash);
    event MultisigEmergencyBypassUpdated(bool enabled, address indexed actor);
    event HardSingleTxCapUpdated(uint256 newCap);
    event MinEthReserveUpdated(uint256 newMinReserve);
    event MinTokenReserveUpdated(address indexed token, uint256 newMinReserve);

    modifier onlySafe() {
        if (msg.sender != safeVault) revert OnlySafeVault();
        _;
    }

    constructor(
        address initialAuthority,
        address safeVault_,
        uint256 hardSingleTxCap_,
        uint256 minEthReserve_
    ) AccessManaged(initialAuthority) {
        if (safeVault_ == address(0)) revert InvalidSafeVault();
        safeVault = safeVault_;
        hardSingleTxCap = hardSingleTxCap_;
        minEthReserve = minEthReserve_;
    }

    // =========================================================================
    //                        IERC165 DUAL GUARD SUPPORT
    // =========================================================================

    function supportsInterface(
        bytes4 interfaceId
    ) external view virtual override(BaseTransactionGuard, BaseModuleGuard) returns (bool) {
        return
            interfaceId == type(ITransactionGuard).interfaceId || // 0xe6d7a83a
            interfaceId == type(IModuleGuard).interfaceId || // 0x58401ed8
            interfaceId == type(IERC165).interfaceId; // 0x01ffc9a7
    }

    // =========================================================================
    //                   SAFE v1.5 IModuleGuard (MODULE PATH)
    // =========================================================================

    function checkModuleTransaction(
        address to,
        uint256 value,
        bytes memory data,
        Enum.Operation operation,
        address module
    ) external view override onlySafe returns (bytes32 moduleTxHash) {
        // Invariant 1: Never allow DELEGATECALL from any Safe Module
        if (operation == Enum.Operation.DelegateCall) {
            revert ModuleDelegateCallForbidden();
        }
        // Invariant 2: Never allow a Module to call back into Safe itself (no owner/module/guard mutation)
        if (to == safeVault) {
            revert ModuleCannotMutateSafe();
        }
        // Invariant 3: Emergency Freeze & Hard Single-Tx ETH Cap
        if (emergencyFrozen) {
            revert EmergencyFrozen();
        }
        if (value > hardSingleTxCap) {
            revert HardSingleTxCapExceeded(value, hardSingleTxCap);
        }

        return keccak256(abi.encode(to, value, keccak256(data), operation, module, block.number));
    }

    function checkAfterModuleExecution(bytes32, bool) external view override onlySafe {
        // Invariant 4: Atomic Post-Execution Reserve Floor verification
        _verifyReserveFloors();
    }

    // =========================================================================
    //                SAFE v1.5 ITransactionGuard (MULTISIG PATH)
    // =========================================================================

    function checkTransaction(
        address to,
        uint256 value,
        bytes memory,
        Enum.Operation operation,
        uint256,
        uint256,
        uint256,
        address,
        address payable,
        bytes memory,
        address
    ) external view override onlySafe {
        // Safe Multi-sig self-calls (owner/module/guard management), guard configuration (e.g. unfreeze),
        // and AccessManager administration are always permitted so Multi-sig can never deadlock recovery.
        if (to == safeVault || to == address(this) || to == authority()) {
            return;
        }
        if (operation == Enum.Operation.DelegateCall && !multisigEmergencyBypass) {
            revert ModuleDelegateCallForbidden();
        }
        if (emergencyFrozen && !multisigEmergencyBypass) {
            revert EmergencyFrozen();
        }
        if (!multisigEmergencyBypass && value > hardSingleTxCap) {
            revert HardSingleTxCapExceeded(value, hardSingleTxCap);
        }
    }

    function checkAfterExecution(bytes32, bool) external view override onlySafe {
        // Enforce reserve floor on Multi-sig transactions unless explicitly in Multi-sig emergency bypass mode
        if (!multisigEmergencyBypass) {
            _verifyReserveFloors();
        }
    }

    // =========================================================================
    //                      GUARD ADMINISTRATION CONTROLS
    // =========================================================================

    /**
     * @notice Enables or disables emergency freeze.
     *         - Freezing (`frozen == true`): immediate for GUARDIAN_ROLE or ADMIN_ROLE.
     *         - Unfreezing (`frozen == false`): strictly ADMIN_ROLE only.
     */
    function setEmergencyFreeze(bool frozen, bytes32 reasonHash) external {
        IDAOAccessManager am = IDAOAccessManager(authority());
        address caller = _msgSender();
        (bool isAdmin, ) = am.hasRole(Roles.ADMIN_ROLE, caller);

        if (frozen) {
            (bool isGuardian, ) = am.hasRole(Roles.GUARDIAN_ROLE, caller);
            if (!isAdmin && !isGuardian) {
                revert UnauthorizedFreezeAction(caller);
            }
        } else {
            if (!isAdmin) {
                revert UnauthorizedFreezeAction(caller);
            }
        }

        emergencyFrozen = frozen;
        emit EmergencyFreezeUpdated(frozen, caller, reasonHash);
    }

    function setMultisigEmergencyBypass(bool enabled) external restricted {
        multisigEmergencyBypass = enabled;
        emit MultisigEmergencyBypassUpdated(enabled, _msgSender());
    }

    function setHardSingleTxCap(uint256 newCap) external restricted {
        hardSingleTxCap = newCap;
        emit HardSingleTxCapUpdated(newCap);
    }

    function setMinEthReserve(uint256 newMinReserve) external restricted {
        minEthReserve = newMinReserve;
        emit MinEthReserveUpdated(newMinReserve);
    }

    function setMinTokenReserve(address token, uint256 newMinReserve) external restricted {
        if (token == address(0)) revert InvalidSafeVault();
        if (!_isMonitoredToken[token] && newMinReserve > 0) {
            if (monitoredTokens.length >= MAX_MONITORED_TOKENS) {
                revert TooManyMonitoredTokens();
            }
            _isMonitoredToken[token] = true;
            monitoredTokens.push(token);
        }
        minTokenReserve[token] = newMinReserve;
        emit MinTokenReserveUpdated(token, newMinReserve);
    }

    function monitoredTokenCount() external view returns (uint256) {
        return monitoredTokens.length;
    }

    // =========================================================================
    //                             INTERNAL HELPERS
    // =========================================================================

    function _verifyReserveFloors() internal view {
        uint256 ethBal = safeVault.balance;
        if (ethBal < minEthReserve) {
            revert ReserveFloorBreached(address(0), ethBal, minEthReserve);
        }

        uint256 len = monitoredTokens.length;
        for (uint256 i = 0; i < len; ++i) {
            address token = monitoredTokens[i];
            uint256 floor = minTokenReserve[token];
            if (floor > 0) {
                uint256 bal = IERC20(token).balanceOf(safeVault);
                if (bal < floor) {
                    revert ReserveFloorBreached(token, bal, floor);
                }
            }
        }
    }
}
