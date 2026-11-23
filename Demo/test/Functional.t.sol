// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseTest} from "./BaseTest.t.sol";
import {IAccessManager} from "@openzeppelin/contracts/access/manager/IAccessManager.sol";
import {IAccessManaged} from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import {Enum} from "@safe-global/safe-smart-account/contracts/libraries/Enum.sol";

import {LinearVotingDAO} from "../src/governance/LinearVotingDAO.sol";
import {DAOAccessManager} from "../src/iam/DAOAccessManager.sol";
import {Roles} from "../src/iam/Roles.sol";
import {TreasuryPolicyModule} from "../src/treasury/TreasuryPolicyModule.sol";
import {IDAOAccessManager} from "../src/interfaces/IDAOAccessManager.sol";

/**
 * @title FunctionalTest
 * @notice Group 1 tests: Full end-to-end flows covering Linear Voting DAO -> Timelock ->
 *         RoleGrantExt (TTL + Quota + Grant Delay) -> TreasuryPolicyModule -> Safe v1.5 + Guard ->
 *         Guardian Cancel -> Break-Glass 1-use -> Safe OwnerManager 3-of-5 operations.
 */
contract FunctionalTest is BaseTest {
    function test_EndToEnd_LinearVoting_Timelock_GrantSpender_DisburseETH_And_ERC20() public {
        // --- Phase 1: Linear Voting DAO proposes granting SPENDER_ROLE to spenderBob (30d TTL, 10 uses) ---
        uint48 validUntil = uint48(block.timestamp + 30 days);
        bytes32 grantReason = keccak256("SALT_01:Q4_OPERATIONS_SPENDER_BOB");
        bytes memory grantData = abi.encodeCall(
            accessManager.grantRoleWithPolicy,
            (Roles.SPENDER_ROLE, spenderBob, 0, validUntil, 10, grantReason)
        );

        vm.prank(voter1);
        uint256 proposalId = dao.propose(address(accessManager), grantData, keccak256("PROP_1_GRANT_BOB"));
        assertEq(uint256(dao.state(proposalId)), uint256(LinearVotingDAO.ProposalState.Pending));

        // Advance past votingDelayBlocks so voting becomes Active
        vm.roll(block.number + 3);
        assertEq(uint256(dao.state(proposalId)), uint256(LinearVotingDAO.ProposalState.Active));

        // Linear Voting (1 token = 1 vote)
        vm.prank(voter1);
        uint256 w1 = dao.castVote(proposalId, LinearVotingDAO.VoteSupport.For);
        assertEq(w1, 80_000e18);

        vm.prank(voter2);
        uint256 w2 = dao.castVote(proposalId, LinearVotingDAO.VoteSupport.For);
        assertEq(w2, 60_000e18);

        vm.prank(voter3);
        uint256 w3 = dao.castVote(proposalId, LinearVotingDAO.VoteSupport.Against);
        assertEq(w3, 40_000e18);

        // Advance past votingPeriodBlocks -> Succeeded (140k For > 40k Against, >= 100k Quorum)
        vm.roll(block.number + 25);
        assertEq(uint256(dao.state(proposalId)), uint256(LinearVotingDAO.ProposalState.Succeeded));

        // Queue into DAOAccessManager Timelock (48 hours)
        bytes32 opId = dao.queueProposal(proposalId);
        assertEq(uint256(dao.state(proposalId)), uint256(LinearVotingDAO.ProposalState.Queued));
        assertGt(accessManager.getSchedule(opId), block.timestamp);

        // Executing before 48h Timelock must revert
        vm.expectRevert(abi.encodeWithSelector(IAccessManager.AccessManagerNotReady.selector, opId));
        dao.executeProposal(proposalId);

        // Warp 48h -> Execute proposal -> Bob granted SPENDER_ROLE with 12h Grant Delay
        vm.warp(block.timestamp + DAO_EXEC_DELAY);
        dao.executeProposal(proposalId);
        assertEq(uint256(dao.state(proposalId)), uint256(LinearVotingDAO.ProposalState.Executed));

        // --- Phase 2: Grant Delay (PENDING_ACTIVE) blocks immediate spending ---
        (bool isSpenderYet, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderBob);
        assertFalse(isSpenderYet, "Must remain PENDING_ACTIVE during 12h grantDelay");

        vm.prank(spenderBob);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, spenderBob));
        treasuryModule.disburseETH(payable(vendor), 2 ether, keccak256("TOO_EARLY"));

        // --- Phase 3: Warp 12h -> ACTIVE -> Disburse ETH & ERC-20 through Safe + Guard ---
        vm.warp(block.timestamp + SPENDER_GRANT_DELAY);
        (isSpenderYet, ) = accessManager.hasRole(Roles.SPENDER_ROLE, spenderBob);
        assertTrue(isSpenderYet, "Must auto-activate at block.timestamp >= since (0 gas)");

        uint256 safeEthBefore = address(safe).balance;
        uint256 vendorEthBefore = vendor.balance;

        vm.prank(spenderBob);
        treasuryModule.disburseETH(payable(vendor), 2 ether, keccak256("SALT_02:INVOICE_ETH_001"));

        assertEq(address(safe).balance, safeEthBefore - 2 ether);
        assertEq(vendor.balance, vendorEthBefore + 2 ether);

        IDAOAccessManager.RoleGrantExt memory ext = accessManager.getRoleGrantExt(Roles.SPENDER_ROLE, spenderBob);
        assertEq(ext.usesRemaining, 9, "usesRemaining must atomically decrement from 10 to 9");

        // Disburse ERC-20 USDC
        vm.prank(spenderBob);
        treasuryModule.disburseERC20(address(usdc), vendor, 5_000e6, keccak256("SALT_03:INVOICE_USDC_001"));
        assertEq(usdc.balanceOf(vendor), 5_000e6);
        assertEq(usdc.balanceOf(address(safe)), 195_000e6);

        ext = accessManager.getRoleGrantExt(Roles.SPENDER_ROLE, spenderBob);
        assertEq(ext.usesRemaining, 8);
    }

    function test_PeriodicAllowance_Enforced_And_AutoResets_NextPeriod() public {
        // Grant spenderAlice SPENDER_ROLE via Safe Multi-sig (immediate after 12h grantDelay)
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.SPENDER_ROLE, spenderAlice, 0, 0, type(uint32).max, keccak256("GRANT_ALICE"))
            )
        );
        vm.warp(block.timestamp + SPENDER_GRANT_DELAY);

        // Weekly budget = 10 ETH, maxSingleTx = 5 ETH
        vm.startPrank(spenderAlice);
        // > maxSingleTx reverts
        vm.expectRevert(abi.encodeWithSelector(TreasuryPolicyModule.SingleTxCapExceeded.selector, 6 ether, 5 ether));
        treasuryModule.disburseETH(payable(vendor), 6 ether, keccak256("TOO_BIG"));

        // Spend 5 ETH + 5 ETH = 10 ETH (full weekly allowance)
        treasuryModule.disburseETH(payable(vendor), 5 ether, keccak256("TX1"));
        treasuryModule.disburseETH(payable(vendor), 5 ether, keccak256("TX2"));
        assertEq(treasuryModule.remainingAllowance(address(0)), 0);

        // Any extra spend in same 7-day period reverts
        vm.expectRevert(abi.encodeWithSelector(TreasuryPolicyModule.PeriodAllowanceExceeded.selector, 1 ether, 0));
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("OVER_BUDGET"));

        // Warp 7 days -> automatic period reset
        vm.warp(block.timestamp + 7 days);
        assertEq(treasuryModule.remainingAllowance(address(0)), 10 ether);
        treasuryModule.disburseETH(payable(vendor), 3 ether, keccak256("NEXT_PERIOD_TX"));
        assertEq(treasuryModule.remainingAllowance(address(0)), 7 ether);
        vm.stopPrank();
    }

    function test_Guardian_Cancels_Queued_DAO_Proposal_In_Timelock() public {
        bytes memory suspiciousGrant = abi.encodeCall(
            accessManager.grantRoleWithPolicy,
            (Roles.SPENDER_ROLE, attacker, 0, uint48(block.timestamp + 30 days), 100, keccak256("SUSPICIOUS"))
        );

        vm.prank(voter1);
        uint256 proposalId = dao.propose(address(accessManager), suspiciousGrant, keccak256("BAD_PROP"));
        vm.roll(block.number + 3);

        vm.prank(voter1);
        dao.castVote(proposalId, LinearVotingDAO.VoteSupport.For);
        vm.prank(voter2);
        dao.castVote(proposalId, LinearVotingDAO.VoteSupport.For);

        vm.roll(block.number + 25);
        bytes32 opId = dao.queueProposal(proposalId);
        assertGt(accessManager.getSchedule(opId), 0);

        // GUARDIAN_ROLE cancels during 48h Timelock window
        vm.prank(guardianCouncil);
        accessManager.cancel(address(dao), address(accessManager), suspiciousGrant);

        assertEq(accessManager.getSchedule(opId), 0);
        assertEq(uint256(dao.state(proposalId)), uint256(LinearVotingDAO.ProposalState.Canceled));

        // Even after 48h, DAO cannot execute canceled proposal
        vm.warp(block.timestamp + DAO_EXEC_DELAY);
        vm.expectRevert(abi.encodeWithSelector(LinearVotingDAO.ProposalCanceledOrExpired.selector, proposalId));
        dao.executeProposal(proposalId);
    }

    function test_BreakGlass_SingleUse_ShortTTL_Immediate_And_AutoConsumed() public {
        address rescueOp = makeAddr("rescueOp");
        uint48 shortExpiry = uint48(block.timestamp + 30 minutes);

        // Break-Glass requires non-zero reasonHash and <= 1h TTL
        bytes memory badReason = abi.encodeCall(
            accessManager.grantBreakGlassRole,
            (Roles.SPENDER_ROLE, rescueOp, shortExpiry, bytes32(0))
        );
        _safeCallAMExpectRevert(badReason, abi.encodeWithSelector(DAOAccessManager.InvalidBreakGlassConfig.selector));

        bytes memory tooLongTtl = abi.encodeCall(
            accessManager.grantBreakGlassRole,
            (Roles.SPENDER_ROLE, rescueOp, uint48(block.timestamp + 2 hours), keccak256("EMERGENCY"))
        );
        _safeCallAMExpectRevert(tooLongTtl, abi.encodeWithSelector(DAOAccessManager.InvalidBreakGlassConfig.selector));

        // Valid Break-Glass grant takes effect immediately (0 grantDelay, 1 use)
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantBreakGlassRole,
                (Roles.SPENDER_ROLE, rescueOp, shortExpiry, keccak256("INCIDENT_2026_001"))
            )
        );

        IDAOAccessManager.RoleGrantExt memory ext = accessManager.getRoleGrantExt(Roles.SPENDER_ROLE, rescueOp);
        assertEq(ext.usesRemaining, 1);
        assertEq(ext.flags & accessManager.FLAG_BREAK_GLASS(), accessManager.FLAG_BREAK_GLASS());

        // 1st disbursement succeeds immediately
        vm.prank(rescueOp);
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("EMERGENCY_MOVE"));

        // Quota atomically reaches 0 -> STATUS_CONSUMED
        ext = accessManager.getRoleGrantExt(Roles.SPENDER_ROLE, rescueOp);
        assertEq(ext.usesRemaining, 0);
        assertEq(ext.status, accessManager.STATUS_CONSUMED());

        // 2nd disbursement must revert immediately
        vm.prank(rescueOp);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, rescueOp));
        treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("SECOND_TRY"));
    }

    function test_Timelocked_Spender_Schedule_And_Execute_Via_OZ_ConsumeScheduledOp() public {
        // Grant spenderAlice with 6-hour executionDelay
        _safeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.SPENDER_ROLE, spenderAlice, 6 hours, 0, 5, keccak256("DELAYED_SPENDER"))
            )
        );
        vm.warp(block.timestamp + SPENDER_GRANT_DELAY);

        bytes memory callData = abi.encodeCall(
            treasuryModule.disburseETH,
            (payable(vendor), 2 ether, keccak256("SCHEDULED_SPEND"))
        );

        // Direct call without scheduling reverts
        vm.prank(spenderAlice);
        vm.expectRevert();
        treasuryModule.disburseETH(payable(vendor), 2 ether, keccak256("SCHEDULED_SPEND"));

        // Schedule -> wait 6h -> execute directly via TreasuryPolicyModule (OZ consumeScheduledOp)
        vm.prank(spenderAlice);
        accessManager.schedule(address(treasuryModule), callData, 0);

        vm.warp(block.timestamp + 6 hours);
        uint256 vendorBefore = vendor.balance;
        vm.prank(spenderAlice);
        treasuryModule.disburseETH(payable(vendor), 2 ether, keccak256("SCHEDULED_SPEND"));

        assertEq(vendor.balance, vendorBefore + 2 ether);
        assertEq(accessManager.getRoleGrantExt(Roles.SPENDER_ROLE, spenderAlice).usesRemaining, 4);
    }

    function test_Safe_OwnerManager_3of5_SwapOwner_And_ThresholdBounds() public {
        address newOwner = makeAddr("newOwner6");
        address oldOwner = safeOwners[4];
        address prevOwner = safeOwners[3];

        // Swap owner via 3-of-5 Multi-sig
        _execSafeTx(
            address(safe),
            0,
            abi.encodeCall(safe.swapOwner, (prevOwner, oldOwner, newOwner)),
            Enum.Operation.Call
        );

        assertFalse(safe.isOwner(oldOwner));
        assertTrue(safe.isOwner(newOwner));
        assertEq(safe.getThreshold(), 3);

        // Setting threshold > ownerCount (6 > 5) must revert with GS201
        _execSafeTxExpectRevert(
            address(safe),
            0,
            abi.encodeCall(safe.changeThreshold, (6)),
            Enum.Operation.Call,
            bytes("GS201")
        );

        // Setting threshold == 0 must revert with GS202
        _execSafeTxExpectRevert(
            address(safe),
            0,
            abi.encodeCall(safe.changeThreshold, (0)),
            Enum.Operation.Call,
            bytes("GS202")
        );
    }
}
