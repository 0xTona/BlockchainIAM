// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/**
 * @title Roles
 * @notice Canonical uint64 role identifiers for the DAO Treasury IAM system.
 *         Compatible with OpenZeppelin AccessManager (ADMIN_ROLE = 0, PUBLIC_ROLE = type(uint64).max).
 */
library Roles {
    uint64 internal constant ADMIN_ROLE = type(uint64).min; // 0 (Safe Multi-sig M-of-N)
    uint64 internal constant DAO_EXECUTOR_ROLE = 1; // LinearVotingDAO contract
    uint64 internal constant TREASURY_MANAGER_ROLE = 2; // Finance / Treasury Manager
    uint64 internal constant SPENDER_ROLE = 3; // Daily Operator / Accountant
    uint64 internal constant GUARDIAN_ROLE = 4; // Security Council (Defense-only)
    uint64 internal constant PUBLIC_ROLE = type(uint64).max; // 2^64 - 1
}
