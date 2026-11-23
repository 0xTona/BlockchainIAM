// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessManaged} from "@openzeppelin/contracts/access/manager/AccessManaged.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ISafe} from "@safe-global/safe-smart-account/contracts/interfaces/ISafe.sol";
import {Enum} from "@safe-global/safe-smart-account/contracts/libraries/Enum.sol";
import {IDAOAccessManager} from "../interfaces/IDAOAccessManager.sol";

/**
 * @title TreasuryPolicyModule
 * @notice Layer-3 Policy Enforcement Point (PEP) + Safe v1.5 Module.
 *         - Inherits OpenZeppelin AccessManaged (`restricted` ONLY on `external` functions; no Multicall).
 *         - Enforces PeriodicAllowance (Zodiac Roles inspired) & recipient whitelist before invoking
 *           `Safe.execTransactionFromModule(..., Enum.Operation.Call)` under CEI + ReentrancyGuard.
 *         - Atomically consumes finite-use role grants (`consumeRoleUse`) and writes every disbursement
 *           to DAOAccessManager's AuditTrailBase (`recordTreasuryDisbursement`).
 */
contract TreasuryPolicyModule is AccessManaged, ReentrancyGuard {
    /// @notice Packed into 2 EVM storage slots (Slot 0: maxPerPeriod + spentInPeriod; Slot 1: maxSingleTx + periodSeconds + periodStart)
    struct PeriodicAllowance {
        uint128 maxPerPeriod;
        uint128 spentInPeriod;
        uint128 maxSingleTx;
        uint48 periodSeconds;
        uint48 periodStart;
    }

    ISafe public immutable safeVault;

    /// @notice token == address(0) denotes native ETH
    mapping(address token => PeriodicAllowance) public allowances;
    mapping(address recipient => bool) public whitelistedRecipients;

    error InvalidSafeVault();
    error InvalidRecipient();
    error InvalidToken();
    error InvalidAmount();
    error InvalidAllowanceConfig();
    error RecipientNotWhitelisted(address recipient);
    error AllowanceNotConfigured(address token);
    error SingleTxCapExceeded(uint256 requested, uint256 maxSingleTx);
    error PeriodAllowanceExceeded(uint256 requested, uint256 remaining);
    error SafeModuleExecutionFailed();

    event AllowanceUpdated(
        address indexed token,
        uint128 maxPerPeriod,
        uint128 maxSingleTx,
        uint48 periodSeconds
    );
    event RecipientWhitelistUpdated(address indexed recipient, bool allowed);

    constructor(address initialAuthority, address safeVault_) AccessManaged(initialAuthority) {
        if (safeVault_ == address(0)) revert InvalidSafeVault();
        safeVault = ISafe(payable(safeVault_));
    }

    // =========================================================================
    //                        TREASURY OPERATIONS (PEP)
    // =========================================================================

    /**
     * @notice Disburses native ETH from the Safe vault to a whitelisted recipient within PeriodicAllowance.
     */
    function disburseETH(
        address payable recipient,
        uint256 amount,
        bytes32 reasonHash
    ) external restricted nonReentrant {
        if (recipient == address(0)) revert InvalidRecipient();
        if (amount == 0) revert InvalidAmount();
        if (!whitelistedRecipients[recipient]) revert RecipientNotWhitelisted(recipient);

        // Effects BEFORE interaction (CEI)
        _consumeAllowance(address(0), amount);

        // Interaction: Safe executes CALL only (verified by TreasurySafetyGuard IModuleGuard)
        bool success = safeVault.execTransactionFromModule(recipient, amount, "", Enum.Operation.Call);
        if (!success) revert SafeModuleExecutionFailed();

        _recordDisbursement(address(0), recipient, amount, msg.sig, reasonHash);
    }

    /**
     * @notice Disburses an ERC-20 token from the Safe vault to a whitelisted recipient within PeriodicAllowance.
     */
    function disburseERC20(
        address token,
        address recipient,
        uint256 amount,
        bytes32 reasonHash
    ) external restricted nonReentrant {
        if (token == address(0)) revert InvalidToken();
        if (recipient == address(0)) revert InvalidRecipient();
        if (amount == 0) revert InvalidAmount();
        if (!whitelistedRecipients[recipient]) revert RecipientNotWhitelisted(recipient);

        // Effects BEFORE interaction (CEI)
        _consumeAllowance(token, amount);

        bytes memory transferCall = abi.encodeCall(IERC20.transfer, (recipient, amount));
        (bool success, bytes memory returnData) = safeVault.execTransactionFromModuleReturnData(
            token,
            0,
            transferCall,
            Enum.Operation.Call
        );
        if (!success || (returnData.length > 0 && !abi.decode(returnData, (bool)))) {
            revert SafeModuleExecutionFailed();
        }

        _recordDisbursement(token, recipient, amount, msg.sig, reasonHash);
    }

    // =========================================================================
    //                         POLICY MANAGEMENT (PEP)
    // =========================================================================

    /**
     * @notice Configures periodic spending allowance for ETH (`token == address(0)`) or an ERC-20 token.
     */
    function setAllowance(
        address token,
        uint128 maxPerPeriod,
        uint128 maxSingleTx,
        uint48 periodSeconds
    ) external restricted {
        if (periodSeconds == 0 || maxSingleTx > maxPerPeriod) {
            revert InvalidAllowanceConfig();
        }

        PeriodicAllowance storage a = allowances[token];
        a.maxPerPeriod = maxPerPeriod;
        a.maxSingleTx = maxSingleTx;
        a.periodSeconds = periodSeconds;

        // Reset period start if uninitialized or expired; keep spentInPeriod intact within active period
        // to prevent resetting budget mid-period by re-calling setAllowance.
        if (a.periodStart == 0 || block.timestamp >= uint256(a.periodStart) + uint256(a.periodSeconds)) {
            a.periodStart = uint48(block.timestamp);
            a.spentInPeriod = 0;
        }

        emit AllowanceUpdated(token, maxPerPeriod, maxSingleTx, periodSeconds);
    }

    /**
     * @notice Adds or removes a recipient from the treasury disbursement whitelist.
     */
    function setWhitelistedRecipient(address recipient, bool allowed) external restricted {
        if (recipient == address(0)) revert InvalidRecipient();
        whitelistedRecipients[recipient] = allowed;
        emit RecipientWhitelistUpdated(recipient, allowed);
    }

    // =========================================================================
    //                                  VIEWS
    // =========================================================================

    function remainingAllowance(address token) external view returns (uint256) {
        PeriodicAllowance memory a = allowances[token];
        if (a.periodSeconds == 0) return 0;
        if (block.timestamp >= uint256(a.periodStart) + uint256(a.periodSeconds)) {
            return a.maxPerPeriod;
        }
        return a.spentInPeriod >= a.maxPerPeriod ? 0 : uint256(a.maxPerPeriod - a.spentInPeriod);
    }

    // =========================================================================
    //                            INTERNAL OVERRIDES
    // =========================================================================

    /**
     * @dev Extends OpenZeppelin AccessManaged._checkCanCall to atomically decrement
     *      finite `usesRemaining` before the restricted function body executes (CEI).
     */
    function _checkCanCall(address caller, bytes calldata data) internal virtual override {
        super._checkCanCall(caller, data);
        IDAOAccessManager(authority()).consumeRoleUse(caller, bytes4(data[0:4]));
    }

    function _consumeAllowance(address token, uint256 amount) internal {
        PeriodicAllowance storage a = allowances[token];
        if (a.periodSeconds == 0) revert AllowanceNotConfigured(token);
        if (amount > a.maxSingleTx) revert SingleTxCapExceeded(amount, a.maxSingleTx);

        if (block.timestamp >= uint256(a.periodStart) + uint256(a.periodSeconds)) {
            a.periodStart = uint48(block.timestamp);
            a.spentInPeriod = 0;
        }

        uint256 remaining = a.spentInPeriod >= a.maxPerPeriod ? 0 : uint256(a.maxPerPeriod - a.spentInPeriod);
        if (amount > remaining) {
            revert PeriodAllowanceExceeded(amount, remaining);
        }

        // casting to 'uint128' is safe because `amount <= a.maxSingleTx` and `a.maxSingleTx` is `uint128`
        // forge-lint: disable-next-line(unsafe-typecast)
        a.spentInPeriod += uint128(amount);
    }

    function _recordDisbursement(
        address token,
        address recipient,
        uint256 amount,
        bytes4 selector,
        bytes32 reasonHash
    ) internal {
        IDAOAccessManager am = IDAOAccessManager(authority());
        address sender = _msgSender();
        address spender = sender == address(am) ? am.currentExecutor() : sender;
        uint64 roleId = am.getTargetFunctionRole(address(this), selector);
        am.recordTreasuryDisbursement(token, recipient, spender, amount, roleId, reasonHash);
    }
}
