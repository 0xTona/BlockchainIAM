import React from "react";
import { CheckCircle2, AlertTriangle, Shield } from "lucide-react";
import { shortAddr } from "../lib/contracts.js";

export default function OverviewTab({ state, deployed, audit }) {
  const ethBal = Number(state.safeEthBalance || 0);
  const ethFloor = Number(state.minEthReserve || 0);
  const ethSpendable = Math.max(0, ethBal - ethFloor);
  const ethFloorPct = ethBal > 0 ? Math.min(100, (ethFloor / ethBal) * 100) : 0;

  const usdcBal = Number(state.safeUsdcBalance || 0);
  const usdcFloor = Number(state.minUsdcReserve || 0);
  const usdcSpendable = Math.max(0, usdcBal - usdcFloor);
  const usdcFloorPct = usdcBal > 0 ? Math.min(100, (usdcFloor / usdcBal) * 100) : 0;

  const layers = [
    {
      layer: "L1",
      name: "Governance",
      contract: "LinearVotingDAO",
      address: deployed.dao,
      scope: "ERC20Votes snapshot voting · 48h Timelock",
    },
    {
      layer: "L2",
      name: "IAM & Audit",
      contract: "DAOAccessManager",
      address: deployed.accessManager,
      scope: "1-slot TTL/Quota · O(1) Epoch · SoD · Event Trail",
    },
    {
      layer: "L3",
      name: "Policy Enforcement",
      contract: "TreasuryPolicyModule",
      address: deployed.treasuryModule,
      scope: "PeriodicAllowance · Whitelist · CEI + ReentrancyGuard",
    },
    {
      layer: "L4",
      name: "Vault & Dual Guard",
      contract: "SafeL2 v1.5 + SafetyGuard",
      address: deployed.safe,
      scope: "3-of-5 Multi-sig · ITransactionGuard + IModuleGuard",
    },
  ];

  const invariants = [
    {
      code: "INV-1",
      label: "No Module DELEGATECALL",
      value: "Enforced by IModuleGuard",
      ok: true,
    },
    {
      code: "INV-2",
      label: "No Module Self-Mutation",
      value: "Safe target blocked for modules",
      ok: true,
    },
    {
      code: "INV-3",
      label: "Hard Tx Cap & Freeze",
      value: `${state.hardSingleTxCap} ETH cap · ${state.emergencyFrozen ? "FROZEN" : "OPERATIONAL"}`,
      ok: !state.emergencyFrozen,
    },
    {
      code: "INV-4",
      label: "Post-Tx Reserve Floors",
      value: `>= ${ethFloor} ETH & >= ${usdcFloor.toLocaleString()} USDC`,
      ok: ethBal >= ethFloor && usdcBal >= usdcFloor,
    },
  ];

  return (
    <div className="space-y-6">
      {/* Page Title */}
      <div className="flex flex-wrap items-end justify-between gap-4 border-b border-[#E4E6E1] pb-4">
        <div>
          <h1 className="text-xl font-bold tracking-tight text-[#111312]">
            Treasury Balance & Custody Status
          </h1>
          <p className="mt-0.5 text-xs text-[#5A605C]">
            Real-time on-chain state of Safe v1.5 Vault, Reserve Floors, and 4-Layer Security Controls
          </p>
        </div>
        <div className="flex items-center gap-4 text-xs">
          <div className="text-right">
            <div className="text-[10px] uppercase tracking-wider text-[#6A716C]">Audit Events</div>
            <div className="font-mono font-semibold text-[#111312]">{audit.events.length}</div>
          </div>
          <div className="h-6 w-px bg-[#E4E6E1]" />
          <div className="text-right">
            <div className="text-[10px] uppercase tracking-wider text-[#6A716C]">Module Execs</div>
            <div className="font-mono font-semibold text-[#111312]">{audit.safeExecCount}</div>
          </div>
          <div className="h-6 w-px bg-[#E4E6E1]" />
          <div className="text-right">
            <div className="text-[10px] uppercase tracking-wider text-[#6A716C]">Tracked Admins</div>
            <div className="font-mono font-semibold text-[#111312]">{state.adminCount}</div>
          </div>
        </div>
      </div>

      {/* Asset Custody Cards */}
      <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
        {/* ETH Card */}
        <div className="rounded-lg border border-[#E4E6E1] bg-white p-5">
          <div className="flex items-center justify-between">
            <span className="text-xs font-semibold uppercase tracking-wider text-[#5A605C]">
              Native ETH Reserve
            </span>
            <span className="font-mono text-[11px] text-[#12664F] bg-[#ECFDF5] border border-[#A7F3D0] rounded px-2 py-0.5">
              Spendable: {ethSpendable.toFixed(2)} ETH
            </span>
          </div>
          <div className="mt-3 flex items-baseline gap-2.5">
            <span className="text-3xl font-bold tracking-tight text-[#111312] tabular-nums">
              {ethBal.toFixed(2)}
            </span>
            <span className="text-sm font-medium text-[#5A605C]">ETH</span>
          </div>
          <div className="mt-4">
            <div className="flex justify-between text-[11px] text-[#5A605C] mb-1.5">
              <span>Protected Reserve Floor ({ethFloor} ETH)</span>
              <span className="font-mono">{ethFloorPct.toFixed(0)}% locked</span>
            </div>
            <div className="h-2 w-full overflow-hidden rounded-full bg-[#ECEEE9]">
              <div
                className="h-full bg-[#12664F]"
                style={{ width: `${ethFloorPct}%` }}
              />
            </div>
          </div>
        </div>

        {/* USDC Card */}
        <div className="rounded-lg border border-[#E4E6E1] bg-white p-5">
          <div className="flex items-center justify-between">
            <span className="text-xs font-semibold uppercase tracking-wider text-[#5A605C]">
              USDC Stablecoin Reserve
            </span>
            <span className="font-mono text-[11px] text-[#12664F] bg-[#ECFDF5] border border-[#A7F3D0] rounded px-2 py-0.5">
              Spendable: {usdcSpendable.toLocaleString()} USDC
            </span>
          </div>
          <div className="mt-3 flex items-baseline gap-2.5">
            <span className="text-3xl font-bold tracking-tight text-[#111312] tabular-nums">
              {usdcBal.toLocaleString()}
            </span>
            <span className="text-sm font-medium text-[#5A605C]">USDC</span>
          </div>
          <div className="mt-4">
            <div className="flex justify-between text-[11px] text-[#5A605C] mb-1.5">
              <span>Protected Reserve Floor ({usdcFloor.toLocaleString()} USDC)</span>
              <span className="font-mono">{usdcFloorPct.toFixed(0)}% locked</span>
            </div>
            <div className="h-2 w-full overflow-hidden rounded-full bg-[#ECEEE9]">
              <div
                className="h-full bg-[#111312]"
                style={{ width: `${usdcFloorPct}%` }}
              />
            </div>
          </div>
        </div>
      </div>

      {/* 4-Layer Architecture Table + Guard Invariants */}
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-12">
        {/* Left: Architecture */}
        <div className="rounded-lg border border-[#E4E6E1] bg-white lg:col-span-7 overflow-hidden">
          <div className="border-b border-[#E4E6E1] px-5 py-3.5 flex items-center justify-between bg-[#FAFBFA]">
            <h2 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
              4-Layer Defense-in-Depth Stack
            </h2>
            <span className="font-mono text-[11px] text-[#5A605C]">On-Chain Registry</span>
          </div>
          <div className="divide-y divide-[#ECEEE9]">
            {layers.map((l) => (
              <div
                key={l.layer}
                className="flex flex-col justify-between gap-1 px-5 py-3.5 sm:flex-row sm:items-center"
              >
                <div>
                  <div className="flex items-center gap-2">
                    <span className="font-mono text-[11px] font-semibold text-[#12664F]">
                      {l.layer}
                    </span>
                    <span className="text-sm font-semibold text-[#111312]">{l.name}</span>
                    <span className="font-mono text-xs text-[#5A605C]">· {l.contract}</span>
                  </div>
                  <p className="mt-0.5 text-xs text-[#6A716C]">{l.scope}</p>
                </div>
                <span className="font-mono text-xs text-[#4A504C] shrink-0">
                  {shortAddr(l.address)}
                </span>
              </div>
            ))}
          </div>
        </div>

        {/* Right: Safety Guard + Epochs */}
        <div className="space-y-6 lg:col-span-5">
          <div className="rounded-lg border border-[#E4E6E1] bg-white overflow-hidden">
            <div className="border-b border-[#E4E6E1] px-5 py-3.5 flex items-center justify-between bg-[#FAFBFA]">
              <div className="flex items-center gap-2">
                <Shield className="h-3.5 w-3.5 text-[#12664F]" />
                <h2 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
                  Safety Guard Invariants
                </h2>
              </div>
              <span
                className={`font-mono text-[10px] font-semibold uppercase ${
                  state.emergencyFrozen ? "text-[#B91C1C]" : "text-[#12664F]"
                }`}
              >
                {state.emergencyFrozen ? "Frozen" : "Armed"}
              </span>
            </div>
            <div className="divide-y divide-[#ECEEE9]">
              {invariants.map((inv) => (
                <div key={inv.code} className="flex items-start justify-between gap-3 px-5 py-3">
                  <div>
                    <div className="flex items-center gap-2">
                      <span className="font-mono text-[10px] font-semibold text-[#6A716C]">
                        {inv.code}
                      </span>
                      <span className="text-xs font-semibold text-[#111312]">{inv.label}</span>
                    </div>
                    <div className="mt-0.5 text-[11px] text-[#5A605C]">{inv.value}</div>
                  </div>
                  {inv.ok ? (
                    <CheckCircle2 className="h-4 w-4 shrink-0 text-[#12664F] mt-0.5" />
                  ) : (
                    <AlertTriangle className="h-4 w-4 shrink-0 text-[#B91C1C] mt-0.5" />
                  )}
                </div>
              ))}
            </div>
          </div>

          <div className="rounded-lg border border-[#E4E6E1] bg-white p-4">
            <div className="text-[11px] font-bold uppercase tracking-wider text-[#5A605C] mb-2.5">
              Role Epochs (O(1) Mass Revocation)
            </div>
            <div className="grid grid-cols-2 gap-2">
              {Object.entries(state.roleEpochs || {}).map(([name, ep]) => (
                <div
                  key={name}
                  className="flex items-center justify-between rounded border border-[#ECEEE9] bg-[#FAFBFA] px-2.5 py-1.5 text-xs"
                >
                  <span className="truncate text-[#4A504C]">{name.replace("_ROLE", "")}</span>
                  <span className="font-mono font-semibold text-[#111312]">v{ep}</span>
                </div>
              ))}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
