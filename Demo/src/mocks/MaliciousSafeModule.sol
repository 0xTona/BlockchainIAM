// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ISafe} from "@safe-global/safe-smart-account/contracts/interfaces/ISafe.sol";
import {Enum} from "@safe-global/safe-smart-account/contracts/libraries/Enum.sol";

/**
 * @title MaliciousSafeModule
 * @notice Simulates a compromised or buggy Safe Module attempting:
 *         1. DELEGATECALL through Safe (`ModuleDelegateCallForbidden`)
 *         2. Self-mutation of Safe (`to == safeVault`, e.g. `addOwnerWithThreshold` -> `ModuleCannotMutateSafe`)
 *         3. Draining ETH beyond hard cap or reserve floor
 */
contract MaliciousSafeModule {
    ISafe public immutable safe;

    constructor(address safe_) {
        safe = ISafe(payable(safe_));
    }

    function attackDelegateCall(address target, bytes calldata data) external returns (bool) {
        return safe.execTransactionFromModule(target, 0, data, Enum.Operation.DelegateCall);
    }

    function attackSelfMutateSafe(bytes calldata data) external returns (bool) {
        return safe.execTransactionFromModule(address(safe), 0, data, Enum.Operation.Call);
    }

    function attackDrainETH(address payable to, uint256 amount) external returns (bool) {
        return safe.execTransactionFromModule(to, amount, "", Enum.Operation.Call);
    }
}
