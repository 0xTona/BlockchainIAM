// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/**
 * @title IEligibilityHook
 * @notice Optional dynamic eligibility hook (e.g. DID/VC or Hats-style compliance module)
 *         queried via bounded staticcall during DAOAccessManager authorization checks.
 */
interface IEligibilityHook {
    /**
     * @notice Returns whether `account` currently satisfies external eligibility requirements for `roleId`.
     * @dev Must be view/pure; DAOAccessManager calls this via staticcall with a gas cap and fails closed.
     */
    function isEligible(address account, uint64 roleId) external view returns (bool);
}
