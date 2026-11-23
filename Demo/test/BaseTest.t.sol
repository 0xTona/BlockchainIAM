// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {SafeL2} from "@safe-global/safe-smart-account/contracts/SafeL2.sol";
import {SafeProxyFactory} from "@safe-global/safe-smart-account/contracts/proxies/SafeProxyFactory.sol";
import {Enum} from "@safe-global/safe-smart-account/contracts/libraries/Enum.sol";

import {GovernanceToken} from "../src/governance/GovernanceToken.sol";
import {LinearVotingDAO} from "../src/governance/LinearVotingDAO.sol";
import {DAOAccessManager} from "../src/iam/DAOAccessManager.sol";
import {Roles} from "../src/iam/Roles.sol";
import {TreasuryPolicyModule} from "../src/treasury/TreasuryPolicyModule.sol";
import {TreasurySafetyGuard} from "../src/treasury/TreasurySafetyGuard.sol";
import {MockERC20} from "../src/mocks/MockERC20.sol";

/**
 * @title BaseTest
 * @notice Shared fixture deploying the full 4-layer DAO Treasury IAM architecture:
 *         Layer 1: GovernanceToken (ERC20Votes) + LinearVotingDAO
 *         Layer 2: DAOAccessManager (OpenZeppelin AccessManager + RoleGrantExt + SoD + AuditTrailBase)
 *         Layer 3: TreasuryPolicyModule (OpenZeppelin AccessManaged + Safe Module)
 *         Layer 4: Safe Smart Account v1.5 (3-of-5 Multi-sig) + TreasurySafetyGuard (ITransactionGuard + IModuleGuard)
 */
