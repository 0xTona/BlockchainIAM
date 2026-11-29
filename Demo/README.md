# DAO Treasury IAM — On-Chain Implementation (Foundry + OpenZeppelin v5 + Safe v1.5)

Implementation of [Plan_ThietKe_MoHinh_CapQuyen_ThuHoiQuyen_LichSuTruyCap.md](./Plan_ThietKe_MoHinh_CapQuyen_ThuHoiQuyen_LichSuTruyCap.md).

## Architecture (4-Layer Defense-in-Depth)

1. **Layer 1 — Governance (`src/governance/`):**
   - `GovernanceToken.sol`: OpenZeppelin `ERC20Votes` + `ERC20Permit` historical snapshot voting (`1 token = 1 vote`, Sybil-invariant, flash-loan resistant).
   - `LinearVotingDAO.sol`: Proposal lifecycle (`propose -> castVote -> queueProposal -> executeProposal`) routed strictly through `DAOAccessManager` Timelock (`DAO_EXECUTOR_ROLE`).
2. **Layer 2 — IAM Policy Administration & Decision (`src/iam/`, `src/audit/`):**
   - `DAOAccessManager.sol`: Extends OpenZeppelin `AccessManager` v5 with 1-slot packed `RoleGrantExt` (`validUntil` TTL, `usesRemaining` quota, `grantEpoch`, `status`, `flags`), $O(1)$ mass revocation (`bumpRoleEpoch`), `suspendRole`/`unsuspendRole`, Static + Dynamic Separation of Duties (SoD), optional fail-closed `IEligibilityHook`, Break-Glass Access Control (`grantBreakGlassRole`), `LastAdminLockout` protection, and `AuditTrailBase`.
   - `AuditTrailBase.sol`: Event-based immutable audit trail (structured indexed events `<= 3 indexed params / LOG4`, zero on-chain audit storage overhead, salted `reasonHash` for zero plaintext PII).
3. **Layer 3 — Policy Enforcement Point (`src/treasury/TreasuryPolicyModule.sol`):**
   - Inherits OpenZeppelin `AccessManaged` (`restricted` on `external` functions only, no `Multicall`), `ReentrancyGuard`, CEI `PeriodicAllowance`, recipient whitelist, atomic `consumeRoleUse`, and `Safe.execTransactionFromModule(..., CALL)`.
4. **Layer 4 — Vault & Independent Dual Guard (`Safe v1.5` + `src/treasury/TreasurySafetyGuard.sol`):**
   - Real `@safe-global/safe-smart-account` v1.5 (`SafeL2` 3-of-5 Multi-sig + `SafeProxyFactory`).
   - `TreasurySafetyGuard.sol`: Implements both `ITransactionGuard` (`0xe6d7a83a`) and `IModuleGuard` (`0x58401ed8`), enforcing: no module `DELEGATECALL`, no module self-mutation (`to == safeVault`), emergency freeze & hard tx cap, and atomic post-execution ETH + ERC-20 reserve floors.
5. **Institutional Web UI (`frontend/`):**
   - React + Vite + Ethers v6 interface connected to local Anvil (`http://127.0.0.1:8545`), reading `deployments.json` and compiled Foundry ABIs from `out/`.
   - Modules: Vault Overview (Reserve Floors & Guard Invariants), IAM & Revocation (`RoleGrantExt`, Safe 3-of-5 signing, Break-Glass, $O(1)$ Epoch Bump), Treasury Disbursements (Periodic Allowances, Whitelist, Emergency Freeze), and Audit & Time-Travel (Point-in-Time permission reconstruction + salted `reasonHash` verifier).

## Commands

```bash
# Build & verify EIP-170 contract bytecode sizes
forge build --sizes

# Verify RoleGrantExt 1-slot storage packing
forge inspect DAOAccessManager storageLayout

# Run all 32 tests (6 Functional + 20 Revocation/Attack + 6 Stateful Invariants INV-1..INV-6) + Gas Benchmark
forge test -vv --gas-report

# Live Anvil deployment + Off-chain Event Audit Verifier (Indexed History, Point-in-Time Reconstruction, Salted reasonHash)
anvil --silent &
forge script script/DeployDAOTreasuryIAM.s.sol:DeployDAOTreasuryIAM --rpc-url http://127.0.0.1:8545 --broadcast --slow
node verifier/audit_verifier.mjs
```

## Web UI (`frontend/`)

1. Start a local Anvil node in Terminal 1:

```powershell
anvil --silent
```

2. Deploy contracts (writes `deployments.json` and builds `out/` ABIs) and start the Vite dev server in Terminal 2:

```powershell
forge script script/DeployDAOTreasuryIAM.s.sol:DeployDAOTreasuryIAM --rpc-url http://127.0.0.1:8545 --broadcast --slow
cd frontend
npm install
npm run dev
```

3. Open `http://localhost:5173` in your browser (production bundle: `npm run build` / `npm run preview`).
