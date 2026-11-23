// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IAccessManager} from "@openzeppelin/contracts/access/manager/IAccessManager.sol";

/**
 * @title IDAOAccessManager
 * @notice Extended interface for DAOAccessManager integrating OpenZeppelin AccessManager
 *         with temporal grants (TTL), usage quotas, O(1) epoch revocation, Static/Dynamic SoD,
 *         optional eligibility hooks, and event-based immutable audit trail.
 */
interface IDAOAccessManager is IAccessManager {
    struct RoleGrantExt {
        uint48 validUntil;
        uint32 usesRemaining;
        uint32 grantEpoch;
        uint8 status;
        uint8 flags;
    }

    struct RolePolicyExt {
        uint32 currentEpoch;
        bool frozen;
        address eligibilityHook;
    }

    function consumeRoleUse(address caller, bytes4 selector) external;

    function recordTreasuryDisbursement(
        address token,
        address recipient,
        address spender,
        uint256 amount,
        uint64 roleId,
        bytes32 reasonHash
    ) external;

    function currentExecutor() external view returns (address);

    function getRoleGrantExt(uint64 roleId, address account) external view returns (RoleGrantExt memory);

    function getRolePolicyExt(uint64 roleId) external view returns (RolePolicyExt memory);

    function isSoDConflict(uint64 roleA, uint64 roleB) external view returns (bool);

    function getSoDConflicts(uint64 roleId) external view returns (uint64[] memory);

    function adminCount() external view returns (uint256);

    function isTrackedAdmin(address account) external view returns (bool);
}
