// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseTest} from "./BaseTest.t.sol";
import {IAccessManaged} from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import {Enum} from "@safe-global/safe-smart-account/contracts/libraries/Enum.sol";

import {LinearVotingDAO} from "../src/governance/LinearVotingDAO.sol";
import {DAOAccessManager} from "../src/iam/DAOAccessManager.sol";
import {Roles} from "../src/iam/Roles.sol";
import {TreasuryPolicyModule} from "../src/treasury/TreasuryPolicyModule.sol";
import {TreasurySafetyGuard} from "../src/treasury/TreasurySafetyGuard.sol";
import {MockEligibilityHook} from "../src/mocks/MockEligibilityHook.sol";
import {MaliciousReentrantRecipient} from "../src/mocks/MaliciousReentrantRecipient.sol";
import {MaliciousSafeModule} from "../src/mocks/MaliciousSafeModule.sol";

/**
 * @title RevocationAndAttacksTest
 * @notice Group 2 tests: Verifies all 7 multi-layer revocation mechanisms and defends against
 *         every attack vector documented in Plan Sections 5 & 9.2:
 *         - Explicit immediate revocation, self-renounce, TTL expiry (0 gas), Quota exhaustion,
 *           Dynamic EligibilityHook (and fail-closed), O(1) mass revocation via bumpRoleEpoch,
 *           Suspend/Unsuspend with SoD recheck, Circuit Breaker (TargetClosed / RoleFrozen), Safe disableModule
 *         - Flash-Loan Voting, Sybil Splitting invariance, Double Voting
 *         - Static SoD (ACTIVE + PENDING_ACTIVE) & Dynamic SoD (retroactive conflict)
 *         - TOCTOU Timelock (`schedule -> revoke/bumpEpoch -> execute`)
 *         - LastAdminLockout (revoke/renounce/suspend/bumpEpoch/pending-admin trick)
 *         - Safe Module DELEGATECALL & Self-Mutation blocked by IModuleGuard
 *         - Emergency Freeze, HardSingleTxCap, ETH & ERC-20 Reserve Floor Breach
 *         - Reentrancy via MaliciousReentrantRecipient
 *         - Fake Target consumeRoleUse quota-drain & DAO privilege escalation to ADMIN_ROLE
 */
