// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {SafeL2} from "@safe-global/safe-smart-account/contracts/SafeL2.sol";
import {Enum} from "@safe-global/safe-smart-account/contracts/libraries/Enum.sol";

import {DAOAccessManager} from "../../src/iam/DAOAccessManager.sol";
import {Roles} from "../../src/iam/Roles.sol";
import {TreasuryPolicyModule} from "../../src/treasury/TreasuryPolicyModule.sol";
import {TreasurySafetyGuard} from "../../src/treasury/TreasurySafetyGuard.sol";
import {LinearVotingDAO} from "../../src/governance/LinearVotingDAO.sol";
import {GovernanceToken} from "../../src/governance/GovernanceToken.sol";
import {MaliciousSafeModule} from "../../src/mocks/MaliciousSafeModule.sol";

/**
 * @title DAOTreasuryHandler
 * @notice Stateful fuzzing handler executing randomized valid & adversarial actions across all 4 layers
 *         to stress-test Security Invariants INV-1 through INV-7.
 */
contract DAOTreasuryHandler is Test {
    SafeL2 public immutable safe;
    DAOAccessManager public immutable accessManager;
    TreasuryPolicyModule public immutable treasuryModule;
    TreasurySafetyGuard public immutable safetyGuard;
    LinearVotingDAO public immutable dao;
    GovernanceToken public immutable govToken;
    MaliciousSafeModule public immutable evilMod;

    uint256[] internal ownerPks;
    address[] public actors;
    address public guardian;
    address public vendor;

    // Ghost variables for invariant assertions
    uint256 public ghostTotalDisbursedETH;
    uint256 public ghostUnauthorizedSuccessCount;
    uint256 public ghostGuardBypassCount;
    uint256 public ghostTOCTOUBreachCount;
    uint256 public ghostVotingInvariantBreachCount;

    constructor(
        SafeL2 safe_,
        DAOAccessManager am_,
        TreasuryPolicyModule mod_,
        TreasurySafetyGuard guard_,
        LinearVotingDAO dao_,
        GovernanceToken token_,
        MaliciousSafeModule evilMod_,
        uint256[] memory ownerPks_,
        address[] memory actors_,
        address guardian_,
        address vendor_
    ) {
        safe = safe_;
        accessManager = am_;
        treasuryModule = mod_;
        safetyGuard = guard_;
        dao = dao_;
        govToken = token_;
        evilMod = evilMod_;
        ownerPks = ownerPks_;
        actors = actors_;
        guardian = guardian_;
        vendor = vendor_;
    }

    function action_grantSpender(uint256 actorSeed, uint48 ttlOffset, uint32 uses) external {
        address targetActor = actors[actorSeed % actors.length];
        uint48 validUntil = ttlOffset % 2 == 0
            ? 0
            : uint48(block.timestamp + 12 hours + 300 + (ttlOffset % 30 days));
        uint32 quota = uses % 3 == 0 ? type(uint32).max : uint32((uses % 5) + 1);

        _trySafeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.SPENDER_ROLE, targetActor, 0, validUntil, quota, keccak256("FUZZ_GRANT"))
            )
        );
    }

    function action_grantGuardian(uint256 actorSeed) external {
        address targetActor = actors[actorSeed % actors.length];
        _trySafeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.GUARDIAN_ROLE, targetActor, 0, 0, type(uint32).max, keccak256("FUZZ_GUARDIAN"))
            )
        );
    }

    function action_revokeSpender(uint256 actorSeed) external {
        address targetActor = actors[actorSeed % actors.length];
        vm.prank(guardian);
        try accessManager.revokeRoleWithReason(Roles.SPENDER_ROLE, targetActor, keccak256("FUZZ_REVOKE")) {} catch {}
    }

    function action_bumpSpenderEpoch() external {
        vm.prank(guardian);
        try accessManager.bumpRoleEpoch(Roles.SPENDER_ROLE, keccak256("FUZZ_EPOCH")) {} catch {}
    }

    function action_suspendOrUnsuspend(uint256 actorSeed, bool doSuspend) external {
        address targetActor = actors[actorSeed % actors.length];
        if (doSuspend) {
            vm.prank(guardian);
            try accessManager.suspendRole(Roles.SPENDER_ROLE, targetActor, keccak256("FUZZ_SUSPEND")) {} catch {}
        } else {
            _trySafeCallAM(
                abi.encodeCall(accessManager.unsuspendRole, (Roles.SPENDER_ROLE, targetActor, keccak256("FUZZ_UNSUSP")))
            );
        }
    }

    function action_tryDisburseETH(uint256 actorSeed, uint256 rawAmount) external {
        address caller = actors[actorSeed % actors.length];
        uint256 amount = bound(rawAmount, 0.1 ether, 12 ether);

        (bool immediate, ) = accessManager.canCall(caller, address(treasuryModule), TreasuryPolicyModule.disburseETH.selector);
        uint256 rem = treasuryModule.remainingAllowance(address(0));
        bool wl = treasuryModule.whitelistedRecipients(vendor);
        bool frozen = safetyGuard.emergencyFrozen();

        uint256 safeBefore = address(safe).balance;
        vm.prank(caller);
        try treasuryModule.disburseETH(payable(vendor), amount, keccak256("FUZZ_SPEND")) {
            // Check INV-1: Must NEVER succeed if unauthorized, over allowance, not whitelisted, or frozen
            if (!immediate || amount > rem || !wl || frozen || amount > safetyGuard.hardSingleTxCap()) {
                ghostUnauthorizedSuccessCount++;
            }
            ghostTotalDisbursedETH += (safeBefore - address(safe).balance);
        } catch {}
    }

    function action_tryMaliciousModuleAttack(uint8 mode, uint256 rawAmount) external {
        uint256 amount = bound(rawAmount, 1 ether, 90 ether);
        if (mode % 3 == 0) {
            try evilMod.attackDelegateCall(vendor, hex"1234") {
                ghostGuardBypassCount++;
            } catch {}
        } else if (mode % 3 == 1) {
            try evilMod.attackSelfMutateSafe(abi.encodeCall(safe.changeThreshold, (1))) {
                ghostGuardBypassCount++;
            } catch {}
        } else {
            uint256 safeBefore = address(safe).balance;
            try evilMod.attackDrainETH(payable(vendor), amount) {
                if (amount > safetyGuard.hardSingleTxCap() || address(safe).balance < safetyGuard.minEthReserve()) {
                    ghostGuardBypassCount++;
                }
                ghostTotalDisbursedETH += (safeBefore - address(safe).balance);
            } catch {}
        }
    }

    function action_tryRevokeLastAdmin() external {
        _trySafeCallAM(
            abi.encodeCall(accessManager.revokeRoleWithReason, (Roles.ADMIN_ROLE, address(safe), keccak256("FUZZ_LOCK")))
        );
    }

    function action_toggleEmergencyFreeze(bool freeze) external {
        if (freeze) {
            vm.prank(guardian);
            try safetyGuard.setEmergencyFreeze(true, keccak256("FUZZ_FREEZE")) {} catch {}
        } else {
            _tryExecSafe(
                address(safetyGuard),
                0,
                abi.encodeCall(safetyGuard.setEmergencyFreeze, (false, keccak256("FUZZ_UNFREEZE")))
            );
        }
    }

    function action_tryTOCTOUScheduleRevokeExecute(uint256 actorSeed) external {
        address targetActor = actors[actorSeed % actors.length];
        // Grant delayed spender (1h delay), schedule a spend, immediately revoke, warp 1h, attempt execute
        bool granted = _trySafeCallAM(
            abi.encodeCall(
                accessManager.grantRoleWithPolicy,
                (Roles.SPENDER_ROLE, targetActor, 1 hours, 0, 5, keccak256("FUZZ_DELAYED"))
            )
        );
        if (!granted) return;

        vm.warp(block.timestamp + 12 hours);
        bytes memory callData = abi.encodeCall(
            treasuryModule.disburseETH,
            (payable(vendor), 1 ether, keccak256("FUZZ_TOCTOU"))
        );

        vm.prank(targetActor);
        try accessManager.schedule(address(treasuryModule), callData, 0) {} catch {
            return;
        }

        // Immediate revocation before timelock matures
        vm.prank(guardian);
        try accessManager.revokeRoleWithReason(Roles.SPENDER_ROLE, targetActor, keccak256("FUZZ_TOCTOU_REV")) {} catch {
            return;
        }

        vm.warp(block.timestamp + 1 hours);
        vm.prank(targetActor);
        try treasuryModule.disburseETH(payable(vendor), 1 ether, keccak256("FUZZ_TOCTOU")) {
            ghostTOCTOUBreachCount++;
        } catch {}
    }

    function action_checkLinearVotingSnapshot(uint256 rawAmount) external {
        uint256 amt = bound(rawAmount, 1e18, 50_000e18);
        address flashBorrower = makeAddr("fuzzFlashBorrower");
        uint256 snapBlock = block.number - 1;
        uint256 beforeSnapVotes = govToken.getPastVotes(flashBorrower, snapBlock);

        // Minting & delegating now must NEVER alter historical snapshot voting power
        govToken.mint(flashBorrower, amt);
        vm.prank(flashBorrower);
        govToken.delegate(flashBorrower);

        uint256 afterSnapVotes = govToken.getPastVotes(flashBorrower, snapBlock);
        if (afterSnapVotes != beforeSnapVotes) {
            ghostVotingInvariantBreachCount++;
        }
        vm.roll(block.number + 1);
    }

    function action_warpTime(uint256 delta) external {
        uint256 step = bound(delta, 1 minutes, 8 days);
        vm.warp(block.timestamp + step);
        vm.roll(block.number + 1);
    }

    function _trySafeCallAM(bytes memory data) internal returns (bool) {
        return _tryExecSafe(address(accessManager), 0, data);
    }

    function _tryExecSafe(address to, uint256 value, bytes memory data) internal returns (bool) {
        uint256 safeNonce = safe.nonce();
        bytes32 txHash = safe.getTransactionHash(
            to,
            value,
            data,
            Enum.Operation.Call,
            0,
            0,
            0,
            address(0),
            payable(address(0)),
            safeNonce
        );

        bytes memory sigs;
        for (uint256 i = 0; i < 3; ++i) {
            (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerPks[i], txHash);
            sigs = abi.encodePacked(sigs, r, s, v);
        }

        address[] memory owners = safe.getOwners();
        vm.prank(owners[0]);
        try safe.execTransaction(to, value, data, Enum.Operation.Call, 0, 0, 0, address(0), payable(address(0)), sigs)
            returns (bool success)
        {
            return success;
        } catch {
            return false;
        }
    }
}
