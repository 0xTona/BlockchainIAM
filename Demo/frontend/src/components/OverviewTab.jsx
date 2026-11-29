import React from "react";
import { shortAddr } from "../lib/contracts.js";

export default function OverviewTab({ state, audit }) {
  const ethBal = Number(state.safeEthBalance || 0);
  const ethFloor = Number(state.minEthReserve || 0);
  const ethSpendable = Math.max(0, ethBal - ethFloor);
  const ethFloorPct = ethBal > 0 ? Math.min(100, (ethFloor / ethBal) * 100) : 0;

  const usdcBal = Number(state.safeUsdcBalance || 0);
  const usdcFloor = Number(state.minUsdcReserve || 0);
  const usdcSpendable = Math.max(0, usdcBal - usdcFloor);
  const usdcFloorPct = usdcBal > 0 ? Math.min(100, (usdcFloor / usdcBal) * 100) : 0;

  const recentEvents = [...(audit.events || [])].reverse().slice(0, 6);

  return (
    <div className="space-y-6">
      {/* Page Title */}
      <div className="flex flex-wrap items-end justify-between gap-4 border-b border-[#E4E6E1] pb-4">
        <div>
          <h1 className="text-xl font-bold tracking-tight text-[#111312]">
            Treasury Balance & Custody Status
          </h1>
          <p className="mt-0.5 text-xs text-[#5A605C]">
            Live on-chain Safe v1.5 balances, protected reserve floors, and recent activity
          </p>
        </div>
        <div className="flex items-center gap-4 text-xs">
          <div className="text-right">
            <div className="text-[10px] uppercase tracking-wider text-[#6A716C]">Hard Tx Cap</div>
            <div className="font-mono font-semibold text-[#111312]">
              {state.hardSingleTxCap} ETH
            </div>
          </div>
          <div className="h-6 w-px bg-[#E4E6E1]" />
          <div className="text-right">
            <div className="text-[10px] uppercase tracking-wider text-[#6A716C]">Module Execs</div>
            <div className="font-mono font-semibold text-[#111312]">{audit.safeExecCount}</div>
          </div>
          <div className="h-6 w-px bg-[#E4E6E1]" />
          <div className="text-right">
            <div className="text-[10px] uppercase tracking-wider text-[#6A716C]">Audit Events</div>
            <div className="font-mono font-semibold text-[#111312]">{audit.events.length}</div>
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
              <div className="h-full bg-[#12664F]" style={{ width: `${ethFloorPct}%` }} />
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
              <div className="h-full bg-[#111312]" style={{ width: `${usdcFloorPct}%` }} />
            </div>
          </div>
        </div>
      </div>

      {/* Recent Activity + Role Epochs */}
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-12">
        <div className="rounded-lg border border-[#E4E6E1] bg-white overflow-hidden lg:col-span-8">
          <div className="border-b border-[#E4E6E1] bg-[#FAFBFA] px-5 py-3 flex items-center justify-between">
            <h2 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
              Recent Vault & IAM Activity
            </h2>
            <span className="font-mono text-[11px] text-[#5A605C]">Latest {recentEvents.length}</span>
          </div>
          {recentEvents.length === 0 ? (
            <div className="p-6 text-center text-xs text-[#6A716C]">No on-chain events recorded.</div>
          ) : (
            <div className="divide-y divide-[#ECEEE9]">
              {recentEvents.map((ev) => (
                <div
                  key={ev.id}
                  className="flex flex-wrap items-center justify-between gap-2 px-5 py-3 text-xs"
                >
                  <div className="flex items-center gap-2.5">
                    <span className="font-mono text-[10px] text-[#6A716C]">#{ev.blockNumber}</span>
                    <span className="font-semibold text-[#111312]">{ev.title}</span>
                    {ev.roleName && (
                      <span className="rounded bg-[#F1F3EF] px-1.5 py-0.5 font-mono text-[10px] text-[#4A504C]">
                        {ev.roleName}
                      </span>
                    )}
                  </div>
                  <span className="font-mono text-[11px] text-[#6A716C]">
                    {ev.subject ? shortAddr(ev.subject) : shortAddr(ev.actor)}
                  </span>
                </div>
              ))}
            </div>
          )}
        </div>

        <div className="rounded-lg border border-[#E4E6E1] bg-white p-5 lg:col-span-4 self-start">
          <div className="text-xs font-bold uppercase tracking-wider text-[#111312] mb-3">
            Role Epochs
          </div>
          <div className="space-y-2">
            {Object.entries(state.roleEpochs || {}).map(([name, ep]) => (
              <div
                key={name}
                className="flex items-center justify-between rounded border border-[#ECEEE9] bg-[#FAFBFA] px-3 py-2 text-xs"
              >
                <span className="truncate text-[#4A504C]">{name.replace("_ROLE", "")}</span>
                <span className="font-mono font-semibold text-[#111312]">v{ep}</span>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>
  );
}
