// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessManager} from "@openzeppelin/contracts/access/manager/AccessManager.sol";
import {IAccessManager} from "@openzeppelin/contracts/access/manager/IAccessManager.sol";
import {IAccessManaged} from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import {EnumerableSet} from "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {AuditTrailBase} from "../audit/AuditTrailBase.sol";
import {IEligibilityHook} from "../interfaces/IEligibilityHook.sol";
import {IDAOAccessManager} from "../interfaces/IDAOAccessManager.sol";
import {Roles} from "./Roles.sol";

/**
 * @title DAOAccessManager
 * @notice Layer-2 IAM Policy Administration & Decision Point (PAP + PDP).
 *         Inherits OpenZeppelin AccessManager v5.x and extends it with:
 *         - Compact 128-bit RoleGrantExt slot (validUntil TTL, usesRemaining quota, grantEpoch, status, flags)
 *         - O(1) mass revocation via `bumpRoleEpoch` (initialized at epoch 1)
 *         - Temporary suspension (`suspendRole` / `unsuspendRole`) with SoD/TTL/Epoch re-validation
 *         - Static & Dynamic Separation of Duties (SoD) with bounded conflict lists (<= 8 per role)
 *         - Optional dynamic `IEligibilityHook` (bounded staticcall, fail-closed)
 *         - Break-Glass Access Control (BGAC: 1-use, <= 1h TTL, mandatory reasonHash)
 *         - LastAdminLockout protection via EnumerableSet of active admins
 *         - Event-based immutable audit trail (`AuditTrailBase`)
 */
