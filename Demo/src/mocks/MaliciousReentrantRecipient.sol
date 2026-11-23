// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {TreasuryPolicyModule} from "../treasury/TreasuryPolicyModule.sol";

/**
 * @title MaliciousReentrantRecipient
 * @notice Attempts reentrancy into TreasuryPolicyModule.disburseETH upon receiving ETH
 *         to verify CEI + ReentrancyGuard protection.
 */
contract MaliciousReentrantRecipient {
    TreasuryPolicyModule public immutable module;
    uint256 public attackAmount;
    uint256 public reenterAttempts;
    bool public reenterSucceeded;

    constructor(address module_) {
        module = TreasuryPolicyModule(module_);
    }

    function configureAttack(uint256 amount) external {
        attackAmount = amount;
        reenterAttempts = 0;
        reenterSucceeded = false;
    }

    receive() external payable {
        if (attackAmount > 0 && reenterAttempts == 0) {
            reenterAttempts++;
            try module.disburseETH(payable(address(this)), attackAmount, keccak256("REENTER")) {
                reenterSucceeded = true;
            } catch {
                reenterSucceeded = false;
            }
        }
    }
}
