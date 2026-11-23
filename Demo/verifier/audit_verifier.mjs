/**
 * Off-chain Event-Based Audit Verifier Demo (Stage 5)
 *
 * Connects to a local Anvil node where DeployDAOTreasuryIAM has been deployed,
 * executes realistic multi-block IAM & treasury lifecycle actions, then proves:
 *   1. Complete structured event indexing (OpenZeppelin + Safe v1.5 + AuditTrailBase)
 *   2. Indexed subject history query for `spenderAlice`
 *   3. Salted `reasonHash` commitment verification (Zero Plaintext PII On-Chain)
 *   4. Point-in-Time permission reconstruction at historical timestamp T
 *   5. Emergency Alert Feed (BreakGlassActivated, RoleEpochBumped, TargetClosed, OperationCanceled)
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { ethers } from "ethers";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..");

const RPC_URL = process.env.RPC_URL || "http://127.0.0.1:8545";

const ROLE_NAMES = {
  0n: "ADMIN_ROLE",
  1n: "DAO_EXECUTOR_ROLE",
  2n: "TREASURY_MANAGER_ROLE",
  3n: "SPENDER_ROLE",
  4n: "GUARDIAN_ROLE",
};

const REVOKE_TYPES = {
  1: "EXPLICIT",
  2: "RENOUNCED",
  3: "SUSPENDED",
  4: "CONSUMED",
};

function loadAbi(artifactRelPath) {
  const fullPath = path.join(ROOT, "out", artifactRelPath);
  return JSON.parse(fs.readFileSync(fullPath, "utf8")).abi;
}

function saltedCommitment(salt, plaintextJson) {
  return ethers.keccak256(ethers.solidityPacked(["string", "string"], [salt, plaintextJson]));
}

function sortByChainOrder(a, b) {
  if (a.blockNumber !== b.blockNumber) return a.blockNumber - b.blockNumber;
  return a.index - b.index;
}

async function main() {
  const deploymentsPath = path.join(ROOT, "deployments.json");
  if (!fs.existsSync(deploymentsPath)) {
    throw new Error("deployments.json not found. Run forge script DeployDAOTreasuryIAM first.");
  }
  const deployed = JSON.parse(fs.readFileSync(deploymentsPath, "utf8"));

  const provider = new ethers.JsonRpcProvider(RPC_URL, undefined, { cacheTimeout: -1 });
  const amAbi = loadAbi("DAOAccessManager.sol/DAOAccessManager.json");
  const modAbi = loadAbi("TreasuryPolicyModule.sol/TreasuryPolicyModule.json");
  const safeAbi = loadAbi("SafeL2.sol/SafeL2.json");

  const am = new ethers.Contract(deployed.accessManager, amAbi, provider);
  const mod = new ethers.Contract(deployed.treasuryModule, modAbi, provider);
  const safe = new ethers.Contract(deployed.safe, safeAbi, provider);

  // Anvil deterministic keys
  const guardianWallet = new ethers.Wallet(
    "0x8b3a350cf5c34c9194ca85829a2df0ec3153be0318b5e2d3348e872092edffba",
    provider
  );
  const spenderWallet = new ethers.Wallet(
    "0x4bbbf85ce3377467afe5d46f804f221813b2bb87f24d81f60f1fcdbf7cbf4356",
    provider
  );

  // Off-chain private reason store (Zero Plaintext PII On-Chain)
  const offchainReasons = {};
  const registerReason = (salt, payloadObj) => {
    const json = JSON.stringify(payloadObj);
    const hash = saltedCommitment(salt, json);
    offchainReasons[hash] = { salt, json, payloadObj };
    return hash;
  };

  console.log("=== [STEP 1] EXECUTING LIVE MULTI-BLOCK TREASURY & REVOCATION SCENARIO ===");
  await provider.send("evm_increaseTime", [3600]);
  await provider.send("anvil_mine", ["0x5"]);

  const reasonDisburse1 = registerReason("salt-inv-2026-01", {
    invoiceId: "INV-2026-001",
    contractor: "Acme Security Audit LLC",
    purpose: "Q4 Smart Contract Security Retainer",
  });
  let tx = await mod.connect(spenderWallet).disburseETH(deployed.vendor, ethers.parseEther("2.0"), reasonDisburse1);
  let receipt = await tx.wait();
  const blockAfterDisburse1 = receipt.blockNumber;
  const tsAfterDisburse1 = (await provider.getBlock(blockAfterDisburse1)).timestamp;
  console.log(`  Disbursement #1 (2 ETH) mined at block ${blockAfterDisburse1} (ts=${tsAfterDisburse1})`);

  await provider.send("evm_increaseTime", [3600]);
  await provider.send("anvil_mine", ["0xa"]);

  const reasonSuspend = registerReason("salt-soc-2026-09", {
    ticket: "SOC-991",
    summary: "Temporary suspension for anomaly review on spenderAlice",
  });
  tx = await am.connect(guardianWallet).suspendRole(3n, deployed.spenderAlice, reasonSuspend);
  receipt = await tx.wait();
  console.log(`  Guardian suspended spenderAlice at block ${receipt.blockNumber}`);

  await provider.send("evm_increaseTime", [3600]);
  await provider.send("anvil_mine", ["0x8"]);

  const reasonEpoch = registerReason("salt-ir-2026-11", {
    incident: "IR-2026-CRITICAL",
    summary: "O(1) mass revocation via bumpRoleEpoch on SPENDER_ROLE",
  });
  tx = await am.connect(guardianWallet).bumpRoleEpoch(3n, reasonEpoch);
  receipt = await tx.wait();
  console.log(`  Guardian bumped SPENDER_ROLE epoch at block ${receipt.blockNumber}`);

  const latestBlock = await provider.getBlockNumber();
  console.log(`  Current chain head block: ${latestBlock}\n`);

  // =========================================================================
  // [STEP 2] QUERY STRUCTURED INDEXED EVENTS FOR spenderAlice
  // =========================================================================
  console.log(`=== [STEP 2] INDEXED EVENT HISTORY FOR spenderAlice (${deployed.spenderAlice}) ===`);
  const [aliceGrants, aliceRevokes, aliceUnsusps, aliceDisburses] = await Promise.all([
    am.queryFilter(am.filters.RolePolicyGranted(null, deployed.spenderAlice), 0, latestBlock),
    am.queryFilter(am.filters.RolePolicyRevoked(null, deployed.spenderAlice), 0, latestBlock),
    am.queryFilter(am.filters.RolePolicyUnsuspended(null, deployed.spenderAlice), 0, latestBlock),
    am.queryFilter(am.filters.TreasuryDisbursed(null, null, deployed.spenderAlice), 0, latestBlock),
  ]);

  const subjectHistory = [
    ...aliceGrants.map((ev) => ({
      blockNumber: ev.blockNumber,
      index: ev.index,
      type: "RolePolicyGranted",
      role: ROLE_NAMES[ev.args.roleId] || ev.args.roleId.toString(),
      actor: ev.args.actor,
      reasonHash: ev.args.reasonHash,
    })),
    ...aliceRevokes.map((ev) => ({
      blockNumber: ev.blockNumber,
      index: ev.index,
      type: `RolePolicyRevoked(${REVOKE_TYPES[Number(ev.args.revokeType)] || ev.args.revokeType})`,
      role: ROLE_NAMES[ev.args.roleId] || ev.args.roleId.toString(),
      actor: ev.args.actor,
      reasonHash: ev.args.reasonHash,
    })),
    ...aliceUnsusps.map((ev) => ({
      blockNumber: ev.blockNumber,
      index: ev.index,
      type: "RolePolicyUnsuspended",
      role: ROLE_NAMES[ev.args.roleId] || ev.args.roleId.toString(),
      actor: ev.args.actor,
      reasonHash: ev.args.reasonHash,
    })),
    ...aliceDisburses.map((ev) => ({
      blockNumber: ev.blockNumber,
      index: ev.index,
      type: `TreasuryDisbursed(${ethers.formatEther(ev.args.amount)} ETH)`,
      role: ROLE_NAMES[ev.args.roleId] || ev.args.roleId.toString(),
      actor: ev.args.spender,
      reasonHash: ev.args.reasonHash,
    })),
  ].sort(sortByChainOrder);

  for (const h of subjectHistory) {
    const offchain = offchainReasons[h.reasonHash];
    const reasonStatus = offchain ? `VERIFIED OFF-CHAIN (${offchain.json})` : `hash=${h.reasonHash.slice(0, 14)}...`;
    console.log(`    [Block ${h.blockNumber}] ${h.type} | role=${h.role} | actor=${h.actor} | ${reasonStatus}`);
  }
  console.log();

  // =========================================================================
  // [STEP 3] POINT-IN-TIME RECONSTRUCTION AT HISTORICAL TIMESTAMP T
  // =========================================================================
  console.log(`=== [STEP 3] POINT-IN-TIME PERMISSION RECONSTRUCTION AT T = ${tsAfterDisburse1} ===`);
  const [allGrants, allRevokes, allUnsusps, allEpochs] = await Promise.all([
    am.queryFilter(am.filters.RolePolicyGranted(), 0, latestBlock),
    am.queryFilter(am.filters.RolePolicyRevoked(), 0, latestBlock),
    am.queryFilter(am.filters.RolePolicyUnsuspended(), 0, latestBlock),
    am.queryFilter(am.filters.RoleEpochBumped(), 0, latestBlock),
  ]);

  const lifecycleEvents = [
    ...allGrants.map((e) => ({ kind: "GRANT", e })),
    ...allRevokes.map((e) => ({ kind: "REVOKE", e })),
    ...allUnsusps.map((e) => ({ kind: "UNSUSPEND", e })),
    ...allEpochs.map((e) => ({ kind: "EPOCH", e })),
  ].sort((a, b) => sortByChainOrder(a.e, b.e));

  const blockTsCache = new Map();
  const getBlockTs = async (bn) => {
    if (!blockTsCache.has(bn)) {
      blockTsCache.set(bn, (await provider.getBlock(bn)).timestamp);
    }
    return blockTsCache.get(bn);
  };

  const rolesAtT = new Map(); // key: `${roleId}:${account}` -> status

  for (const item of lifecycleEvents) {
    const ts = await getBlockTs(item.e.blockNumber);
    if (ts > tsAfterDisburse1) break;

    const rId = item.e.args.roleId.toString();
    if (item.kind === "GRANT") {
      const key = `${rId}:${item.e.args.account.toLowerCase()}`;
      rolesAtT.set(key, {
        role: ROLE_NAMES[item.e.args.roleId] || rId,
        subject: item.e.args.account,
        status: "ACTIVE",
      });
    } else if (item.kind === "REVOKE") {
      const key = `${rId}:${item.e.args.account.toLowerCase()}`;
      if (Number(item.e.args.revokeType) === 3) {
        if (rolesAtT.has(key)) rolesAtT.get(key).status = "SUSPENDED";
      } else {
        rolesAtT.delete(key);
      }
    } else if (item.kind === "UNSUSPEND") {
      const key = `${rId}:${item.e.args.account.toLowerCase()}`;
      if (rolesAtT.has(key)) rolesAtT.get(key).status = "ACTIVE";
    } else if (item.kind === "EPOCH") {
      for (const [k] of rolesAtT) {
        if (k.startsWith(`${rId}:`)) rolesAtT.delete(k);
      }
    }
  }

  for (const entry of rolesAtT.values()) {
    console.log(`    ${entry.role.padEnd(22)} -> ${entry.subject} [${entry.status}]`);
  }
  const aliceActiveAtT = rolesAtT.get(`3:${deployed.spenderAlice.toLowerCase()}`)?.status === "ACTIVE";
  const [aliceActiveNow] = await am.hasRole(3n, deployed.spenderAlice);
  console.log(`  spenderAlice active at T=${tsAfterDisburse1}: ${aliceActiveAtT} | active NOW: ${aliceActiveNow}\n`);
  if (!aliceActiveAtT || aliceActiveNow) {
    throw new Error(`Point-in-time reconstruction mismatch: atT=${aliceActiveAtT}, now=${aliceActiveNow}`);
  }

  // =========================================================================
  // [STEP 4] EMERGENCY ALERT FEED + SAFE AUDIT EVENTS
  // =========================================================================
  console.log("=== [STEP 4] EMERGENCY ALERTS & SAFE v1.5 AUDIT SUMMARY ===");
  const [breakGlassEvents, targetClosedEvents, canceledEvents] = await Promise.all([
    am.queryFilter(am.filters.BreakGlassActivated(), 0, latestBlock),
    am.queryFilter(am.filters.TargetClosed(), 0, latestBlock),
    am.queryFilter(am.filters.OperationCanceled(), 0, latestBlock),
  ]);

  for (const ev of allEpochs) {
    console.log(
      `    [ALERT block=${ev.blockNumber}] RoleEpochBumped role=${ROLE_NAMES[ev.args.roleId] || ev.args.roleId} newEpoch=${ev.args.newEpoch} actor=${ev.args.actor}`
    );
  }
  for (const ev of breakGlassEvents) {
    console.log(
      `    [ALERT block=${ev.blockNumber}] BreakGlassActivated role=${ROLE_NAMES[ev.args.roleId] || ev.args.roleId} account=${ev.args.account} actor=${ev.args.actor}`
    );
  }
  for (const ev of targetClosedEvents) {
    console.log(`    [ALERT block=${ev.blockNumber}] TargetClosed target=${ev.args.target} closed=${ev.args.closed}`);
  }
  for (const ev of canceledEvents) {
    console.log(`    [ALERT block=${ev.blockNumber}] OperationCanceled opId=${ev.args.operationId}`);
  }

  const safeExecLogs = await safe.queryFilter(safe.filters.ExecutionFromModuleSuccess(), 0, latestBlock);
  console.log(`  Safe ExecutionFromModuleSuccess count: ${safeExecLogs.length}`);
  console.log("\n=== OFF-CHAIN EVENT AUDIT VERIFICATION COMPLETE ===");
}

main().catch((err) => {
  console.error("VERIFIER FAILED:", err);
  process.exit(1);
});