contract DAOAccessManager is AccessManager, AuditTrailBase, IDAOAccessManager {
    using EnumerableSet for EnumerableSet.AddressSet;

    // --- Role Grant Status Constants ---
    uint8 public constant STATUS_NONE = 0;
    uint8 public constant STATUS_ACTIVE = 1;
    uint8 public constant STATUS_SUSPENDED = 2;
    uint8 public constant STATUS_REVOKED = 3;
    uint8 public constant STATUS_CONSUMED = 4;

    // --- Role Grant Flag Bits ---
    uint8 public constant FLAG_BREAK_GLASS = 1 << 0;

    // --- Security Bounds ---
    uint48 public constant MIN_GRANT_DURATION = 300; // 5 minutes (mitigates validator timestamp drift)
    uint48 public constant MAX_BREAK_GLASS_DURATION = 1 hours;
    uint256 public constant MAX_SOD_CONFLICTS_PER_ROLE = 8;
    uint256 private constant ELIGIBILITY_HOOK_GAS = 50_000;

    // --- Custom Errors ---
    error InvalidAccount();
    error InvalidRole(uint64 roleId);
    error InvalidValidUntil(uint48 validUntil, uint48 minRequired);
    error InvalidBreakGlassConfig();
    error AdminGrantMustBePermanent();
    error LastAdminLockout();
    error SoDConflictDetected(uint64 roleId, uint64 conflictingRoleId, address account);
    error SoDLimitReached(uint64 roleId);
    error InvalidSoDPair(uint64 roleA, uint64 roleB);
    error RoleNotActive(uint64 roleId, address account);
    error RoleNotSuspended(uint64 roleId, address account);
    error RoleGrantExpiredOrStale(uint64 roleId, address account);
    error RoleUsesExhausted(uint64 roleId, address account);
    error UnauthorizedAction(address caller, uint64 requiredRole);
    error UnauthorizedConsumeTarget(address target, bytes4 selector);
    error UnauthorizedTreasuryRecorder(address caller);
    error LockedSelector(bytes4 selector);
    error CannotCloseManager();

    // --- Extended Storage ---
    mapping(uint64 roleId => mapping(address account => RoleGrantExt)) private _roleGrantExt;
    mapping(uint64 roleId => RolePolicyExt) private _rolePolicyExt;

    // Static & Dynamic SoD storage (symmetric, bounded to MAX_SOD_CONFLICTS_PER_ROLE)
    mapping(uint64 roleA => mapping(uint64 roleB => bool)) private _sodConflicts;
    mapping(uint64 roleId => uint64[]) private _sodConflictList;

    // Active admin tracker for LastAdminLockout protection
    EnumerableSet.AddressSet private _admins;

    // Authorized targets/selectors for consumeRoleUse & treasury audit recording
    mapping(address target => mapping(bytes4 selector => bool)) private _configuredSelectors;
    mapping(address module => bool) public authorizedTreasuryModules;

    // Execution context for accurate actor attribution during AccessManager.execute()
    address private _currentExecutor;

    // Transient-like call context for passing policy fields into overridden _grantRole / _revokeRole
    bool private _hasPendingGrantPolicy;
    uint48 private _pendingValidUntil;
    uint32 private _pendingUsesRemaining;
    uint8 private _pendingFlags;
    bytes32 private _pendingReasonHash;
    uint8 private _pendingRevokeType;

    // --- Extra Events ---
    event RoleFrozenUpdated(
        uint64 indexed roleId,
        address indexed actor,
        bool frozen,
        bytes32 reasonHash
    );

    event RoleEligibilityHookUpdated(
        uint64 indexed roleId,
        address indexed hook,
        address indexed actor,
        bytes32 reasonHash
    );

    event TreasuryModuleAuthorizationUpdated(address indexed module, bool authorized);

    constructor(address initialAdmin) AccessManager(initialAdmin) {}

    // =========================================================================
    //                        CORE OVERRIDES (OZ ACCESSMANAGER)
    // =========================================================================

    /// @inheritdoc AccessManager
    function hasRole(
        uint64 roleId,
        address account
    ) public view virtual override(AccessManager, IAccessManager) returns (bool isMember, uint32 executionDelay) {
        if (roleId == PUBLIC_ROLE) {
            return (true, 0);
        }

        (bool active, uint32 currentDelay) = _isBaseRoleActive(roleId, account);
        if (!active) {
            return (false, 0);
        }

        // Dynamic SoD check (enforces SoD even if a conflict rule was added retroactively)
        if (_hasActiveSoDConflict(roleId, account)) {
            return (false, 0);
        }

        return (true, currentDelay);
    }

    /// @inheritdoc AccessManager
    function canCall(
        address caller,
        address target,
        bytes4 selector
    ) public view virtual override(AccessManager, IAccessManager) returns (bool immediate, uint32 delay) {
        if (isTargetClosed(target)) {
            return (false, 0);
        }
        if (caller == address(this)) {
            return super.canCall(caller, target, selector);
        }
        // OZ v5.7 hardening: reserve setAuthority(address) strictly for ADMIN_ROLE + targetAdminDelay
        if (selector == IAccessManaged.setAuthority.selector) {
            (bool isAdmin, uint32 executionDelay) = hasRole(ADMIN_ROLE, caller);
            uint32 adminDelay = getTargetAdminDelay(target);
            uint32 setAuthorityDelay = uint32(Math.max(executionDelay, adminDelay));
            return isAdmin ? (setAuthorityDelay == 0, setAuthorityDelay) : (false, 0);
        }
        uint64 roleId = getTargetFunctionRole(target, selector);
        (bool isMember, uint32 currentDelay) = hasRole(roleId, caller);
        return isMember ? (currentDelay == 0, currentDelay) : (false, 0);
    }

    /// @inheritdoc AccessManager
    function execute(
        address target,
        bytes calldata data
    ) public payable virtual override(AccessManager, IAccessManager) returns (uint32) {
        address prevExecutor = _currentExecutor;
        _currentExecutor = _msgSender();
        uint32 nonce = super.execute(target, data);
        _currentExecutor = prevExecutor;
        return nonce;
    }

    /// @inheritdoc AccessManager
    function setTargetClosed(
        address target,
        bool closed
    ) public virtual override(AccessManager, IAccessManager) {
        if (closed) {
            // Guardian can close operational targets immediately (circuit breaker), but never the manager itself.
            (bool isGuardian, ) = hasRole(Roles.GUARDIAN_ROLE, _msgSender());
            if (isGuardian && target != address(this)) {
                _setTargetClosed(target, true);
                return;
            }
        }
        super.setTargetClosed(target, closed);
    }

    /// @inheritdoc AccessManager
    function _setTargetFunctionRole(address target, bytes4 selector, uint64 roleId) internal virtual override {
        if (selector == IAccessManaged.setAuthority.selector) {
            revert LockedSelector(selector);
        }
        super._setTargetFunctionRole(target, selector, roleId);
        _configuredSelectors[target][selector] = true;
    }

    /// @inheritdoc AccessManager
    function _grantRole(
        uint64 roleId,
        address account,
        uint32 grantDelay,
        uint32 executionDelay
    ) internal virtual override returns (bool) {
        if (account == address(0)) {
            revert InvalidAccount();
        }
        if (roleId == PUBLIC_ROLE) {
            revert AccessManagerLockedRole(roleId);
        }

        uint48 validUntil = _hasPendingGrantPolicy ? _pendingValidUntil : 0;
        uint32 usesRemaining = _hasPendingGrantPolicy ? _pendingUsesRemaining : type(uint32).max;
        uint8 flags = _hasPendingGrantPolicy ? _pendingFlags : 0;
        bytes32 reasonHash = _hasPendingGrantPolicy ? _pendingReasonHash : bytes32(0);

        // Enforce ADMIN_ROLE permanence to prevent expiry/consumption lockout
        if (roleId == ADMIN_ROLE) {
            if (validUntil != 0 || usesRemaining != type(uint32).max || (flags & FLAG_BREAK_GLASS) != 0) {
                revert AdminGrantMustBePermanent();
            }
        }

        // Static SoD check across both ACTIVE and PENDING_ACTIVE conflicting roles
        _checkStaticSoD(roleId, account);

        // Lazy epoch initialization at 1 so default slot value (0) never matches
        uint32 curEpoch = _rolePolicyExt[roleId].currentEpoch;
        if (curEpoch == 0) {
            curEpoch = 1;
            _rolePolicyExt[roleId].currentEpoch = 1;
        }

        // If previous OZ Access exists but is stale (expired/consumed/revoked/old epoch),
        // clear it first so re-grant goes through full grantDelay as a fresh member.
        (uint48 prevSince, , , ) = getAccess(roleId, account);
        if (prevSince != 0 && !_isActiveOrPending(roleId, account)) {
            super._revokeRole(roleId, account);
        }

        bool newMember = super._grantRole(roleId, account, grantDelay, executionDelay);
        (uint48 effectiveSince, , , ) = getAccess(roleId, account);

        // Validate temporal bounds
        if ((flags & FLAG_BREAK_GLASS) != 0) {
            if (
                validUntil <= uint48(block.timestamp) ||
                validUntil > uint48(block.timestamp) + MAX_BREAK_GLASS_DURATION ||
                usesRemaining != 1 ||
                reasonHash == bytes32(0)
            ) {
                revert InvalidBreakGlassConfig();
            }
        } else {
            if (usesRemaining == 0) {
                revert RoleUsesExhausted(roleId, account);
            }
            if (validUntil != 0) {
                uint48 minRequired = effectiveSince + MIN_GRANT_DURATION;
                if (validUntil < minRequired) {
                    revert InvalidValidUntil(validUntil, minRequired);
                }
            }
        }

        _roleGrantExt[roleId][account] = RoleGrantExt({
            validUntil: validUntil,
            usesRemaining: usesRemaining,
            grantEpoch: curEpoch,
            status: STATUS_ACTIVE,
            flags: flags
        });

        if (roleId == ADMIN_ROLE) {
            _admins.add(account);
        }

        _emitGrantAudit(roleId, account, effectiveSince, executionDelay, reasonHash);
        return newMember;
    }

    function _emitGrantAudit(
        uint64 roleId,
        address account,
        uint48 effectiveSince,
        uint32 executionDelay,
        bytes32 reasonHash
    ) internal {
        RoleGrantExt memory ext = _roleGrantExt[roleId][account];
        address actor = _effectiveActor();

        emit RolePolicyGranted(
            roleId,
            account,
            actor,
            effectiveSince,
            ext.validUntil,
            ext.usesRemaining,
            executionDelay,
            ext.grantEpoch,
            reasonHash
        );

        if ((ext.flags & FLAG_BREAK_GLASS) != 0) {
            emit BreakGlassActivated(roleId, account, actor, ext.validUntil, reasonHash);
        }
    }

    /// @inheritdoc AccessManager
    function _revokeRole(uint64 roleId, address account) internal virtual override returns (bool) {
        if (roleId == PUBLIC_ROLE) {
            revert AccessManagerLockedRole(roleId);
        }
        if (roleId == ADMIN_ROLE && !_hasAnotherActiveAdmin(account)) {
            revert LastAdminLockout();
        }

        bool revoked = super._revokeRole(roleId, account);
        if (!revoked) {
            return false;
        }

        uint8 revokeType = _pendingRevokeType != 0 ? _pendingRevokeType : REVOKE_EXPLICIT;
        bytes32 reasonHash = _pendingReasonHash;

        RoleGrantExt storage ext = _roleGrantExt[roleId][account];
        ext.status = revokeType == REVOKE_CONSUMED ? STATUS_CONSUMED : STATUS_REVOKED;
        ext.usesRemaining = 0;

        if (roleId == ADMIN_ROLE) {
            _admins.remove(account);
        }

        address actor = _effectiveActor();
        emit RolePolicyRevoked(roleId, account, actor, revokeType, reasonHash);
        return true;
    }

    /// @inheritdoc AccessManager
    function renounceRole(
        uint64 roleId,
        address callerConfirmation
    ) public virtual override(AccessManager, IAccessManager) {
        renounceRoleWithReason(roleId, callerConfirmation, bytes32(0));
    }

    // =========================================================================
    //                     EXTENDED GRANTING & REVOCATION API
    // =========================================================================

    /**
     * @notice Grants a role with full temporal (validUntil), quota (usesRemaining), and audit (reasonHash) context.
     * @dev Callable by ADMIN_ROLE or getRoleAdmin(roleId) directly, OR via DAOAccessManager.execute()
     *      after Timelock (e.g., LinearVotingDAO holding DAO_EXECUTOR_ROLE).
     */
    function grantRoleWithPolicy(
        uint64 roleId,
        address account,
        uint32 executionDelay,
        uint48 validUntil,
        uint32 usesRemaining,
        bytes32 reasonHash
    ) external returns (bool) {
        _authorizeRoleAdminOrManager(roleId);

        _hasPendingGrantPolicy = true;
        _pendingValidUntil = validUntil;
        _pendingUsesRemaining = usesRemaining;
        _pendingFlags = 0;
        _pendingReasonHash = reasonHash;

        bool newMember = _grantRole(roleId, account, getRoleGrantDelay(roleId), executionDelay);

        _clearPendingContext();
        return newMember;
    }

    /**
     * @notice Break-Glass Access Control (BGAC): emergency single-use grant with <= 1h TTL and zero grantDelay.
     * @dev Restricted strictly to ADMIN_ROLE (Safe Multi-sig). Cannot grant ADMIN_ROLE or PUBLIC_ROLE.
     */
    function grantBreakGlassRole(
        uint64 roleId,
        address account,
        uint48 validUntil,
        bytes32 reasonHash
    ) external returns (bool) {
        if (roleId == ADMIN_ROLE || roleId == PUBLIC_ROLE) {
            revert InvalidRole(roleId);
        }
        _authorizeStrictAdmin();

        _hasPendingGrantPolicy = true;
        _pendingValidUntil = validUntil;
        _pendingUsesRemaining = 1;
        _pendingFlags = FLAG_BREAK_GLASS;
        _pendingReasonHash = reasonHash;

        // Break-glass takes effect immediately (grantDelay = 0, executionDelay = 0)
        bool newMember = _grantRole(roleId, account, 0, 0);

        _clearPendingContext();
        return newMember;
    }

    /**
     * @notice Immediately revokes `roleId` from `account` with a salted off-chain reasonHash.
     * @dev Callable immediately by ADMIN_ROLE, getRoleAdmin(roleId), or the role's guardian
     *      (Guardian can never revoke ADMIN_ROLE).
     */
    function revokeRoleWithReason(uint64 roleId, address account, bytes32 reasonHash) external returns (bool) {
        _authorizeRevoker(roleId);

        _pendingRevokeType = REVOKE_EXPLICIT;
        _pendingReasonHash = reasonHash;

        bool revoked = _revokeRole(roleId, account);

        _clearPendingContext();
        return revoked;
    }

    /**
     * @notice Self-revocation with audit reasonHash (immediate defense if key is compromised).
     */
    function renounceRoleWithReason(uint64 roleId, address callerConfirmation, bytes32 reasonHash) public {
        if (callerConfirmation != _msgSender()) {
            revert AccessManagerBadConfirmation();
        }
        _pendingRevokeType = REVOKE_RENOUNCED;
        _pendingReasonHash = reasonHash;

        _revokeRole(roleId, callerConfirmation);

        _clearPendingContext();
    }

    /**
     * @notice Temporarily suspends an active/pending grant without deleting OZ Access metadata.
     */
    function suspendRole(uint64 roleId, address account, bytes32 reasonHash) external {
        if (roleId == PUBLIC_ROLE) revert InvalidRole(roleId);
        _authorizeRevoker(roleId);
        if (roleId == ADMIN_ROLE && !_hasAnotherActiveAdmin(account)) {
            revert LastAdminLockout();
        }

        RoleGrantExt storage ext = _roleGrantExt[roleId][account];
        if (ext.status != STATUS_ACTIVE) {
            revert RoleNotActive(roleId, account);
        }

        ext.status = STATUS_SUSPENDED;

        address actor = _effectiveActor();
        emit RolePolicyRevoked(roleId, account, actor, REVOKE_SUSPENDED, reasonHash);
    }

    /**
     * @notice Restores a suspended grant after re-validating Epoch, TTL, Quota, and Static SoD.
     * @dev Callable by ADMIN_ROLE or getRoleAdmin(roleId) (not Guardian alone).
     */
    function unsuspendRole(uint64 roleId, address account, bytes32 reasonHash) external {
        if (roleId == PUBLIC_ROLE) revert InvalidRole(roleId);
        _authorizeRoleAdminOrManager(roleId);

        RoleGrantExt storage ext = _roleGrantExt[roleId][account];
        if (ext.status != STATUS_SUSPENDED) {
            revert RoleNotSuspended(roleId, account);
        }

        uint32 curEpoch = _rolePolicyExt[roleId].currentEpoch;
        if (
            curEpoch == 0 ||
            ext.grantEpoch != curEpoch ||
            (ext.validUntil != 0 && block.timestamp >= ext.validUntil) ||
            ext.usesRemaining == 0
        ) {
            revert RoleGrantExpiredOrStale(roleId, account);
        }

        // Re-check Static SoD in case account received a conflicting role while suspended
        _checkStaticSoD(roleId, account);

        ext.status = STATUS_ACTIVE;

        address actor = _effectiveActor();
        emit RolePolicyUnsuspended(roleId, account, actor, reasonHash);
    }

    /**
     * @notice O(1) mass revocation: increments `currentEpoch` for `roleId`, immediately invalidating
     *         all existing holders of that role in a single SSTORE without Gas Limit DoS.
     * @dev Forbidden on ADMIN_ROLE and PUBLIC_ROLE (prevents LastAdminLockout).
     */
    function bumpRoleEpoch(uint64 roleId, bytes32 reasonHash) external returns (uint32 newEpoch) {
        if (roleId == ADMIN_ROLE) revert LastAdminLockout();
        if (roleId == PUBLIC_ROLE) revert InvalidRole(roleId);
        _authorizeRevoker(roleId);

        uint32 prevEpoch = _rolePolicyExt[roleId].currentEpoch;
        // Checked arithmetic (Solidity ^0.8.24) prevents uint32 wraparound resurrection
        newEpoch = prevEpoch == 0 ? 2 : prevEpoch + 1;
        _rolePolicyExt[roleId].currentEpoch = newEpoch;

        address actor = _effectiveActor();
        emit RoleEpochBumped(roleId, actor, newEpoch, reasonHash);
    }

    /**
     * @notice Circuit-breaker freeze/unfreeze for a specific role.
     * @dev Guardian can freeze guarded roles immediately; only ADMIN_ROLE can unfreeze.
     */
    function setRoleFrozen(uint64 roleId, bool frozen, bytes32 reasonHash) external {
        if (roleId == ADMIN_ROLE) revert LastAdminLockout();
        if (roleId == PUBLIC_ROLE) revert InvalidRole(roleId);
        if (frozen) {
            _authorizeRevoker(roleId);
        } else {
            _authorizeStrictAdmin();
        }

        _rolePolicyExt[roleId].frozen = frozen;

        address actor = _effectiveActor();
        emit RoleFrozenUpdated(roleId, actor, frozen, reasonHash);
    }

    // =========================================================================
    //               POLICY CONFIGURATION (SOD, ELIGIBILITY HOOKS, MODULES)
    // =========================================================================

    /**
     * @notice Configures a symmetric Separation of Duties (SoD) conflict between `roleA` and `roleB`.
     */
    function setSoDConflict(uint64 roleA, uint64 roleB, bool mutuallyExclusive, bytes32 reasonHash) external {
        _authorizeStrictAdmin();
        if (roleA == roleB || roleA == PUBLIC_ROLE || roleB == PUBLIC_ROLE) {
            revert InvalidSoDPair(roleA, roleB);
        }

        bool current = _sodConflicts[roleA][roleB];
        if (current != mutuallyExclusive) {
            _sodConflicts[roleA][roleB] = mutuallyExclusive;
            _sodConflicts[roleB][roleA] = mutuallyExclusive;

            if (mutuallyExclusive) {
                if (
                    _sodConflictList[roleA].length >= MAX_SOD_CONFLICTS_PER_ROLE ||
                    _sodConflictList[roleB].length >= MAX_SOD_CONFLICTS_PER_ROLE
                ) {
                    revert SoDLimitReached(
                        _sodConflictList[roleA].length >= MAX_SOD_CONFLICTS_PER_ROLE ? roleA : roleB
                    );
                }
                _sodConflictList[roleA].push(roleB);
                _sodConflictList[roleB].push(roleA);
            } else {
                _removeFromArray(_sodConflictList[roleA], roleB);
                _removeFromArray(_sodConflictList[roleB], roleA);
            }
        }

        address actor = _effectiveActor();
        emit SoDPolicyUpdated(roleA, roleB, actor, mutuallyExclusive, reasonHash);
    }

    /**
     * @notice Attaches or removes an optional dynamic `IEligibilityHook` for `roleId`.
     * @dev Disallowed on ADMIN_ROLE and PUBLIC_ROLE to prevent admin lockout via external hook failure.
     */
    function setRoleEligibilityHook(uint64 roleId, address hook, bytes32 reasonHash) external {
        if (roleId == ADMIN_ROLE || roleId == PUBLIC_ROLE) {
            revert InvalidRole(roleId);
        }
        _authorizeStrictAdmin();

        _rolePolicyExt[roleId].eligibilityHook = hook;

        address actor = _effectiveActor();
        emit RoleEligibilityHookUpdated(roleId, hook, actor, reasonHash);
    }

    /**
     * @notice Registers a TreasuryPolicyModule contract allowed to emit treasury disbursement audit records.
     */
    function setAuthorizedTreasuryModule(address module, bool authorized) external {
        _authorizeStrictAdmin();
        if (module == address(0)) revert InvalidAccount();
        authorizedTreasuryModules[module] = authorized;
        emit TreasuryModuleAuthorizationUpdated(module, authorized);
    }

    // =========================================================================
    //                ATOMIC QUOTA CONSUMPTION & TREASURY AUDIT HOOK
    // =========================================================================

    /**
     * @notice Atomically decrements `usesRemaining` for a finite-use grant when called by a configured target.
     * @dev Called inside `TreasuryPolicyModule._checkCanCall` (after OZ `restricted` passes, before external call).
     */
    function consumeRoleUse(address caller, bytes4 selector) external override {
        address target = _msgSender();
        if (!_configuredSelectors[target][selector]) {
            revert UnauthorizedConsumeTarget(target, selector);
        }

        uint64 roleId = getTargetFunctionRole(target, selector);
        if (roleId == PUBLIC_ROLE) {
            return;
        }

        address subject = caller == address(this) ? _currentExecutor : caller;
        RoleGrantExt storage ext = _roleGrantExt[roleId][subject];
        if (ext.usesRemaining == type(uint32).max) {
            return;
        }
        if (ext.usesRemaining == 0) {
            revert RoleUsesExhausted(roleId, subject);
        }

        ext.usesRemaining -= 1;
        if (ext.usesRemaining == 0) {
            _pendingRevokeType = REVOKE_CONSUMED;
            _pendingReasonHash = keccak256(abi.encode(target, selector));
            _revokeRole(roleId, subject);
            _clearPendingContext();
        }
    }

    /**
     * @notice Records a completed treasury disbursement as a structured `TreasuryDisbursed` event.
     */
    function recordTreasuryDisbursement(
        address token,
        address recipient,
        address spender,
        uint256 amount,
        uint64 roleId,
        bytes32 reasonHash
    ) external override {
        address module = _msgSender();
        if (!authorizedTreasuryModules[module]) {
            revert UnauthorizedTreasuryRecorder(module);
        }

        emit TreasuryDisbursed(token, recipient, spender, amount, roleId, reasonHash);
    }

    // =========================================================================
    //                              VIEW HELPERS
    // =========================================================================

    function currentExecutor() external view override returns (address) {
        return _currentExecutor;
    }

    function getRoleGrantExt(uint64 roleId, address account) external view override returns (RoleGrantExt memory) {
        return _roleGrantExt[roleId][account];
    }

    function getRolePolicyExt(uint64 roleId) external view override returns (RolePolicyExt memory) {
        return _rolePolicyExt[roleId];
    }

    function isSoDConflict(uint64 roleA, uint64 roleB) external view override returns (bool) {
        return _sodConflicts[roleA][roleB];
    }

    function getSoDConflicts(uint64 roleId) external view override returns (uint64[] memory) {
        return _sodConflictList[roleId];
    }

    function adminCount() external view override returns (uint256) {
        return _admins.length();
    }

    function isTrackedAdmin(address account) external view override returns (bool) {
        return _admins.contains(account);
    }

    function getAdmins() external view returns (address[] memory) {
        return _admins.values();
    }

    // =========================================================================
    //                            INTERNAL HELPERS
    // =========================================================================

    function _effectiveActor() internal view returns (address) {
        address sender = _msgSender();
        if (sender == address(this) && _currentExecutor != address(0)) {
            return _currentExecutor;
        }
        return sender;
    }

    function _clearPendingContext() internal {
        _hasPendingGrantPolicy = false;
        _pendingValidUntil = 0;
        _pendingUsesRemaining = 0;
        _pendingFlags = 0;
        _pendingReasonHash = bytes32(0);
        _pendingRevokeType = 0;
    }

    function _isBaseRoleActive(uint64 roleId, address account) internal view returns (bool active, uint32 delay) {
        (uint48 since, uint32 currentDelay, , ) = getAccess(roleId, account);
        if (since == 0 || since > uint48(block.timestamp)) {
            return (false, 0);
        }

        RolePolicyExt memory pol = _rolePolicyExt[roleId];
        if (pol.frozen) {
            return (false, 0);
        }

        RoleGrantExt memory ext = _roleGrantExt[roleId][account];
        if (ext.status != STATUS_ACTIVE) {
            return (false, 0);
        }
        if (pol.currentEpoch == 0 || ext.grantEpoch != pol.currentEpoch) {
            return (false, 0);
        }
        if (ext.validUntil != 0 && block.timestamp >= ext.validUntil) {
            return (false, 0);
        }
        if (ext.usesRemaining == 0) {
            return (false, 0);
        }
        if (pol.eligibilityHook != address(0) && !_checkEligibility(pol.eligibilityHook, account, roleId)) {
            return (false, 0);
        }

        return (true, currentDelay);
    }

    /**
     * @dev Returns true if `account` holds `roleId` in either ACTIVE or PENDING_ACTIVE state.
     *      Used for Static SoD checks to prevent parallel grants inside a grantDelay window.
     */
    function _isActiveOrPending(uint64 roleId, address account) internal view returns (bool) {
        (uint48 since, , , ) = getAccess(roleId, account);
        if (since == 0) {
            return false;
        }

        RoleGrantExt memory ext = _roleGrantExt[roleId][account];
        if (ext.status != STATUS_ACTIVE) {
            return false;
        }

        uint32 curEpoch = _rolePolicyExt[roleId].currentEpoch;
        if (curEpoch == 0 || ext.grantEpoch != curEpoch) {
            return false;
        }
        if (ext.validUntil != 0 && block.timestamp >= ext.validUntil) {
            return false;
        }
        if (ext.usesRemaining == 0) {
            return false;
        }
        return true;
    }

    function _checkStaticSoD(uint64 roleId, address account) internal view {
        uint64[] storage conflicts = _sodConflictList[roleId];
        uint256 len = conflicts.length;
        for (uint256 i = 0; i < len; ++i) {
            uint64 conflictingRole = conflicts[i];
            if (_isActiveOrPending(conflictingRole, account)) {
                revert SoDConflictDetected(roleId, conflictingRole, account);
            }
        }
    }

    function _hasActiveSoDConflict(uint64 roleId, address account) internal view returns (bool) {
        uint64[] storage conflicts = _sodConflictList[roleId];
        uint256 len = conflicts.length;
        for (uint256 i = 0; i < len; ++i) {
            (bool conflictActive, ) = _isBaseRoleActive(conflicts[i], account);
            if (conflictActive) {
                return true;
            }
        }
        return false;
    }

    function _checkEligibility(address hook, address account, uint64 roleId) internal view returns (bool) {
        (bool ok, bytes memory ret) = hook.staticcall{gas: ELIGIBILITY_HOOK_GAS}(
            abi.encodeCall(IEligibilityHook.isEligible, (account, roleId))
        );
        if (!ok || ret.length < 32) {
            return false;
        }
        return abi.decode(ret, (bool));
    }

    function _hasAnotherActiveAdmin(address excluded) internal view returns (bool) {
        uint256 len = _admins.length();
        for (uint256 i = 0; i < len; ++i) {
            address candidate = _admins.at(i);
            if (candidate == excluded) continue;
            (bool active, ) = _isBaseRoleActive(ADMIN_ROLE, candidate);
            if (active && !_hasActiveSoDConflict(ADMIN_ROLE, candidate)) {
                return true;
            }
        }
        return false;
    }

    function _authorizeStrictAdmin() internal {
        address caller = _msgSender();
        if (caller == address(this)) {
            (bool executing, ) = super.canCall(caller, address(this), msg.sig);
            if (!executing) revert UnauthorizedAction(caller, ADMIN_ROLE);
            (bool execIsAdmin, ) = hasRole(ADMIN_ROLE, _currentExecutor);
            if (!execIsAdmin) revert UnauthorizedAction(_currentExecutor, ADMIN_ROLE);
            return;
        }

        (bool isAdmin, uint32 delay) = hasRole(ADMIN_ROLE, caller);
        if (!isAdmin) {
            revert UnauthorizedAction(caller, ADMIN_ROLE);
        }
        if (delay > 0) {
            _consumeScheduledOp(hashOperation(caller, address(this), _msgData()));
        }
    }

    function _authorizeRoleAdminOrManager(uint64 roleId) internal {
        uint64 roleAdmin = getRoleAdmin(roleId);
        address caller = _msgSender();

        if (caller == address(this)) {
            // Executed through AccessManager.execute() (already passed Timelock & _canCallSelf)
            (bool executing, ) = super.canCall(caller, address(this), msg.sig);
            if (!executing) revert UnauthorizedAction(caller, roleAdmin);
            address execActor = _currentExecutor;
            (bool execIsAdmin, ) = hasRole(ADMIN_ROLE, execActor);
            (bool execIsRoleAdmin, ) = hasRole(roleAdmin, execActor);
            if (!execIsAdmin && !execIsRoleAdmin) {
                revert UnauthorizedAction(execActor, roleAdmin);
            }
            return;
        }

        (bool isAdmin, uint32 adminDelay) = hasRole(ADMIN_ROLE, caller);
        if (isAdmin) {
            if (adminDelay > 0) {
                _consumeScheduledOp(hashOperation(caller, address(this), _msgData()));
            }
            return;
        }

        (bool isRoleAdmin, uint32 roleAdminDelay) = hasRole(roleAdmin, caller);
        if (!isRoleAdmin) {
            revert UnauthorizedAction(caller, roleAdmin);
        }
        if (roleAdminDelay > 0) {
            _consumeScheduledOp(hashOperation(caller, address(this), _msgData()));
        }
    }

    function _authorizeRevoker(uint64 roleId) internal view {
        uint64 roleAdmin = getRoleAdmin(roleId);
        uint64 roleGuardian = getRoleGuardian(roleId);
        address caller = _msgSender();

        if (caller == address(this)) {
            (bool executing, ) = super.canCall(caller, address(this), msg.sig);
            if (!executing) revert UnauthorizedAction(caller, roleAdmin);
            address execActor = _currentExecutor;
            (bool execIsAdmin, ) = hasRole(ADMIN_ROLE, execActor);
            (bool execIsRoleAdmin, ) = hasRole(roleAdmin, execActor);
            if (!execIsAdmin && !execIsRoleAdmin) {
                revert UnauthorizedAction(execActor, roleAdmin);
            }
            return;
        }

        // Immediate revocation asymmetry: ADMIN_ROLE, roleAdmin, or roleGuardian (except ADMIN_ROLE)
        // can revoke immediately without execution delay.
        (bool isAdmin, ) = hasRole(ADMIN_ROLE, caller);
        if (isAdmin) return;

        (bool isRoleAdmin, ) = hasRole(roleAdmin, caller);
        if (isRoleAdmin) return;

        if (roleId != ADMIN_ROLE && roleGuardian != ADMIN_ROLE) {
            (bool isGuardian, ) = hasRole(roleGuardian, caller);
            if (isGuardian) return;
        }

        revert UnauthorizedAction(caller, roleAdmin);
    }

    function _removeFromArray(uint64[] storage arr, uint64 value) internal {
        uint256 len = arr.length;
        for (uint256 i = 0; i < len; ++i) {
            if (arr[i] == value) {
                arr[i] = arr[len - 1];
                arr.pop();
                return;
            }
        }
    }
}