abstract contract BaseTest is Test {
    // Safe 3-of-5 owners (sorted by address for Safe ECDSA signature verification)
    uint256[] internal ownerPks;
    address[] internal safeOwners;

    // Protocol contracts
    SafeL2 internal safeSingleton;
    SafeProxyFactory internal safeFactory;
    SafeL2 internal safe;

    GovernanceToken internal govToken;
    DAOAccessManager internal accessManager;
    TreasurySafetyGuard internal safetyGuard;
    TreasuryPolicyModule internal treasuryModule;
    LinearVotingDAO internal dao;
    MockERC20 internal usdc;

    // Actors
    address internal voter1 = makeAddr("voter1");
    address internal voter2 = makeAddr("voter2");
    address internal voter3 = makeAddr("voter3");
    address internal guardianCouncil = makeAddr("guardianCouncil");
    address internal treasuryManager = makeAddr("treasuryManager");
    address internal spenderAlice = makeAddr("spenderAlice");
    address internal spenderBob = makeAddr("spenderBob");
    address internal vendor = makeAddr("vendor");
    address internal attacker = makeAddr("attacker");

    // Standard policy constants (matching Plan Section 3.1)
    uint32 internal constant DAO_EXEC_DELAY = 48 hours;
    uint32 internal constant MANAGER_GRANT_DELAY = 24 hours;
    uint32 internal constant SPENDER_GRANT_DELAY = 12 hours;
    uint256 internal constant HARD_TX_CAP = 10 ether;
    uint256 internal constant MIN_ETH_RESERVE = 20 ether;
    uint256 internal constant MIN_USDC_RESERVE = 50_000e6;

    function setUp() public virtual {
        vm.warp(1_700_000_000);
        vm.roll(100);

        // 1. Create 5 Safe owners sorted strictly ascending by address
        _initSortedSafeOwners();

        // 2. Deploy Safe Smart Account v1.5 (3-of-5 Multi-sig)
        safeSingleton = new SafeL2();
        safeFactory = new SafeProxyFactory();

        bytes memory safeInitializer = abi.encodeCall(
            safeSingleton.setup,
            (
                safeOwners,
                3, // 3-of-5 Multi-sig threshold
                address(0),
                "",
                address(0),
                address(0),
                0,
                payable(address(0))
            )
        );
        safe = SafeL2(payable(address(safeFactory.createProxyWithNonce(address(safeSingleton), safeInitializer, 1))));

        // 3. Deploy GovernanceToken & Mock USDC
        govToken = new GovernanceToken("DAO Governance Token", "DAOG", address(this));
        usdc = new MockERC20("USD Coin", "USDC", 6);

        // 4. Deploy Layer 2: DAOAccessManager (Safe Multi-sig is ADMIN_ROLE = 0)
        accessManager = new DAOAccessManager(address(safe));

        // 5. Deploy Layer 4 Guard & Layer 3 Module
        safetyGuard = new TreasurySafetyGuard(
            address(accessManager),
            address(safe),
            HARD_TX_CAP,
            MIN_ETH_RESERVE
        );
        treasuryModule = new TreasuryPolicyModule(address(accessManager), address(safe));

        // 6. Deploy Layer 1: LinearVotingDAO
        dao = new LinearVotingDAO(
            address(govToken),
            address(accessManager),
            2, // votingDelayBlocks
            20, // votingPeriodBlocks
            100_000e18, // quorumVotes
            10_000e18 // proposalThreshold
        );

        // 7. Fund Safe Vault with ETH & USDC
        vm.deal(address(safe), 100 ether);
        usdc.mint(address(safe), 200_000e6);

        // 8. Wire Safe v1.5 Module + Dual Guard (ITransactionGuard + IModuleGuard) via 3-of-5 Multi-sig
        _execSafeTx(address(safe), 0, abi.encodeCall(safe.enableModule, (address(treasuryModule))), Enum.Operation.Call);
        _execSafeTx(address(safe), 0, abi.encodeCall(safe.setGuard, (address(safetyGuard))), Enum.Operation.Call);
        _execSafeTx(address(safe), 0, abi.encodeCall(safe.setModuleGuard, (address(safetyGuard))), Enum.Operation.Call);

        // 9. Configure DAOAccessManager roles, selectors, guardians, delays, and SoD via Safe Multi-sig (ADMIN_ROLE)
        _configureIAMViaSafe();

        // 10. Mint & delegate governance tokens to voters
        govToken.mint(voter1, 80_000e18);
        govToken.mint(voter2, 60_000e18);
        govToken.mint(voter3, 40_000e18);

        vm.prank(voter1);
        govToken.delegate(voter1);
        vm.prank(voter2);
        govToken.delegate(voter2);
        vm.prank(voter3);
        govToken.delegate(voter3);

        // Roll 1 block so initial delegation checkpoints are in the past
        vm.roll(block.number + 1);
    }

    function _configureIAMViaSafe() internal {
        // Role labels
        _safeCallAM(abi.encodeCall(accessManager.labelRole, (Roles.DAO_EXECUTOR_ROLE, "DAO_EXECUTOR")));
        _safeCallAM(abi.encodeCall(accessManager.labelRole, (Roles.TREASURY_MANAGER_ROLE, "TREASURY_MANAGER")));
        _safeCallAM(abi.encodeCall(accessManager.labelRole, (Roles.SPENDER_ROLE, "SPENDER")));
        _safeCallAM(abi.encodeCall(accessManager.labelRole, (Roles.GUARDIAN_ROLE, "GUARDIAN")));

        // Guardianship (GUARDIAN_ROLE can cancel scheduled ops & emergency revoke/bump operational roles)
        _safeCallAM(abi.encodeCall(accessManager.setRoleGuardian, (Roles.DAO_EXECUTOR_ROLE, Roles.GUARDIAN_ROLE)));
        _safeCallAM(abi.encodeCall(accessManager.setRoleGuardian, (Roles.TREASURY_MANAGER_ROLE, Roles.GUARDIAN_ROLE)));
        _safeCallAM(abi.encodeCall(accessManager.setRoleGuardian, (Roles.SPENDER_ROLE, Roles.GUARDIAN_ROLE)));

        // Role Admins: LinearVotingDAO (DAO_EXECUTOR_ROLE) can administer operational roles via Timelock
        _safeCallAM(abi.encodeCall(accessManager.setRoleAdmin, (Roles.TREASURY_MANAGER_ROLE, Roles.DAO_EXECUTOR_ROLE)));
        _safeCallAM(abi.encodeCall(accessManager.setRoleAdmin, (Roles.SPENDER_ROLE, Roles.DAO_EXECUTOR_ROLE)));
        _safeCallAM(abi.encodeCall(accessManager.setRoleAdmin, (Roles.GUARDIAN_ROLE, Roles.DAO_EXECUTOR_ROLE)));

        // Static & Dynamic SoD: GUARDIAN conflicts with SPENDER and TREASURY_MANAGER
        _safeCallAM(
            abi.encodeCall(
                accessManager.setSoDConflict,
                (Roles.GUARDIAN_ROLE, Roles.SPENDER_ROLE, true, keccak256("SOD_GUARDIAN_SPENDER"))
            )
        );
        _safeCallAM(
            abi.encodeCall(
                accessManager.setSoDConflict,
                (Roles.GUARDIAN_ROLE, Roles.TREASURY_MANAGER_ROLE, true, keccak256("SOD_GUARDIAN_MANAGER"))
            )
        );

        // Register TreasuryPolicyModule as authorized audit recorder
        _safeCallAM(abi.encodeCall(accessManager.setAuthorizedTreasuryModule, (address(treasuryModule), true)));

        // Map DAOAccessManager extended functions callable via DAO_EXECUTOR_ROLE Timelock
        bytes4[] memory daoAMSelectors = new bytes4[](2);
        daoAMSelectors[0] = DAOAccessManager.grantRoleWithPolicy.selector;
        daoAMSelectors[1] = DAOAccessManager.revokeRoleWithReason.selector;
        _safeCallAM(
            abi.encodeCall(
                accessManager.setTargetFunctionRole,
                (address(accessManager), daoAMSelectors, Roles.DAO_EXECUTOR_ROLE)
            )
        );

        // Map TreasuryPolicyModule selectors -> roles
        bytes4[] memory spenderSelectors = new bytes4[](2);
        spenderSelectors[0] = TreasuryPolicyModule.disburseETH.selector;
        spenderSelectors[1] = TreasuryPolicyModule.disburseERC20.selector;
        _safeCallAM(
            abi.encodeCall(
                accessManager.setTargetFunctionRole,
                (address(treasuryModule), spenderSelectors, Roles.SPENDER_ROLE)
            )
        );

        bytes4[] memory managerSelectors = new bytes4[](2);
        managerSelectors[0] = TreasuryPolicyModule.setAllowance.selector;
        managerSelectors[1] = TreasuryPolicyModule.setWhitelistedRecipient.selector;
        _safeCallAM(
            abi.encodeCall(
                accessManager.setTargetFunctionRole,
                (address(treasuryModule), managerSelectors, Roles.TREASURY_MANAGER_ROLE)
            )
        );

        // Grant initial DAO_EXECUTOR_ROLE (48h Timelock), GUARDIAN_ROLE (0 delay), TREASURY_MANAGER_ROLE (0 initial setup)
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.DAO_EXECUTOR_ROLE, address(dao), DAO_EXEC_DELAY, 0, type(uint32).max, keccak256("INIT_DAO"))
            )
        );
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.GUARDIAN_ROLE, guardianCouncil, 0, 0, type(uint32).max, keccak256("INIT_GUARDIAN"))
            )
        );
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.TREASURY_MANAGER_ROLE, treasuryManager, 0, 0, type(uint32).max, keccak256("INIT_MANAGER"))
            )
        );

        // Configure Guard USDC reserve floor (ADMIN_ROLE)
        _execSafeTx(
            address(safetyGuard),
            0,
            abi.encodeCall(safetyGuard.setMinTokenReserve, (address(usdc), MIN_USDC_RESERVE)),
            Enum.Operation.Call
        );

        // Configure initial PeriodicAllowance & vendor whitelist via treasuryManager
        vm.startPrank(treasuryManager);
        treasuryModule.setAllowance(address(0), 10 ether, 5 ether, 7 days);
        treasuryModule.setAllowance(address(usdc), 50_000e6, 20_000e6, 7 days);
        treasuryModule.setWhitelistedRecipient(vendor, true);
        vm.stopPrank();

        // Set grant delays for future SPENDER & TREASURY_MANAGER grants, then warp past OZ minSetback (5 days)
        // so the new grantDelay values take effect immediately for all tests.
        _safeCallAM(abi.encodeCall(accessManager.setGrantDelay, (Roles.SPENDER_ROLE, SPENDER_GRANT_DELAY)));
        _safeCallAM(abi.encodeCall(accessManager.setGrantDelay, (Roles.TREASURY_MANAGER_ROLE, MANAGER_GRANT_DELAY)));
        vm.warp(block.timestamp + accessManager.minSetback());
    }

    function _safeCallAM(bytes memory data) internal {
        _execSafeTx(address(accessManager), 0, data, Enum.Operation.Call);
    }

    function _safeCallAMExpectRevert(bytes memory data, bytes memory expectedError) internal {
        _execSafeTxExpectRevert(address(accessManager), 0, data, Enum.Operation.Call, expectedError);
    }

    function _execSafeTxExpectRevert(
        address to,
        uint256 value,
        bytes memory data,
        Enum.Operation operation,
        bytes memory expectedError
    ) internal {
        uint256 safeNonce = safe.nonce();
        bytes32 txHash = safe.getTransactionHash(
            to,
            value,
            data,
            operation,
            0,
            0,
            0,
            address(0),
            payable(address(0)),
            safeNonce
        );

        bytes memory signatures;
        for (uint256 i = 0; i < 3; ++i) {
            (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerPks[i], txHash);
            signatures = abi.encodePacked(signatures, r, s, v);
        }

        vm.prank(safeOwners[0]);
        vm.expectRevert(expectedError);
        safe.execTransaction(
            to,
            value,
            data,
            operation,
            0,
            0,
            0,
            address(0),
            payable(address(0)),
            signatures
        );
    }

    /**
     * @dev Signs and executes a real EIP-712 Safe v1.5 3-of-5 Multi-sig transaction.
     */
    function _execSafeTx(
        address to,
        uint256 value,
        bytes memory data,
        Enum.Operation operation
    ) internal returns (bool success) {
        uint256 safeNonce = safe.nonce();
        bytes32 txHash = safe.getTransactionHash(
            to,
            value,
            data,
            operation,
            0,
            0,
            0,
            address(0),
            payable(address(0)),
            safeNonce
        );

        // Collect 3 valid ECDSA signatures from sorted owners[0..2]
        bytes memory signatures;
        for (uint256 i = 0; i < 3; ++i) {
            (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerPks[i], txHash);
            signatures = abi.encodePacked(signatures, r, s, v);
        }

        vm.prank(safeOwners[0]);
        success = safe.execTransaction(
            to,
            value,
            data,
            operation,
            0,
            0,
            0,
            address(0),
            payable(address(0)),
            signatures
        );
    }

    function _initSortedSafeOwners() internal {
        uint256[5] memory rawPks = [uint256(0xA11CE), 0xB0B01, 0xCA001, 0xDA001, 0xEA001];
        address[5] memory rawAddrs;
        for (uint256 i = 0; i < 5; ++i) {
            rawAddrs[i] = vm.addr(rawPks[i]);
        }

        // Insertion sort ascending by address (Safe requires strictly increasing signer addresses)
        for (uint256 i = 1; i < 5; ++i) {
            address keyAddr = rawAddrs[i];
            uint256 keyPk = rawPks[i];
            uint256 j = i;
            while (j > 0 && rawAddrs[j - 1] > keyAddr) {
                rawAddrs[j] = rawAddrs[j - 1];
                rawPks[j] = rawPks[j - 1];
                j--;
            }
            rawAddrs[j] = keyAddr;
            rawPks[j] = keyPk;
        }

        for (uint256 i = 0; i < 5; ++i) {
            safeOwners.push(rawAddrs[i]);
            ownerPks.push(rawPks[i]);
        }
    }
}
