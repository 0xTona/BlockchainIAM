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
  UserCheck,
  Vote,
} from "lucide-react";
import {
  DEFAULT_RPC_URL,
  PERSONAS,
  ROLES,
  ROLE_NAME_MAP,
  fetchDeployments,
  createContracts,
  executeWithPersona,
  getPersonaAddress,
  formatError,
  shortAddr,
  loadCustomVoters,
  saveCustomVoters,
  registerNewVoter,
} from "./lib/contracts.js";
import { indexAuditEvents } from "./lib/auditIndexer.js";
import OverviewTab from "./components/OverviewTab.jsx";
import IamConsoleTab from "./components/IamConsoleTab.jsx";
import TreasuryTab from "./components/TreasuryTab.jsx";
import AuditTrailTab from "./components/AuditTrailTab.jsx";
import GovernanceTab from "./components/GovernanceTab.jsx";
import { saveReasonCommitment, lookupReason } from "./lib/reasonStore.js";

export default function App() {
  const [activeTab, setActiveTab] = useState("overview");
  const [rpcUrl] = useState(DEFAULT_RPC_URL);
  const [customVoters, setCustomVoters] = useState(() => loadCustomVoters());
  const [personaId, setPersonaId] = useState("safe_admin");
  const [connected, setConnected] = useState(false);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [toast, setToast] = useState(null);
  const [copiedSafe, setCopiedSafe] = useState(false);
  const [copiedSigner, setCopiedSigner] = useState(false);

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
    voters: [],
    totalDaogSupply: 0,
  });
  const [audit, setAudit] = useState({
    latestBlock: 0,
    events: [],
    safeExecCount: 0,
    alerts: [],
  });

  const allPersonas = [...PERSONAS, ...customVoters];
  const persona = allPersonas.find((p) => p.id === personaId) || allPersonas[0];
  const activeSignerAddress = getPersonaAddress(persona, deployed);

  const showToast = (type, message) => {
    setToast({ type, message });
    setTimeout(() => setToast(null), 6500);
  };

  const copyText = (text, setFlag) => {
    if (!text) return;
    navigator.clipboard?.writeText(text);
    setFlag(true);
    setTimeout(() => setFlag(false), 1500);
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

      const knownLabels = {
        [dep.safe?.toLowerCase()]: "Safe 3-of-5 Multi-sig",
        [dep.dao?.toLowerCase()]: "LinearVotingDAO",
        [dep.treasuryManager?.toLowerCase()]: "Treasury Manager",
        [dep.spenderAlice?.toLowerCase()]: "Spender Alice",
        [dep.guardianCouncil?.toLowerCase()]: "Guardian Council",
        [dep.vendor?.toLowerCase()]: "Vendor",
      };
      for (const p of PERSONAS) {
        const addr = getPersonaAddress(p, dep);
        if (addr && !knownLabels[addr.toLowerCase()]) {
          knownLabels[addr.toLowerCase()] = p.name;
        }
      }

      const pairMap = new Map();
      const addTracked = (roleIdBig, accountAddr) => {
        if (!accountAddr) return;
        const key = `${roleIdBig.toString()}:${accountAddr.toLowerCase()}`;
        if (!pairMap.has(key)) {
          pairMap.set(key, {
            roleId: BigInt(roleIdBig),
            roleName: ROLE_NAME_MAP[roleIdBig.toString()] || `ROLE_${roleIdBig}`,
            account: accountAddr,
            label: knownLabels[accountAddr.toLowerCase()] || "Custom Account",
          });
        }
      };

      addTracked(0n, dep.safe);
      addTracked(1n, dep.dao);
      addTracked(2n, dep.treasuryManager);
      addTracked(3n, dep.spenderAlice);
      addTracked(4n, dep.guardianCouncil);

      for (const ev of auditData.events) {
        if ((ev.kind === "GRANT" || ev.kind === "BREAK_GLASS") && ev.subject && ev.roleId != null) {
          addTracked(BigInt(ev.roleId), ev.subject);
        }
      }

      const roleMatrix = await Promise.all(
        [...pairMap.values()].map(async (item) => {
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
            flags: Number(ext.flags),
          };
        })
      );

      // Discover all on-chain DAOG token holders (voters)
      const [transferLogs, totalSupplyRaw] = await Promise.all([
        contracts.govToken.queryFilter(contracts.govToken.filters.Transfer(), 0, "latest"),
        contracts.govToken.totalSupply(),
      ]);
      const holderSet = new Set();
      for (const log of transferLogs) {
        const to = log.args?.[1];
        if (to && to !== ethers.ZeroAddress) holderSet.add(ethers.getAddress(to));
      }
      const votersRaw = await Promise.all(
        [...holderSet].map(async (addr) => {
          const [bal, votes] = await Promise.all([
            contracts.govToken.balanceOf(addr),
            contracts.govToken.getVotes(addr),
          ]);
          return {
            address: addr,
            balance: Number(ethers.formatUnits(bal, 18)),
            votingPower: Number(ethers.formatUnits(votes, 18)),
          };
        })
      );
      const voters = votersRaw
        .filter((v) => v.balance > 0)
        .sort((a, b) => b.balance - a.balance);

      // Load LinearVotingDAO governance state & proposals
      const [
        votingDelayBlocks,
        votingPeriodBlocks,
        quorumVotesRaw,
        proposalThresholdRaw,
        proposalCountRaw,
      ] = await Promise.all([
        contracts.dao.votingDelayBlocks(),
        contracts.dao.votingPeriodBlocks(),
        contracts.dao.quorumVotes(),
        contracts.dao.proposalThreshold(),
        contracts.dao.proposalCount(),
      ]);
      const pCount = Number(proposalCountRaw);
      const proposals = [];
      for (let pid = pCount; pid >= 1; pid--) {
        const [prop, st, voted] = await Promise.all([
          contracts.dao.getProposal(pid),
          contracts.dao.state(pid),
          activeSignerAddress ? contracts.dao.hasVoted(pid, activeSignerAddress) : false,
        ]);
        proposals.push({
          id: pid,
          proposer: prop.proposer,
          target: prop.target,
          snapshotBlock: Number(prop.snapshotBlock),
          endBlock: Number(prop.endBlock),
          forVotes: Number(ethers.formatUnits(prop.forVotes, 18)),
          againstVotes: Number(ethers.formatUnits(prop.againstVotes, 18)),
          abstainVotes: Number(ethers.formatUnits(prop.abstainVotes, 18)),
          stateIndex: Number(st),
          currentSignerHasVoted: Boolean(voted),
          description:
            lookupReason(prop.descriptionHash)?.plaintext || `Target ${shortAddr(prop.target)}`,
        });
      }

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
        voters,
        totalDaogSupply: Number(ethers.formatUnits(totalSupplyRaw, 18)),
        governance: {
          votingDelayBlocks: Number(votingDelayBlocks),
          votingPeriodBlocks: Number(votingPeriodBlocks),
          quorumVotes: Number(ethers.formatUnits(quorumVotesRaw, 18)),
          proposalThreshold: Number(ethers.formatUnits(proposalThresholdRaw, 18)),
          proposals,
        },
      });
      setAudit(auditData);
      setConnected(true);
    } catch {
      setConnected(false);
    } finally {
      setLoading(false);
    }
  }, [rpcUrl, activeSignerAddress]);

  useEffect(() => {
    refreshAll();
  }, [refreshAll]);

  const runAction = async (label, fn) => {
    setBusy(true);
    try {
      const provider = new ethers.JsonRpcProvider(rpcUrl, undefined, { cacheTimeout: -1 });
      const contracts = createContracts(deployed, provider);
      await fn(contracts, provider);
      showToast("success", `[${persona.name}] ${label} confirmed on-chain.`);
      await refreshAll();
    } catch (err) {
      showToast("error", `[${persona.name}] ${label} reverted: ${formatError(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const handleJoinVoter = async ({ name, amountDaog }) => {
    const amount = Number(amountDaog);
    if (!Number.isFinite(amount) || amount <= 0) {
      showToast("error", "DAOG amount must be greater than 0.");
      return;
    }
    setBusy(true);
    try {
      const newVoter = await registerNewVoter({
        deployed,
        rpcUrl,
        name,
        amountDaog: amount,
      });
      setCustomVoters((prev) => {
        const next = [...prev, newVoter];
        saveCustomVoters(next);
        return next;
      });
      setPersonaId(newVoter.id);
      showToast(
        "success",
        `New voter ${newVoter.name} (${shortAddr(newVoter.staticAddress)}) joined with ${amount.toLocaleString()} DAOG & delegated voting power.`
      );
      await refreshAll();
    } catch (err) {
      showToast("error", `Join as voter failed: ${formatError(err)}`);
    } finally {
      setBusy(false);
    }
  };

  // =========================================================================
  // ALL ACTIONS STRICTLY SIGNED BY CURRENT `persona` (ACTIVE SIGNER)
  // =========================================================================

  const handleGrantRole = (roleId, account, delay, ttlDays, quota, reasonHash) =>
    runAction("Grant Role", async (c, provider) => {
      const latestBlock = await provider.getBlock("latest");
      const validUntil =
        Number(ttlDays) > 0 ? Number(latestBlock.timestamp) + Number(ttlDays) * 86400 : 0;
      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.accessManager,
        targetContract: c.am,
        fnName: "grantRoleWithPolicy",
        args: [roleId, account, delay, validUntil, quota, reasonHash],
      });
    });

  const handleBreakGlass = (roleId, account, durationSec, reasonHash) =>
    runAction("Break-Glass Grant", async (c, provider) => {
      const latestBlock = await provider.getBlock("latest");
      const validUntil = Number(latestBlock.timestamp) + Number(durationSec);
      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.accessManager,
        targetContract: c.am,
        fnName: "grantBreakGlassRole",
        args: [roleId, account, validUntil, reasonHash],
      });
    });

  const handleRevokeRole = (roleId, account, reasonHash) =>
    runAction("Explicit Revoke", async (c, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.accessManager,
        targetContract: c.am,
        fnName: "revokeRoleWithReason",
        args: [roleId, account, reasonHash],
      });
    });

  const handleRenounceRole = (roleId, account, reasonHash) =>
    runAction("Self-Renounce Role", async (c, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.accessManager,
        targetContract: c.am,
        fnName: "renounceRoleWithReason",
        args: [roleId, account, reasonHash],
      });
    });

  const handleSuspendRole = (roleId, account, reasonHash) =>
    runAction("Suspend Role", async (c, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.accessManager,
        targetContract: c.am,
        fnName: "suspendRole",
        args: [roleId, account, reasonHash],
      });
    });

  const handleUnsuspendRole = (roleId, account, reasonHash) =>
    runAction("Unsuspend Role", async (c, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.accessManager,
        targetContract: c.am,
        fnName: "unsuspendRole",
        args: [roleId, account, reasonHash],
      });
    });

  const handleBumpEpoch = (roleId, reasonHash) =>
    runAction("O(1) Mass Epoch Bump", async (c, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.accessManager,
        targetContract: c.am,
        fnName: "bumpRoleEpoch",
        args: [roleId, reasonHash],
      });
    });

  // Treasury & Guard Actions — strictly signed by `persona`
  const handleDisburseEth = (recipient, amountEth, reasonHash) =>
    runAction(`Disburse ${amountEth} ETH`, async (c, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.treasuryModule,
        targetContract: c.mod,
        fnName: "disburseETH",
        args: [recipient, ethers.parseEther(amountEth), reasonHash],
      });
    });

  const handleDisburseUsdc = (recipient, amountUsdc, reasonHash) =>
    runAction(`Disburse ${amountUsdc} USDC`, async (c, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.treasuryModule,
        targetContract: c.mod,
        fnName: "disburseERC20",
        args: [deployed.usdc, recipient, ethers.parseUnits(amountUsdc, 6), reasonHash],
      });
    });

  const handleToggleWhitelist = (addr, allowed) =>
    runAction(allowed ? "Whitelist Recipient" : "Remove Recipient", async (c, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.treasuryModule,
        targetContract: c.mod,
        fnName: "setWhitelistedRecipient",
        args: [addr, allowed],
      });
    });

  const handleSetAllowance = (assetType, maxPerPeriodStr, maxSingleTxStr, periodDaysStr) =>
    runAction(`Update ${assetType} Allowance`, async (c, provider) => {
      const isEth = assetType === "ETH";
      const tokenAddr = isEth ? ethers.ZeroAddress : deployed.usdc;
      const maxPerPeriod = isEth
        ? ethers.parseEther(maxPerPeriodStr)
        : ethers.parseUnits(maxPerPeriodStr, 6);
      const maxSingleTx = isEth
        ? ethers.parseEther(maxSingleTxStr)
        : ethers.parseUnits(maxSingleTxStr, 6);
      const periodSeconds = Math.floor(Number(periodDaysStr) * 86400);

      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.treasuryModule,
        targetContract: c.mod,
        fnName: "setAllowance",
        args: [tokenAddr, maxPerPeriod, maxSingleTx, periodSeconds],
      });
    });

  const handleToggleFreeze = (freeze, reasonHash) =>
    runAction(freeze ? "Emergency Freeze" : "Lift Emergency Freeze", async (c, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts: c,
        provider,
        targetAddress: deployed.safetyGuard,
        targetContract: c.guard,
        fnName: "setEmergencyFreeze",
        args: [freeze, reasonHash],
      });
    });

  const handleFastForward = () =>
    runAction("Advance Chain +1 Day", async (_c, provider) => {
      await provider.send("evm_increaseTime", [86400]);
      await provider.send("anvil_mine", ["0x1"]);
    });

  const handleMineBlocks = (count) =>
    runAction(`Mine +${count} Blocks`, async (_c, provider) => {
      await provider.send("anvil_mine", [`0x${Number(count).toString(16)}`]);
    });

  const handleCreateProposal = ({ actionType, roleId, account, validDays, maxUses, description }) =>
    runAction("Create DAO Proposal", async (contracts, provider) => {
      const { hash: descHash } = saveReasonCommitment(
        `dao-prop-${Date.now()}`,
        description
      );
      let calldata;
      if (actionType === "grant") {
        const latestBlock = await provider.getBlock("latest");
        const validUntil = validDays > 0 ? Number(latestBlock.timestamp) + validDays * 86400 : 0;
        calldata = contracts.am.interface.encodeFunctionData("grantRoleWithPolicy", [
          roleId,
          account,
          0,
          validUntil,
          maxUses,
          descHash,
        ]);
      } else {
        calldata = contracts.am.interface.encodeFunctionData("revokeRoleWithReason", [
          roleId,
          account,
          descHash,
        ]);
      }
      await executeWithPersona({
        persona,
        deployed,
        contracts,
        provider,
        targetAddress: deployed.dao,
        targetContract: contracts.dao,
        fnName: "propose",
        args: [deployed.accessManager, calldata, descHash],
      });
    });

  const handleCastVote = (proposalId, support) =>
    runAction(`Cast Vote on Proposal #${proposalId}`, async (contracts, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts,
        provider,
        targetAddress: deployed.dao,
        targetContract: contracts.dao,
        fnName: "castVote",
        args: [proposalId, support],
      });
    });

  const handleQueueProposal = (proposalId) =>
    runAction(`Queue Proposal #${proposalId}`, async (contracts, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts,
        provider,
        targetAddress: deployed.dao,
        targetContract: contracts.dao,
        fnName: "queueProposal",
        args: [proposalId],
      });
    });

  const handleExecuteProposal = (proposalId) =>
    runAction(`Execute Proposal #${proposalId}`, async (contracts, provider) => {
      await executeWithPersona({
        persona,
        deployed,
        contracts,
        provider,
        targetAddress: deployed.dao,
        targetContract: contracts.dao,
        fnName: "executeProposal",
        args: [proposalId],
      });
    });

  const navGroups = [
    {
      section: "Treasury",
      items: [
        { id: "overview", label: "Vault Overview", icon: Landmark },
        { id: "governance", label: "Governance & Voting", icon: Vote },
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
      <aside className="w-full border-b border-[#E4E6E1] bg-white lg:w-64 lg:shrink-0 lg:border-b-0 lg:border-r flex flex-col justify-between">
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
                onClick={() => copyText(deployed.safe, setCopiedSafe)}
                className="mt-1 flex w-full items-center justify-between rounded border border-[#E4E6E1] bg-white px-2.5 py-1.5 font-mono text-[11px] text-[#111312] transition hover:border-[#12664F]"
              >
                <span>{shortAddr(deployed.safe)}</span>
                {copiedSafe ? (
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

        {/* Active Signer Footer */}
        <div className="border-t border-[#E4E6E1] p-4 bg-[#FAFBFA]">
          <div className="mb-1.5 flex items-center justify-between">
            <label className="text-[10px] font-semibold uppercase tracking-widest text-[#6A716C]">
              Active Signer (msg.sender)
            </label>
            <span className="rounded bg-[#ECFDF5] px-1.5 py-0.5 font-mono text-[9px] font-semibold text-[#12664F] border border-[#A7F3D0]">
              STRICT
            </span>
          </div>
          <select
            value={personaId}
            onChange={(e) => setPersonaId(e.target.value)}
            className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 text-xs font-medium text-[#111312] focus:border-[#12664F] focus:outline-none"
          >
            {allPersonas.map((p) => (
              <option key={p.id} value={p.id}>
                {p.name}
              </option>
            ))}
          </select>
          <div className="mt-1.5 font-mono text-[10px] text-[#12664F] font-medium">
            {persona.roleBadge}
          </div>
          {activeSignerAddress && (
            <button
              type="button"
              onClick={() => copyText(activeSignerAddress, setCopiedSigner)}
              className="mt-1.5 flex w-full items-center justify-between rounded border border-[#E4E6E1] bg-white px-2 py-1 font-mono text-[10px] text-[#4A504C] hover:border-[#12664F]"
              title={activeSignerAddress}
            >
              <span>{shortAddr(activeSignerAddress)}</span>
              {copiedSigner ? (
                <Check className="h-3 w-3 text-[#12664F]" />
              ) : (
                <Copy className="h-3 w-3 text-[#8C938E]" />
              )}
            </button>
          )}
        </div>
      </aside>

      {/* Main Workspace */}
      <div className="flex-1 flex flex-col min-w-0">
        {/* Top Utility Bar */}
        <header className="flex flex-wrap items-center justify-between gap-3 border-b border-[#E4E6E1] bg-white px-6 py-3">
          <div className="flex flex-wrap items-center gap-2.5">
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

            <div className="flex items-center gap-1.5 rounded-full border border-[#D8DCD6] bg-white px-3 py-1 text-[11px]">
              <UserCheck className="h-3.5 w-3.5 text-[#12664F]" />
              <span className="text-[#5A605C]">Tx Signer:</span>
              <span className="font-semibold text-[#111312]">{persona.name}</span>
              {activeSignerAddress && (
                <span className="font-mono text-[#6A716C]">({shortAddr(activeSignerAddress)})</span>
              )}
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
cd Demo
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
                <OverviewTab
                  state={chainState}
                  deployed={deployed}
                  audit={audit}
                  personas={allPersonas}
                  activePersonaId={personaId}
                  onSelectPersona={setPersonaId}
                  onJoinVoter={handleJoinVoter}
                  busy={busy}
                />
              )}
              {activeTab === "governance" && (
                <GovernanceTab
                  state={chainState}
                  deployed={deployed}
                  persona={persona}
                  activeSignerAddress={activeSignerAddress}
                  onCreateProposal={handleCreateProposal}
                  onCastVote={handleCastVote}
                  onQueueProposal={handleQueueProposal}
                  onExecuteProposal={handleExecuteProposal}
                  onMineBlocks={handleMineBlocks}
                  busy={busy}
                />
              )}
              {activeTab === "iam" && (
                <IamConsoleTab
                  state={chainState}
                  deployed={deployed}
                  persona={persona}
                  activeSignerAddress={activeSignerAddress}
                  onGrantRole={handleGrantRole}
                  onRevokeRole={handleRevokeRole}
                  onRenounceRole={handleRenounceRole}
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
                  persona={persona}
                  activeSignerAddress={activeSignerAddress}
                  onDisburseEth={handleDisburseEth}
                  onDisburseUsdc={handleDisburseUsdc}
                  onToggleWhitelist={handleToggleWhitelist}
                  onSetAllowance={handleSetAllowance}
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
