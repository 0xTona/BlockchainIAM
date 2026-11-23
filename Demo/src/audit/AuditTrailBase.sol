// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/**
 * @title AuditTrailBase
 * @notice Event-based immutable on-chain audit trail combining:
 *         1. Structured indexed events (<= 3 indexed params / LOG4) for efficient off-chain filtering
 *         2. Zero on-chain storage overhead (no SSTORE for audit logs)
 *         3. Zero plaintext PII on-chain (reasons stored strictly as salted `bytes32 reasonHash`).
 */
abstract contract AuditTrailBase {
    // --- Revocation sub-types for RolePolicyRevoked ---
    uint8 public constant REVOKE_EXPLICIT = 1;
    uint8 public constant REVOKE_RENOUNCED = 2;
    uint8 public constant REVOKE_SUSPENDED = 3;
    uint8 public constant REVOKE_CONSUMED = 4;

    // --- Structured Indexed Events (<= 3 indexed params / LOG4) ---

    event RolePolicyGranted(
        uint64 indexed roleId,
        address indexed account,
        address indexed actor,
        uint48 validFrom,
        uint48 validUntil,
        uint32 usesRemaining,
        uint32 executionDelay,
        uint32 grantEpoch,
        bytes32 reasonHash
    );

    event RolePolicyRevoked(
        uint64 indexed roleId,
        address indexed account,
        address indexed actor,
        uint8 revokeType,
        bytes32 reasonHash
    );

    event RolePolicyUnsuspended(
        uint64 indexed roleId,
        address indexed account,
        address indexed actor,
        bytes32 reasonHash
    );

    event RoleEpochBumped(
        uint64 indexed roleId,
        address indexed actor,
        uint32 newEpoch,
        bytes32 reasonHash
    );

    event SoDPolicyUpdated(
        uint64 indexed roleA,
        uint64 indexed roleB,
        address indexed actor,
        bool mutuallyExclusive,
        bytes32 reasonHash
    );

    event TreasuryDisbursed(
        address indexed token,
        address indexed recipient,
        address indexed spender,
        uint256 amount,
        uint64 roleId,
        bytes32 reasonHash
    );

    event BreakGlassActivated(
        uint64 indexed roleId,
        address indexed account,
        address indexed actor,
        uint48 validUntil,
        bytes32 reasonHash
    );
}
