// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IEligibilityHook} from "../interfaces/IEligibilityHook.sol";

/**
 * @title MockEligibilityHook
 * @notice Simulates a dynamic DID/VC or Hats-style eligibility oracle that can toggle eligibility
 *         or intentionally revert/consume excessive gas to test DAOAccessManager fail-closed handling.
 */
contract MockEligibilityHook is IEligibilityHook {
    mapping(uint64 roleId => mapping(address account => bool)) public eligible;
    bool public shouldRevert;

    function setEligible(uint64 roleId, address account, bool status) external {
        eligible[roleId][account] = status;
    }

    function setShouldRevert(bool flag) external {
        shouldRevert = flag;
    }

    function isEligible(address account, uint64 roleId) external view override returns (bool) {
        if (shouldRevert) revert("HookFailure");
        return eligible[roleId][account];
    }
}
