import React, { useState, useEffect, useCallback } from "react";
import { ethers } from "ethers";
import {
  Landmark,
  ShieldCheck,
  KeyRound,
  ArrowUpRight,
  FileSearch,
  RefreshCw,
  FastForward,
  CheckCircle2,
  AlertCircle,
  Copy,
  Check,
} from "lucide-react";
import {
  DEFAULT_RPC_URL,
  PERSONAS,
  ROLES,
  fetchDeployments,
  createContracts,
  execSafeTransaction,
  formatError,
  shortAddr,
} from "./lib/contracts.js";
import { indexAuditEvents } from "./lib/auditIndexer.js";
import OverviewTab from "./components/OverviewTab.jsx";
import IamConsoleTab from "./components/IamConsoleTab.jsx";
import TreasuryTab from "./components/TreasuryTab.jsx";
import AuditTrailTab from "./components/AuditTrailTab.jsx";

export default function App() {
  const [activeTab, setActiveTab] = useState("overview");
  const [rpcUrl] = useState(DEFAULT_RPC_URL);
  const [personaId, setPersonaId] = useState("safe_admin");
  const [connected, setConnected] = useState(false);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [toast, setToast] = useState(null);
  const [copied, setCopied] = useState(false);

  const [deployed, setDeployed] = useState({});
  const [chainState, setChainState] = useState({
    blockNumber: 0,
    safeEthBalance: "0",
    safeUsdcBalance: "0",
    emergencyFrozen: false,
    hardSingleTxCap: "0",
    minEthReserve: "0",
    minUsdcReserve: "0",
    adminCount: 0,
    roleEpochs: {},
    roleMatrix: [],
    ethAllowance: { maxPerPeriod: 0, spentInPeriod: 0, maxSingleTx: 0 },
    usdcAllowance: { maxPerPeriod: 0, spentInPeriod: 0, maxSingleTx: 0 },
    vendorWhitelisted: false,
  });
  const [audit, setAudit] = useState({
    latestBlock: 0,
    events: [],
    safeExecCount: 0,
    alerts: [],
  });

  const persona = PERSONAS.find((p) => p.id === personaId) || PERSONAS[0];

  const showToast = (type, message) => {
    setToast({ type, message });
    setTimeout(() => setToast(null), 5000);
  };

  const copySafeAddress = () => {
    if (!deployed.safe) return;
    navigator.clipboard?.writeText(deployed.safe);
    setCopied(true);
    setTimeout(() => setCopied(false), 1500);
  };

  const refreshAll = useCallback(async () => {
    try {
      const dep = await fetchDeployments();
      setDeployed(dep);

      const provider = new ethers.JsonRpcProvider(rpcUrl, undefined, { cacheTimeout: -1 });
      const blockNumber = await provider.getBlockNumber();
      const contracts = createContracts(dep, provider);

      const [
        ethBalWei,
        usdcBalRaw,
        frozen,
        hardCapWei,
        minEthWei,
        minUsdcRaw,
        adminCount,
        ethAllowRaw,
        usdcAllowRaw,
        vendorWl,
        auditData,
      ] = await Promise.all([
        provider.getBalance(dep.safe),
        contracts.usdc.balanceOf(dep.safe),
        contracts.guard.emergencyFrozen(),
        contracts.guard.hardSingleTxCap(),
        contracts.guard.minEthReserve(),
        contracts.guard.minTokenReserve(dep.usdc),
        contracts.am.adminCount(),
        contracts.mod.allowances(ethers.ZeroAddress),
        contracts.mod.allowances(dep.usdc),
        contracts.mod.whitelistedRecipients(dep.vendor),
        indexAuditEvents(contracts, provider),
      ]);

      const roleEpochs = {};
      const epochById = {};
      for (const r of ROLES) {
        const pol = await contracts.am.getRolePolicyExt(r.id);
        roleEpochs[r.name] = Number(pol.currentEpoch);
        epochById[r.id.toString()] = Number(pol.currentEpoch);
      }

      const trackedPairs = [
        { roleId: 0n, roleName: "ADMIN_ROLE", account: dep.safe, label: "Safe 3-of-5 Multi-sig" },
        { roleId: 1n, roleName: "DAO_EXECUTOR_ROLE", account: dep.dao, label: "LinearVotingDAO" },
        {
          roleId: 2n,
          roleName: "TREASURY_MANAGER_ROLE",
          account: dep.treasuryManager,
          label: "Treasury Manager",
        },
        { roleId: 3n, roleName: "SPENDER_ROLE", account: dep.spenderAlice, label: "Spender Alice" },
        {
          roleId: 4n,
          roleName: "GUARDIAN_ROLE",
          account: dep.guardianCouncil,
          label: "Guardian Council",
        },
      ];

      const roleMatrix = await Promise.all(
        trackedPairs.map(async (item) => {
          const [hasRoleRes, ext] = await Promise.all([
            contracts.am.hasRole(item.roleId, item.account),
            contracts.am.getRoleGrantExt(item.roleId, item.account),
          ]);
          return {
            ...item,
            hasRole: Boolean(hasRoleRes[0]),
            validUntil: Number(ext.validUntil),
            usesRemaining: Number(ext.usesRemaining),
            grantEpoch: Number(ext.grantEpoch),
            currentEpoch: epochById[item.roleId.toString()] || 0,
            status: Number(ext.status),
          };
        })
      );

      setChainState({
        blockNumber,
        safeEthBalance: ethers.formatEther(ethBalWei),
        safeUsdcBalance: ethers.formatUnits(usdcBalRaw, 6),
        emergencyFrozen: Boolean(frozen),
        hardSingleTxCap: ethers.formatEther(hardCapWei),
        minEthReserve: ethers.formatEther(minEthWei),
        minUsdcReserve: ethers.formatUnits(minUsdcRaw, 6),
        adminCount: Number(adminCount),
        roleEpochs,
        roleMatrix,
        ethAllowance: {
          maxPerPeriod: Number(ethers.formatEther(ethAllowRaw.maxPerPeriod)),
          spentInPeriod: Number(ethers.formatEther(ethAllowRaw.spentInPeriod)),
          maxSingleTx: Number(ethers.formatEther(ethAllowRaw.maxSingleTx)),
        },
        usdcAllowance: {
          maxPerPeriod: Number(ethers.formatUnits(usdcAllowRaw.maxPerPeriod, 6)),
          spentInPeriod: Number(ethers.formatUnits(usdcAllowRaw.spentInPeriod, 6)),
          maxSingleTx: Number(ethers.formatUnits(usdcAllowRaw.maxSingleTx, 6)),
        },
        vendorWhitelisted: Boolean(vendorWl),
      });
      setAudit(auditData);
      setConnected(true);
    } catch {
      setConnected(false);
    } finally {
      setLoading(false);
    }
  }, [rpcUrl]);

  useEffect(() => {
    refreshAll();
  }, [refreshAll]);

  const runAction = async (label, fn) => {
    setBusy(true);
    try {
      const provider = new ethers.JsonRpcProvider(rpcUrl, undefined, { cacheTimeout: -1 });
      const contracts = createContracts(deployed, provider);
      await fn(contracts, provider);
      showToast("success", `${label} confirmed on-chain.`);
      await refreshAll();
    } catch (err) {
      showToast("error", `${label} reverted: ${formatError(err)}`);
    } finally {
      setBusy(false);
    }
  };

  // IAM Actions
  const handleGrantRole = (roleId, account, delay, validUntil, quota, reasonHash) =>
    runAction("Grant Role", async (c, provider) => {
      const data = c.am.interface.encodeFunctionData("grantRoleWithPolicy", [
        roleId,
        account,
        delay,
        validUntil,
        quota,
        reasonHash,
      ]);
      await execSafeTransaction(c.safe, deployed.accessManager, data, provider);
    });

  const handleBreakGlass = (roleId, account, durationSec, quota, reasonHash) =>
    runAction("Break-Glass Grant", async (c, provider) => {
      const data = c.am.interface.encodeFunctionData("grantBreakGlassRole", [
        roleId,
        account,
        durationSec,
        quota,
        reasonHash,
      ]);
      await execSafeTransaction(c.safe, deployed.accessManager, data, provider);
    });

  const handleRevokeRole = (roleId, account, reasonHash) =>
    runAction("Explicit Revoke", async (c, provider) => {
      const data = c.am.interface.encodeFunctionData("revokeRoleWithReason", [
        roleId,
        account,
        reasonHash,
      ]);
      await execSafeTransaction(c.safe, deployed.accessManager, data, provider);
    });

  const handleSuspendRole = (roleId, account, reasonHash) =>
    runAction("Suspend Role", async (c, provider) => {
      const guardian = new ethers.Wallet(
        PERSONAS.find((p) => p.id === "guardian").pk,
        provider
      );
      const tx = await c.am.connect(guardian).suspendRole(roleId, account, reasonHash);
      await tx.wait();
    });

  const handleUnsuspendRole = (roleId, account, reasonHash) =>
    runAction("Unsuspend Role", async (c, provider) => {
      const data = c.am.interface.encodeFunctionData("unsuspendRole", [
        roleId,
        account,
        reasonHash,
      ]);
      await execSafeTransaction(c.safe, deployed.accessManager, data, provider);
    });

  const handleBumpEpoch = (roleId, reasonHash) =>
    runAction("O(1) Mass Epoch Bump", async (c, provider) => {
      const guardian = new ethers.Wallet(
        PERSONAS.find((p) => p.id === "guardian").pk,
        provider
      );
      const tx = await c.am.connect(guardian).bumpRoleEpoch(roleId, reasonHash);
      await tx.wait();
    });

  // Treasury Actions
  const handleDisburseEth = (recipient, amountEth, reasonHash) =>
    runAction(`Disburse ${amountEth} ETH`, async (c, provider) => {
      const spender = new ethers.Wallet(
        PERSONAS.find((p) => p.id === "spender").pk,
        provider
      );
      const tx = await c.mod
        .connect(spender)
        .disburseETH(recipient, ethers.parseEther(amountEth), reasonHash);
      await tx.wait();
    });

  const handleDisburseUsdc = (recipient, amountUsdc, reasonHash) =>
    runAction(`Disburse ${amountUsdc} USDC`, async (c, provider) => {
      const spender = new ethers.Wallet(
        PERSONAS.find((p) => p.id === "spender").pk,
        provider
      );
      const tx = await c.mod
        .connect(spender)
        .disburseERC20(deployed.usdc, recipient, ethers.parseUnits(amountUsdc, 6), reasonHash);
      await tx.wait();
    });

  const handleToggleWhitelist = (addr, allowed) =>
    runAction(allowed ? "Whitelist Recipient" : "Remove Recipient", async (c, provider) => {
      const mgr = new ethers.Wallet(
        PERSONAS.find((p) => p.id === "manager").pk,
        provider
      );
      const tx = await c.mod.connect(mgr).setWhitelistedRecipient(addr, allowed);
      await tx.wait();
    });

  const handleToggleFreeze = (freeze, reasonHash) =>
    runAction(freeze ? "Emergency Freeze" : "Unfreeze Vault", async (c, provider) => {
      if (freeze) {
        const guardian = new ethers.Wallet(
          PERSONAS.find((p) => p.id === "guardian").pk,
          provider
        );
        const tx = await c.guard.connect(guardian).setEmergencyFreeze(true, reasonHash);
        await tx.wait();
      } else {
        const data = c.guard.interface.encodeFunctionData("setEmergencyFreeze", [
          false,
          reasonHash,
        ]);
        await execSafeTransaction(c.safe, deployed.safetyGuard, data, provider);
      }
    });

  const handleFastForward = () =>
    runAction("Advance Chain +1 Day", async (_c, provider) => {
      await provider.send("evm_increaseTime", [86400]);
      await provider.send("anvil_mine", ["0x1"]);
    });

  const navGroups = [
    {
      section: "Treasury",
      items: [
        { id: "overview", label: "Vault Overview", icon: Landmark },
        { id: "treasury", label: "Disbursements", icon: ArrowUpRight },
      ],
    },
    {
      section: "Access & Compliance",
      items: [
        { id: "iam", label: "IAM & Revocation", icon: KeyRound },
        { id: "audit", label: "Audit & Time-Travel", icon: FileSearch },
      ],
    },
  ];

  return (
    <div className="min-h-screen bg-[#F6F7F5] text-[#111312] flex flex-col lg:flex-row">
      {/* Left Institutional Rail */}
      <aside className="w-full border-b border-[#E4E6E1] bg-white lg:w-60 lg:shrink-0 lg:border-b-0 lg:border-r flex flex-col justify-between">
        <div>
          {/* Brand Mark */}
          <div className="flex items-center gap-3 border-b border-[#E4E6E1] px-5 py-4">
            <div className="flex h-8 w-8 items-center justify-center rounded-md bg-[#111312] text-white">
              <ShieldCheck className="h-4 w-4" />
            </div>
            <div>
              <div className="text-sm font-bold tracking-tight text-[#111312]">
                Aegis Treasury
              </div>
              <div className="font-mono text-[10px] uppercase tracking-wider text-[#6A716C]">
                Safe v1.5 · 3-of-5
              </div>
            </div>
          </div>

          {/* Safe Address Pill */}
          {deployed.safe && (
            <div className="border-b border-[#E4E6E1] px-5 py-3 bg-[#FAFBFA]">
              <div className="text-[10px] font-semibold uppercase tracking-wider text-[#6A716C]">
                Vault Account
              </div>
              <button
                onClick={copySafeAddress}
                className="mt-1 flex w-full items-center justify-between rounded border border-[#E4E6E1] bg-white px-2.5 py-1.5 font-mono text-[11px] text-[#111312] transition hover:border-[#12664F]"
              >
                <span>{shortAddr(deployed.safe)}</span>
                {copied ? (
                  <Check className="h-3 w-3 text-[#12664F]" />
                ) : (
                  <Copy className="h-3 w-3 text-[#6A716C]" />
                )}
              </button>
            </div>
          )}

          {/* Navigation */}
          <nav className="p-3 space-y-5">
            {navGroups.map((group) => (
              <div key={group.section}>
                <div className="px-2.5 pb-1.5 text-[10px] font-semibold uppercase tracking-widest text-[#7E8580]">
                  {group.section}
                </div>
                <div className="space-y-0.5">
                  {group.items.map((item) => {
                    const Icon = item.icon;
                    const active = activeTab === item.id;
                    return (
                      <button
                        key={item.id}
                        onClick={() => setActiveTab(item.id)}
                        className={`flex w-full items-center gap-2.5 rounded-md px-2.5 py-2 text-[13px] font-medium transition ${
                          active
                            ? "bg-[#111312] text-white"
                            : "text-[#4A504C] hover:bg-[#F1F3EF] hover:text-[#111312]"
                        }`}
                      >
                        <Icon className="h-4 w-4 shrink-0" />
                        <span>{item.label}</span>
                      </button>
                    );
                  })}
                </div>
              </div>
            ))}
          </nav>
        </div>

        {/* Signer Persona Footer */}
        <div className="border-t border-[#E4E6E1] p-4 bg-[#FAFBFA]">
          <label className="mb-1.5 block text-[10px] font-semibold uppercase tracking-widest text-[#6A716C]">
            Active Signer
          </label>
          <select
            value={personaId}
            onChange={(e) => setPersonaId(e.target.value)}
            className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 text-xs font-medium text-[#111312] focus:border-[#12664F] focus:outline-none"
          >
            {PERSONAS.map((p) => (
              <option key={p.id} value={p.id}>
                {p.name}
              </option>
            ))}
          </select>
          <div className="mt-1.5 font-mono text-[10px] text-[#12664F] font-medium">
            {persona.roleBadge}
          </div>
        </div>
      </aside>

      {/* Main Workspace */}
      <div className="flex-1 flex flex-col min-w-0">
        {/* Top Utility Bar */}
        <header className="flex flex-wrap items-center justify-between gap-3 border-b border-[#E4E6E1] bg-white px-6 py-3">
          <div className="flex items-center gap-3">
            <div className="flex items-center gap-2 rounded-full border border-[#E4E6E1] bg-[#FAFBFA] px-3 py-1 text-xs font-medium">
              <span
                className={`h-2 w-2 rounded-full ${
                  connected ? "bg-[#12664F]" : "bg-[#B91C1C]"
                }`}
              />
              <span className="font-mono text-[11px] text-[#111312]">
                {connected ? `ANVIL · BLOCK #${chainState.blockNumber}` : "NODE OFFLINE"}
              </span>
            </div>
            {chainState.emergencyFrozen && (
              <span className="rounded-full bg-[#FEF2F2] px-2.5 py-1 font-mono text-[11px] font-semibold text-[#B91C1C] border border-[#FECACA]">
                VAULT FROZEN
              </span>
            )}
          </div>

          <div className="flex items-center gap-2">
            <button
              type="button"
              disabled={!connected || busy}
              onClick={handleFastForward}
              className="inline-flex items-center gap-1.5 rounded-md border border-[#D8DCD6] bg-white px-3 py-1.5 text-xs font-medium text-[#111312] transition hover:bg-[#F6F7F5] disabled:opacity-40"
            >
              <FastForward className="h-3.5 w-3.5 text-[#5A605C]" />
              +1 Day
            </button>
            <button
              type="button"
              onClick={refreshAll}
              disabled={busy}
              className="inline-flex items-center gap-1.5 rounded-md border border-[#D8DCD6] bg-white px-3 py-1.5 text-xs font-medium text-[#111312] transition hover:bg-[#F6F7F5]"
            >
              <RefreshCw className={`h-3.5 w-3.5 text-[#5A605C] ${loading ? "animate-spin" : ""}`} />
              Sync
            </button>
          </div>
        </header>

        {/* Status Toast */}
        {toast && (
          <div className="mx-6 mt-4">
            <div
              className={`flex items-center gap-2 rounded-md border px-4 py-2.5 text-xs font-medium ${
                toast.type === "success"
                  ? "border-[#A7F3D0] bg-[#ECFDF5] text-[#065F46]"
                  : "border-[#FECACA] bg-[#FEF2F2] text-[#991B1B]"
              }`}
            >
              {toast.type === "success" ? (
                <CheckCircle2 className="h-4 w-4 shrink-0" />
              ) : (
                <AlertCircle className="h-4 w-4 shrink-0" />
              )}
              <span>{toast.message}</span>
            </div>
          </div>
        )}

        {/* Content */}
        <main className="flex-1 p-6 max-w-6xl w-full mx-auto">
          {!connected && !loading ? (
            <div className="mx-auto max-w-lg rounded-lg border border-[#E4E6E1] bg-white p-6">
              <h2 className="text-sm font-bold text-[#111312]">Local Anvil Node Unavailable</h2>
              <p className="mt-1.5 text-xs text-[#5A605C]">
                Start Anvil and deploy the DAO Treasury IAM contracts to connect:
              </p>
              <pre className="mt-3 overflow-x-auto rounded border border-[#E4E6E1] bg-[#F6F7F5] p-3 font-mono text-[11px] text-[#111312]">
{`anvil --silent
forge script script/DeployDAOTreasuryIAM.s.sol:DeployDAOTreasuryIAM --rpc-url http://127.0.0.1:8545 --broadcast --slow`}
              </pre>
              <button
                onClick={refreshAll}
                className="mt-4 rounded-md bg-[#111312] px-4 py-2 text-xs font-semibold text-white hover:bg-[#2A2E2C]"
              >
                Reconnect
              </button>
            </div>
          ) : (
            <>
              {activeTab === "overview" && (
                <OverviewTab state={chainState} deployed={deployed} audit={audit} />
              )}
              {activeTab === "iam" && (
                <IamConsoleTab
                  state={chainState}
                  deployed={deployed}
                  persona={persona}
                  onGrantRole={handleGrantRole}
                  onRevokeRole={handleRevokeRole}
                  onSuspendRole={handleSuspendRole}
                  onUnsuspendRole={handleUnsuspendRole}
                  onBumpEpoch={handleBumpEpoch}
                  onBreakGlass={handleBreakGlass}
                  busy={busy}
                />
              )}
              {activeTab === "treasury" && (
                <TreasuryTab
                  state={chainState}
                  deployed={deployed}
                  onDisburseEth={handleDisburseEth}
                  onDisburseUsdc={handleDisburseUsdc}
                  onToggleWhitelist={handleToggleWhitelist}
                  onToggleFreeze={handleToggleFreeze}
                  busy={busy}
                />
              )}
              {activeTab === "audit" && <AuditTrailTab audit={audit} />}
            </>
          )}
        </main>
      </div>
    </div>
  );
}