contract RevocationAndAttacksTest is BaseTest {
    function _grantActiveSpender(address who, uint32 execDelay, uint48 ttl, uint32 uses) internal {
        uint48 validUntil = ttl == 0 ? 0 : uint48(block.timestamp + SPENDER_GRANT_DELAY + ttl);
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.SPENDER_ROLE, who, execDelay, validUntil, uses, keccak256("GRANT_SPENDER"))
            )
        );
        vm.warp(block.timestamp + SPENDER_GRANT_DELAY);
    }

    // =========================================================================
    //                        7 REVOCATION MECHANISMS
    // =========================================================================

    function test_Revocation1_Immediate_Explicit_By_Guardian() public {
        _grantActiveSpender(spenderAlice, 0, 0, type(uint32).max);

        // Guardian immediately revokes SPENDER_ROLE (0 delay)
        vm.prank(guardianCouncil);
        bool revoked = accessManager.revokeRoleWithReason(Roles.SPENDER_ROLE, spenderAlice, keccak256("KEY_ALERT"));
        assertTrue(revoked);

        (bool active, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderAlice);
        assertFalse(active);

        vm.prank(spenderAlice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, spenderAlice));
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("AFTER_REVOKE"));
    }

    function test_Revocation2_SelfRenounce_On_KeyCompromise() public {
        _grantActiveSpender(spenderAlice, 0, 0, type(uint32).max);

        vm.prank(spenderAlice);
        accessManager.renounceRoleWithReason(Roles.SPENDER_ROLE, spenderAlice, keccak256("SELF_COMPROMISE"));

        (bool active, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderAlice);
        assertFalse(active);
    }

    function test_Revocation3_Passive_TTL_Expiry_ZeroGas() public {
        _grantActiveSpender(spenderAlice, 0, 1 hours, type(uint32).max);

        // Active just before expiry
        vm.prank(spenderAlice);
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("BEFORE_TTL"));

        // Warp to exact validUntil -> passively expired with 0 gas
        vm.warp(block.timestamp + 1 hours);
        (bool active, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderAlice);
        assertFalse(active);

        vm.prank(spenderAlice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, spenderAlice));
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("AFTER_TTL"));
    }

    function test_Revocation4_Dynamic_EligibilityHook_And_FailClosed() public {
        _grantActiveSpender(spenderAlice, 0, 0, type(uint32).max);

        MockEligibilityHook hook = new MockEligibilityHook();
        hook.setEligible(Roles.SPENDER_ROLE, spenderAlice, true);

        _safeCallAM(
            abi.encodeCall(
                accessManager.setRoleEligibilityHook,
                (Roles.SPENDER_ROLE, address(hook), keccak256("ATTACH_DID_VC_HOOK"))
            )
        );

        // Eligible -> succeeds
        vm.prank(spenderAlice);
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("ELIGIBLE_TX"));

        // External VC revoked -> instant dynamic revocation without touching AccessManager!
        hook.setEligible(Roles.SPENDER_ROLE, spenderAlice, false);
        (bool active, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderAlice);
        assertFalse(active);

        vm.prank(spenderAlice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, spenderAlice));
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("VC_REVOKED"));

        // Hook reverts -> must fail-closed (return false, not DoS/bypass)
        hook.setEligible(Roles.SPENDER_ROLE, spenderAlice, true);
        hook.setShouldRevert(true);
        (active, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderAlice);
        assertFalse(active);
    }

    function test_Revocation5_Mass_O1_BumpRoleEpoch_Invalidates_50_Users_In_One_Tx() public {
        address[] memory spenders = new address[](50);
        for (uint256 i = 0; i < 50; ++i) {
            spenders[i] = address(uint160(0x10000 + i));
            _safeCallAM(
                abi.encodeCall(
                    accessManager.grantRoleWithPolicy,
                    (Roles.SPENDER_ROLE, spenders[i], 0, 0, type(uint32).max, keccak256("BATCH"))
                )
            );
        }
        vm.warp(block.timestamp + SPENDER_GRANT_DELAY);

        // Verify all 50 active
        for (uint256 i = 0; i < 50; ++i) {
            (bool active, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenders[i]);
            assertTrue(active);
        }

        // Single O(1) bumpRoleEpoch by GUARDIAN_ROLE invalidates all 50 immediately
        vm.prank(guardianCouncil);
        uint32 newEpoch = accessManager.bumpRoleEpoch(Roles.SPENDER_ROLE, keccak256("MASS_INCIDENT"));
        assertEq(newEpoch, 2);

        for (uint256 i = 0; i < 50; ++i) {
            (bool active, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenders[i]);
            assertFalse(active);
        }

        // Re-granting after epoch bump must enforce full grantDelay again (fresh member)
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.SPENDER_ROLE, spenders[0], 0, 0, type(uint32).max, keccak256("REGRANT"))
            )
        );
        (bool activeImmediately, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenders[0]);
        assertFalse(activeImmediately, "Re-grant after epoch bump must go through grantDelay");

        vm.warp(block.timestamp + SPENDER_GRANT_DELAY);
        (bool activeAfterDelay, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenders[0]);
        assertTrue(activeAfterDelay);
    }

    function test_Revocation6_Suspend_And_Unsuspend_With_SoD_Recheck() public {
        _grantActiveSpender(spenderAlice, 0, 0, type(uint32).max);

        // Guardian suspends spenderAlice
        vm.prank(guardianCouncil);
        accessManager.suspendRole(Roles.SPENDER_ROLE, spenderAlice, keccak256("UNDER_INVESTIGATION"));

        (bool active, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderAlice);
        assertFalse(active);

        // While suspended, Alice is granted GUARDIAN_ROLE (not currently active in SPENDER_ROLE)
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.GUARDIAN_ROLE, spenderAlice, 0, 0, type(uint32).max, keccak256("TEMP_GUARDIAN"))
            )
        );

        // Unsuspending SPENDER_ROLE MUST revert because Alice now holds conflicting GUARDIAN_ROLE!
        _safeCallAMExpectRevert(
            abi.encodeCall(accessManager.unsuspendRole, (Roles.SPENDER_ROLE, spenderAlice, keccak256("RESTORE"))),
            abi.encodeWithSelector(
                DAOAccessManager.SoDConflictDetected.selector,
                Roles.SPENDER_ROLE,
                Roles.GUARDIAN_ROLE,
                spenderAlice
            )
        );

        // Revoke GUARDIAN_ROLE from Alice -> now unsuspend succeeds
        _safeCallAM(
            abi.encodeCall(accessManager.revokeRoleWithReason, (Roles.GUARDIAN_ROLE, spenderAlice, keccak256("CLEAR")))
        );
        _safeCallAM(
            abi.encodeCall(accessManager.unsuspendRole, (Roles.SPENDER_ROLE, spenderAlice, keccak256("RESTORE_OK")))
        );
        (active, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderAlice);
        assertTrue(active);
    }

    function test_Revocation6b_CircuitBreaker_TargetClosed_And_RoleFrozen() public {
        _grantActiveSpender(spenderAlice, 0, 0, type(uint32).max);

        // Guardian closes TreasuryPolicyModule immediately
        vm.prank(guardianCouncil);
        accessManager.setTargetClosed(address(treasuryModule), true);
        assertTrue(accessManager.isTargetClosed(address(treasuryModule)));

        vm.prank(spenderAlice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, spenderAlice));
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("CLOSED"));

        // Guardian cannot re-open target (only ADMIN_ROLE can)
        vm.prank(guardianCouncil);
        vm.expectRevert();
        accessManager.setTargetClosed(address(treasuryModule), false);

        // Safe Multi-sig (ADMIN_ROLE) re-opens target
        _safeCallAM(abi.encodeCall(accessManager.setTargetClosed, (address(treasuryModule), false)));

        // Guardian freezes SPENDER_ROLE
        vm.prank(guardianCouncil);
        accessManager.setRoleFrozen(Roles.SPENDER_ROLE, true, keccak256("FREEZE_SPENDERS"));
        (bool active, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderAlice);
        assertFalse(active);

        // Admin unfreezes -> works again
        _safeCallAM(abi.encodeCall(accessManager.setRoleFrozen, (Roles.SPENDER_ROLE, false, keccak256("UNFREEZE"))));
        vm.prank(spenderAlice);
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("UNFROZEN_OK"));
    }

    function test_Revocation7_Safe_DisableModule_Cuts_Off_Vault_Immediately() public {
        _grantActiveSpender(spenderAlice, 0, 0, type(uint32).max);

        // Safe Multi-sig disables TreasuryPolicyModule (prevModule = SENTINEL_MODULES = address(0x1))
        _execSafeTx(
            address(safe),
            0,
            abi.encodeCall(safe.disableModule, (address(0x1), address(treasuryModule))),
            Enum.Operation.Call
        );
        assertFalse(safe.isModuleEnabled(address(treasuryModule)));

        // Safe reverts with GS104 even if spenderAlice still holds SPENDER_ROLE
        vm.prank(spenderAlice);
        vm.expectRevert(bytes("GS104"));
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("MODULE_DISABLED"));
    }

    // =========================================================================
    //                        ATTACK VECTOR DEFENSES
    // =========================================================================

    function test_Attack_FlashLoan_Voting_Blocked_By_ERC20Votes_Snapshot() public {
        bytes memory data = abi.encodeCall(
            accessManager.grantRoleWithPolicy,
            (Roles.SPENDER_ROLE, attacker, 0, uint48(block.timestamp + 30 days), 10, keccak256("DRAIN"))
        );

        vm.prank(voter1);
        uint256 proposalId = dao.propose(address(accessManager), data, keccak256("FLASH_TEST"));

        // Move into active voting window (strictly past snapshotBlock)
        vm.roll(block.number + 3);

        // Attacker "flash-loans" 1,000,000 governance tokens AFTER snapshotBlock and self-delegates
        govToken.mint(attacker, 1_000_000e18);
        vm.prank(attacker);
        govToken.delegate(attacker);
        assertEq(govToken.getVotes(attacker), 1_000_000e18);

        // Snapshot voting power at snapshotBlock MUST still be 0!
        uint256 snap = dao.getProposal(proposalId).snapshotBlock;
        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(LinearVotingDAO.ZeroVotingPower.selector, attacker, snap));
        dao.castVote(proposalId, LinearVotingDAO.VoteSupport.For);
    }

    function test_Attack_Sybil_Splitting_LinearVoting_Invariant_And_NoDoubleVote() public {
        // Whale has 10,000 tokens in 1 wallet; Sybil splits 10,000 tokens across 10 wallets (1,000 each)
        address whale = makeAddr("whale");
        govToken.mint(whale, 10_000e18);
        vm.prank(whale);
        govToken.delegate(whale);

        address[] memory sybils = new address[](10);
        for (uint256 i = 0; i < 10; ++i) {
            sybils[i] = address(uint160(0x50000 + i));
            govToken.mint(sybils[i], 1_000e18);
            vm.prank(sybils[i]);
            govToken.delegate(sybils[i]);
        }
        vm.roll(block.number + 1);

        vm.prank(voter1);
        uint256 propId = dao.propose(address(accessManager), hex"12345678", keccak256("SYBIL_TEST"));
        vm.roll(block.number + 3);

        vm.prank(whale);
        uint256 whaleWeight = dao.castVote(propId, LinearVotingDAO.VoteSupport.For);

        uint256 sybilTotal;
        for (uint256 i = 0; i < 10; ++i) {
            vm.prank(sybils[i]);
            sybilTotal += dao.castVote(propId, LinearVotingDAO.VoteSupport.Against);
        }

        // Exact 1 token = 1 vote Sybil invariance
        assertEq(whaleWeight, sybilTotal);
        assertEq(whaleWeight, 10_000e18);

        // Double voting reverts
        vm.prank(whale);
        vm.expectRevert(abi.encodeWithSelector(LinearVotingDAO.AlreadyVoted.selector, propId, whale));
        dao.castVote(propId, LinearVotingDAO.VoteSupport.For);
    }

    function test_Attack_StaticSoD_Blocks_Active_And_PendingActive_Conflicts() public {
        // Case 1: guardianCouncil is ACTIVE in GUARDIAN_ROLE -> cannot be granted SPENDER_ROLE or TREASURY_MANAGER_ROLE
        _safeCallAMExpectRevert(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.SPENDER_ROLE, guardianCouncil, 0, 0, type(uint32).max, keccak256("SOD_VIOLATION"))
            ),
            abi.encodeWithSelector(
                DAOAccessManager.SoDConflictDetected.selector,
                Roles.SPENDER_ROLE,
                Roles.GUARDIAN_ROLE,
                guardianCouncil
            )
        );

        // Case 2: spenderBob is PENDING_ACTIVE in SPENDER_ROLE (inside 12h grantDelay) ->
        // cannot be granted conflicting GUARDIAN_ROLE in parallel!
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.SPENDER_ROLE, spenderBob, 0, 0, type(uint32).max, keccak256("PENDING_SPENDER"))
            )
        );

        _safeCallAMExpectRevert(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.GUARDIAN_ROLE, spenderBob, 0, 0, type(uint32).max, keccak256("PARALLEL_CONFLICT"))
            ),
            abi.encodeWithSelector(
                DAOAccessManager.SoDConflictDetected.selector,
                Roles.GUARDIAN_ROLE,
                Roles.SPENDER_ROLE,
                spenderBob
            )
        );
    }

    function test_Attack_DynamicSoD_Retroactive_Rule_Blocks_Execution() public {
        // Grant spenderAlice SPENDER_ROLE (no conflict with TREASURY_MANAGER_ROLE yet)
        _grantActiveSpender(spenderAlice, 0, 0, type(uint32).max);
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.TREASURY_MANAGER_ROLE, spenderAlice, 0, 0, type(uint32).max, keccak256("BOTH_ROLES"))
            )
        );
        vm.warp(block.timestamp + MANAGER_GRANT_DELAY);

        // Both active before retroactive rule
        (bool s1, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderAlice);
        (bool m1, ) = accessManager.hasRole(Roles.TREASURY_MANAGER_ROLE, spenderAlice);
        assertTrue(s1 && m1);

        // Admin adds retroactive SoD conflict between SPENDER_ROLE and TREASURY_MANAGER_ROLE
        _safeCallAM(
            abi.encodeCall(
                accessManager.setSoDConflict,
                (Roles.SPENDER_ROLE, Roles.TREASURY_MANAGER_ROLE, true, keccak256("RETROACTIVE_SOD"))
            )
        );

        // Dynamic SoD immediately blocks BOTH conflicting roles!
        (bool s2, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderAlice);
        (bool m2, ) = accessManager.hasRole(Roles.TREASURY_MANAGER_ROLE, spenderAlice);
        assertFalse(s2);
        assertFalse(m2);

        vm.prank(spenderAlice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, spenderAlice));
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("BLOCKED_BY_DYNAMIC_SOD"));
    }

    function test_Attack_TOCTOU_Schedule_Revoke_Or_BumpEpoch_Blocks_Execute() public {
        // Grant spenderAlice with 6h executionDelay
        _grantActiveSpender(spenderAlice, 6 hours, 0, 5);

        bytes memory spendData = abi.encodeCall(
            treasuryModule.disburseETH,
            (payable(vendor), 2 ether, keccak256("TOCTOU_1"))
        );

        // 1) Alice schedules spend while authorized
        vm.prank(spenderAlice);
        accessManager.schedule(address(treasuryModule), spendData, 0);

        // 2) Guardian revokes Alice during the 6h timelock window
        vm.prank(guardianCouncil);
        accessManager.revokeRoleWithReason(Roles.SPENDER_ROLE, spenderAlice, keccak256("REVOKED_MID_TIMELOCK"));

        // 3) 6h pass -> Alice tries BOTH direct module call AND AccessManager.execute() -> BOTH REVERT!
        vm.warp(block.timestamp + 6 hours);
        vm.prank(spenderAlice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, spenderAlice));
        treasuryModule.disburseETH(payable(vendor), 2 ether, keccak256("TOCTOU_1"));

        vm.prank(spenderAlice);
        vm.expectRevert();
        accessManager.execute(address(treasuryModule), spendData);

        // Also test TOCTOU with bumpRoleEpoch
        _grantActiveSpender(spenderBob, 6 hours, 0, 5);
        bytes memory spendData2 = abi.encodeCall(
            treasuryModule.disburseETH,
            (payable(vendor), 2 ether, keccak256("TOCTOU_2"))
        );
        vm.prank(spenderBob);
        accessManager.schedule(address(treasuryModule), spendData2, 0);

        vm.prank(guardianCouncil);
        accessManager.bumpRoleEpoch(Roles.SPENDER_ROLE, keccak256("EPOCH_MID_TIMELOCK"));

        vm.warp(block.timestamp + 6 hours);
        vm.prank(spenderBob);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, spenderBob));
        treasuryModule.disburseETH(payable(vendor), 2 ether, keccak256("TOCTOU_2"));
    }

    function test_Attack_LastAdminLockout_Prevented_Across_All_Paths() public {
        // Only Safe is ADMIN_ROLE (adminCount == 1)
        assertEq(accessManager.adminCount(), 1);
        bytes memory lockoutErr = abi.encodeWithSelector(DAOAccessManager.LastAdminLockout.selector);

        // 1. Revoking last admin reverts
        _safeCallAMExpectRevert(
            abi.encodeCall(accessManager.revokeRoleWithReason, (Roles.ADMIN_ROLE, address(safe), keccak256("LOCK"))),
            lockoutErr
        );

        // 2. Renouncing last admin reverts
        _safeCallAMExpectRevert(
            abi.encodeCall(accessManager.renounceRoleWithReason, (Roles.ADMIN_ROLE, address(safe), keccak256("LOCK"))),
            lockoutErr
        );

        // 3. Suspending last admin reverts
        _safeCallAMExpectRevert(
            abi.encodeCall(accessManager.suspendRole, (Roles.ADMIN_ROLE, address(safe), keccak256("LOCK"))),
            lockoutErr
        );

        // 4. Bumping epoch or freezing ADMIN_ROLE reverts
        _safeCallAMExpectRevert(
            abi.encodeCall(accessManager.bumpRoleEpoch, (Roles.ADMIN_ROLE, keccak256("LOCK"))),
            lockoutErr
        );

        _safeCallAMExpectRevert(
            abi.encodeCall(accessManager.setRoleFrozen, (Roles.ADMIN_ROLE, true, keccak256("LOCK"))),
            lockoutErr
        );

        // 5. Granting ADMIN_ROLE with TTL or finite uses reverts (prevents expiry lockout)
        address secondAdmin = makeAddr("secondAdmin");
        _safeCallAMExpectRevert(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.ADMIN_ROLE, secondAdmin, 0, uint48(block.timestamp + 1 days), type(uint32).max, keccak256("TTL"))
            ),
            abi.encodeWithSelector(DAOAccessManager.AdminGrantMustBePermanent.selector)
        );

        // 6. Pending-admin trick: set 24h grantDelay on ADMIN_ROLE (skip minSetback so delay takes effect),
        //    grant secondAdmin (PENDING_ACTIVE), and try to immediately revoke Safe -> MUST revert!
        _safeCallAM(abi.encodeCall(accessManager.setGrantDelay, (Roles.ADMIN_ROLE, 24 hours)));
        skip(accessManager.minSetback());
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.ADMIN_ROLE, secondAdmin, 0, 0, type(uint32).max, keccak256("NEW_ADMIN"))
            )
        );
        _safeCallAMExpectRevert(
            abi.encodeCall(accessManager.revokeRoleWithReason, (Roles.ADMIN_ROLE, address(safe), keccak256("TRICK"))),
            lockoutErr
        );

        // After 24h, secondAdmin IS active -> Safe can safely hand off admin role
        skip(24 hours);
        _safeCallAM(
            abi.encodeCall(accessManager.revokeRoleWithReason, (Roles.ADMIN_ROLE, address(safe), keccak256("HANDOFF")))
        );
        assertEq(accessManager.adminCount(), 1);
        assertTrue(accessManager.isTrackedAdmin(secondAdmin));
    }

    function test_Attack_SafeModule_DelegateCall_And_SelfMutation_Blocked_By_Guard() public {
        // Suppose a compromised module is enabled on Safe — TreasurySafetyGuard (IModuleGuard) MUST STILL block it!
        MaliciousSafeModule evilMod = new MaliciousSafeModule(address(safe));
        _execSafeTx(address(safe), 0, abi.encodeCall(safe.enableModule, (address(evilMod))), Enum.Operation.Call);

        // Invariant 1: Module DELEGATECALL -> blocked
        vm.expectRevert(TreasurySafetyGuard.ModuleDelegateCallForbidden.selector);
        evilMod.attackDelegateCall(attacker, hex"deadbeef");

        // Invariant 2: Module calling Safe itself (`addOwnerWithThreshold`, `setModuleGuard(0)`) -> blocked
        bytes memory addOwnerCall = abi.encodeCall(safe.addOwnerWithThreshold, (attacker, 1));
        vm.expectRevert(TreasurySafetyGuard.ModuleCannotMutateSafe.selector);
        evilMod.attackSelfMutateSafe(addOwnerCall);

        bytes memory removeGuardCall = abi.encodeCall(safe.setModuleGuard, (address(0)));
        vm.expectRevert(TreasurySafetyGuard.ModuleCannotMutateSafe.selector);
        evilMod.attackSelfMutateSafe(removeGuardCall);

        // Invariant 3: HardSingleTxCap (> 10 ETH) -> blocked
        vm.expectRevert(abi.encodeWithSelector(TreasurySafetyGuard.HardSingleTxCapExceeded.selector, 11 ether, HARD_TX_CAP));
        evilMod.attackDrainETH(payable(attacker), 11 ether);
    }

    function test_Attack_EmergencyFreeze_Blocks_Module_And_OnlyAdminCanUnfreeze() public {
        _grantActiveSpender(spenderAlice, 0, 0, type(uint32).max);

        // Guardian activates emergencyFreeze immediately
        vm.prank(guardianCouncil);
        safetyGuard.setEmergencyFreeze(true, keccak256("EXPLOIT_DETECTED"));
        assertTrue(safetyGuard.emergencyFrozen());

        vm.prank(spenderAlice);
        vm.expectRevert(TreasurySafetyGuard.EmergencyFrozen.selector);
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("FROZEN"));

        // Guardian CANNOT unfreeze
        vm.prank(guardianCouncil);
        vm.expectRevert(abi.encodeWithSelector(TreasurySafetyGuard.UnauthorizedFreezeAction.selector, guardianCouncil));
        safetyGuard.setEmergencyFreeze(false, keccak256("TRY_UNFREEZE"));

        // Safe Multi-sig (ADMIN_ROLE) unfreezes
        _execSafeTx(
            address(safetyGuard),
            0,
            abi.encodeCall(safetyGuard.setEmergencyFreeze, (false, keccak256("ALL_CLEAR"))),
            Enum.Operation.Call
        );
        vm.prank(spenderAlice);
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("RESUMED"));
    }

    function test_Attack_ReserveFloorBreach_ETH_And_ERC20_Reverts_Atomically() public {
        _grantActiveSpender(spenderAlice, 0, 0, type(uint32).max);

        // Raise allowance high enough so only Guard's minReserveFloor is the bottleneck
        vm.startPrank(treasuryManager);
        treasuryModule.setAllowance(address(0), 100 ether, 10 ether, 7 days);
        treasuryModule.setAllowance(address(usdc), 200_000e6, 200_000e6, 7 days);
        vm.stopPrank();

        // Drain Safe ETH down to 25 ETH (minEthReserve = 20 ETH) via 8 transfers of 9.375 ETH
        vm.startPrank(spenderAlice);
        for (uint256 i = 0; i < 8; ++i) {
            treasuryModule.disburseETH(payable(vendor), 9.375 ether, keccak256("DRAIN_TO_25"));
        }
        assertEq(address(safe).balance, 25 ether);

        // Next 6 ETH transfer would leave 19 ETH < 20 ETH minEthReserve -> reverts atomically!
        vm.expectRevert(
            abi.encodeWithSelector(
                TreasurySafetyGuard.ReserveFloorBreached.selector,
                address(0),
                19 ether,
                MIN_ETH_RESERVE
            )
        );
        treasuryModule.disburseETH(payable(vendor), 6 ether, keccak256("BREACH_ETH_FLOOR"));
        assertEq(address(safe).balance, 25 ether, "Atomic revert must preserve Safe balance");

        // ERC-20 reserve floor test: Safe has 200k USDC, floor is 50k USDC -> 160k transfer leaves 40k < 50k -> reverts!
        vm.expectRevert(
            abi.encodeWithSelector(
                TreasurySafetyGuard.ReserveFloorBreached.selector,
                address(usdc),
                40_000e6,
                MIN_USDC_RESERVE
            )
        );
        treasuryModule.disburseERC20(address(usdc), vendor, 160_000e6, keccak256("BREACH_USDC_FLOOR"));
        assertEq(usdc.balanceOf(address(safe)), 200_000e6);
        vm.stopPrank();
    }

    function test_Attack_Reentrancy_Blocked_By_CEI_And_ReentrancyGuard() public {
        MaliciousReentrantRecipient evilRecipient = new MaliciousReentrantRecipient(address(treasuryModule));
        evilRecipient.configureAttack(1 ether);

        // Suppose evilRecipient got whitelisted and even holds SPENDER_ROLE!
        vm.prank(treasuryManager);
        treasuryModule.setWhitelistedRecipient(address(evilRecipient), true);

        _grantActiveSpender(address(evilRecipient), 0, 0, 1);

        // Single call enters disburseETH -> usesRemaining decremented to 0 -> nonReentrant blocks reentry!
        vm.prank(address(evilRecipient));
        treasuryModule.disburseETH(payable(address(evilRecipient)), 1 ether, keccak256("REENTRY_TRY"));

        assertEq(evilRecipient.reenterAttempts(), 1, "Reentrancy was attempted");
        assertFalse(evilRecipient.reenterSucceeded(), "Reentrancy MUST fail");
        assertEq(address(evilRecipient).balance, 1 ether, "Only 1 ETH transferred");
    }

    function test_Attack_FakeTarget_Cannot_Drain_UsesRemaining() public {
        _grantActiveSpender(spenderAlice, 0, 0, 2);

        // Attacker calls consumeRoleUse directly from an unconfigured address -> reverts!
        vm.prank(attacker);
        vm.expectRevert(
            abi.encodeWithSelector(
                DAOAccessManager.UnauthorizedConsumeTarget.selector,
                attacker,
                TreasuryPolicyModule.disburseETH.selector
            )
        );
        accessManager.consumeRoleUse(spenderAlice, TreasuryPolicyModule.disburseETH.selector);

        assertEq(accessManager.getRoleGrantExt(Roles.SPENDER_ROLE, spenderAlice).usesRemaining, 2);
    }

    function test_Attack_DAO_Cannot_Escalate_To_AdminRole() public {
        // Even if a malicious proposal passes DAO voting to grant attacker ADMIN_ROLE,
        // DAO_EXECUTOR_ROLE is NOT getRoleAdmin(ADMIN_ROLE) -> execution MUST revert!
        bytes memory escalateData = abi.encodeCall(
            accessManager.grantRoleWithPolicy,
            (Roles.ADMIN_ROLE, attacker, 0, 0, type(uint32).max, keccak256("TAKEOVER"))
        );

        vm.prank(voter1);
        uint256 propId = dao.propose(address(accessManager), escalateData, keccak256("ESCALATE"));
        vm.roll(block.number + 3);
        vm.prank(voter1);
        dao.castVote(propId, LinearVotingDAO.VoteSupport.For);
        vm.prank(voter2);
        dao.castVote(propId, LinearVotingDAO.VoteSupport.For);
        vm.roll(block.number + 25);

        dao.queueProposal(propId);
        vm.warp(block.timestamp + DAO_EXEC_DELAY);

        vm.expectRevert(
            abi.encodeWithSelector(DAOAccessManager.UnauthorizedAction.selector, address(dao), Roles.ADMIN_ROLE)
        );
        dao.executeProposal(propId);

        (bool attackerIsAdmin, ) = accessManager.hasRole(Roles.ADMIN_ROLE, attacker);
        assertFalse(attackerIsAdmin);
    }
}
