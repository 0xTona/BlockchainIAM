// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseTest} from "./BaseTest.t.sol";
import {DAOTreasuryHandler} from "./handlers/DAOTreasuryHandler.sol";
import {Roles} from "../src/iam/Roles.sol";
import {MaliciousSafeModule} from "../src/mocks/MaliciousSafeModule.sol";
import {Enum} from "@safe-global/safe-smart-account/contracts/libraries/Enum.sol";

/**
 * @title InvariantsTest
 * @notice Group 3 tests: Stateful Foundry invariant fuzzing continuously verifying
 *         Security Invariants INV-1 through INV-6 from Plan Section 9.1
 *         (INV-7 Event-Based Audit Completeness is verified via off-chain audit_verifier.mjs).
 */
contract InvariantsTest is BaseTest {
    DAOTreasuryHandler internal handler;
    address[] internal fuzzActors;
    MaliciousSafeModule internal evilMod;
    uint256 internal initialSafeBalance;

    function setUp() public override {
        super.setUp();

        // Enable a hostile module on Safe too so INV-5 (Guard Non-Bypassability) is continuously fuzzed!
        evilMod = new MaliciousSafeModule(address(safe));
        _execSafeTx(address(safe), 0, abi.encodeCall(safe.enableModule, (address(evilMod))), Enum.Operation.Call);

        fuzzActors.push(spenderAlice);
        fuzzActors.push(spenderBob);
        fuzzActors.push(attacker);
        fuzzActors.push(makeAddr("operator4"));
        fuzzActors.push(makeAddr("operator5"));

        initialSafeBalance = address(safe).balance;

        handler = new DAOTreasuryHandler(
            safe,
            accessManager,
            treasuryModule,
            safetyGuard,
            dao,
            govToken,
            evilMod,
            ownerPks,
            fuzzActors,
            guardianCouncil,
            vendor
        );

        targetContract(address(handler));
    }

    /// @notice INV-1: Zero Unauthorized Treasury Movement
    function invariant_INV1_ZeroUnauthorizedTreasuryMovement() public view {
        assertEq(handler.ghostUnauthorizedSuccessCount(), 0, "INV-1 breached: unauthorized disbursement succeeded");
        assertEq(
            address(safe).balance + handler.ghostTotalDisbursedETH(),
            initialSafeBalance,
            "INV-1 breached: unaccounted ETH left Safe"
        );
    }

    /// @notice INV-2: Static & Dynamic SoD Preservation (GUARDIAN vs SPENDER / TREASURY_MANAGER)
    function invariant_INV2_SoDPreservation() public view {
        for (uint256 i = 0; i < fuzzActors.length; ++i) {
            address a = fuzzActors[i];
            (bool isGuardian, ) = accessManager.hasRole(Roles.GUARDIAN_ROLE, a);
            (bool isSpender, ) = accessManager.hasRole(Roles.SPENDER_ROLE, a);
            (bool isManager, ) = accessManager.hasRole(Roles.TREASURY_MANAGER_ROLE, a);
            assertFalse(isGuardian && isSpender, "INV-2 breached: GUARDIAN + SPENDER active simultaneously");
            assertFalse(isGuardian && isManager, "INV-2 breached: GUARDIAN + TREASURY_MANAGER active simultaneously");
        }
    }

    /// @notice INV-3: No Admin Lockout (at least 1 active permanent ADMIN_ROLE + valid Safe threshold)
    function invariant_INV3_NoAdminLockout() public view {
        assertGe(accessManager.adminCount(), 1, "INV-3 breached: zero tracked admins");
        address[] memory admins = accessManager.getAdmins();
        bool foundActiveAdmin = false;
        for (uint256 i = 0; i < admins.length; ++i) {
            (bool active, ) = accessManager.hasRole(Roles.ADMIN_ROLE, admins[i]);
            if (active) {
                foundActiveAdmin = true;
                break;
            }
        }
        assertTrue(foundActiveAdmin, "INV-3 breached: no active ADMIN_ROLE exists");

        uint256 threshold = safe.getThreshold();
        uint256 ownerCount = safe.getOwners().length;
        assertGe(threshold, 1, "INV-3 breached: Safe threshold == 0");
        assertLe(threshold, ownerCount, "INV-3 breached: Safe threshold > ownerCount");
    }

    /// @notice INV-4: Immediate Revocation & Anti-TOCTOU
    function invariant_INV4_ImmediateRevocationAndAntiTOCTOU() public view {
        assertEq(handler.ghostTOCTOUBreachCount(), 0, "INV-4 breached: revoked scheduled op executed");
    }

    /// @notice INV-5: Safe Guard Non-Bypassability (No DELEGATECALL, No Safe Self-Mutation, Reserve Floor Intact)
    function invariant_INV5_SafeGuardNonBypassability() public view {
        assertEq(handler.ghostGuardBypassCount(), 0, "INV-5 breached: malicious module bypassed TreasurySafetyGuard");
        assertGe(address(safe).balance, safetyGuard.minEthReserve(), "INV-5 breached: Safe ETH below minEthReserve");
        assertGe(
            usdc.balanceOf(address(safe)),
            safetyGuard.minTokenReserve(address(usdc)),
            "INV-5 breached: Safe USDC below minTokenReserve"
        );
    }

    /// @notice INV-6: Snapshot & Sybil Invariance in Linear Voting
    function invariant_INV6_LinearVotingSnapshotInvariance() public view {
        assertEq(handler.ghostVotingInvariantBreachCount(), 0, "INV-6 breached: historical snapshot votes mutated");
    }
}
