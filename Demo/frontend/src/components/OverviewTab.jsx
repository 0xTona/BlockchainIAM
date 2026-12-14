import React, { useState } from "react";
import { UserPlus, Users } from "lucide-react";
import { shortAddr } from "../lib/contracts.js";

export default function OverviewTab({
  state,
  audit,
  personas = [],
  activePersonaId,
  onSelectPersona,
  onJoinVoter,
  busy = false,
}) {
  const [showJoinForm, setShowJoinForm] = useState(false);
  const [voterName, setVoterName] = useState("");
  const [voterAmount, setVoterAmount] = useState("25000");

  const voters = state.voters || [];
  const totalDaog = Number(state.totalDaogSupply || 0);

  const findPersonaByAddress = (addr) => {
    if (!addr) return null;
    const lower = addr.toLowerCase();
    // Prefer voter personas over Safe Admin if they share an EOA
    return (
      personas.find((p) => !p.isSafeMultisig && p.staticAddress?.toLowerCase() === lower) || null
    );
  };

  const submitJoinVoter = async (e) => {
    e.preventDefault();
    if (!onJoinVoter) return;
    await onJoinVoter({ name: voterName, amountDaog: voterAmount });
    setVoterName("");
    setVoterAmount("25000");
    setShowJoinForm(false);
  };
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

      {/* DAO Governance Voters */}
      <div className="rounded-lg border border-[#E4E6E1] bg-white overflow-hidden">
        <div className="border-b border-[#E4E6E1] bg-[#FAFBFA] px-5 py-3 flex flex-wrap items-center justify-between gap-3">
          <div className="flex items-center gap-2">
            <Users className="h-4 w-4 text-[#12664F]" />
            <h2 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
              DAO Governance Voters ({voters.length})
            </h2>
            <span className="font-mono text-[11px] text-[#5A605C]">
              Total Supply: {totalDaog.toLocaleString()} DAOG
            </span>
          </div>
          <button
            type="button"
            disabled={busy}
            onClick={() => setShowJoinForm((v) => !v)}
            className="inline-flex items-center gap-1.5 rounded-md bg-[#111312] px-3 py-1.5 text-xs font-semibold text-white transition hover:bg-[#2A2E2C] disabled:opacity-40"
          >
            <UserPlus className="h-3.5 w-3.5" />
            {showJoinForm ? "Cancel" : "Join as New Voter"}
          </button>
        </div>

        {showJoinForm && (
          <form
            onSubmit={submitJoinVoter}
            className="border-b border-[#E4E6E1] bg-[#F6F8F6] px-5 py-4 flex flex-wrap items-end gap-3"
          >
            <div className="flex-1 min-w-[180px]">
              <label className="block text-[10px] font-semibold uppercase tracking-wider text-[#5A605C] mb-1">
                Voter Name (optional)
              </label>
              <input
                type="text"
                value={voterName}
                onChange={(e) => setVoterName(e.target.value)}
                placeholder={`DAO Voter #${voters.length}`}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              />
            </div>
            <div className="w-40">
              <label className="block text-[10px] font-semibold uppercase tracking-wider text-[#5A605C] mb-1">
                DAOG Amount
              </label>
              <input
                type="number"
                min="1"
                step="any"
                required
                value={voterAmount}
                onChange={(e) => setVoterAmount(e.target.value)}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              />
            </div>
            <button
              type="submit"
              disabled={busy}
              className="rounded-md bg-[#12664F] px-4 py-1.5 text-xs font-semibold text-white transition hover:bg-[#0E523F] disabled:opacity-40"
            >
              {busy ? "Joining..." : "Create Wallet & Mint DAOG"}
            </button>
          </form>
        )}

        {voters.length === 0 ? (
          <div className="p-6 text-center text-xs text-[#6A716C]">No DAOG holders found on-chain.</div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead className="border-b border-[#ECEEE9] bg-[#FAFBFA] text-[10px] uppercase tracking-wider text-[#6A716C]">
                <tr>
                  <th className="px-5 py-2.5">Voter</th>
                  <th className="px-5 py-2.5">Address</th>
                  <th className="px-5 py-2.5 text-right">DAOG Balance</th>
                  <th className="px-5 py-2.5 text-right">Voting Power</th>
                  <th className="px-5 py-2.5 text-right">Share</th>
                  <th className="px-5 py-2.5 text-right">Action</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#ECEEE9]">
                {voters.map((v, idx) => {
                  const matched = findPersonaByAddress(v.address);
                  const isActive = matched && matched.id === activePersonaId;
                  const sharePct = totalDaog > 0 ? (v.balance / totalDaog) * 100 : 0;
                  return (
                    <tr key={v.address} className="hover:bg-[#FAFBFA]">
                      <td className="px-5 py-2.5 font-semibold text-[#111312]">
                        {matched ? matched.name : `Voter #${idx}`}
                      </td>
                      <td className="px-5 py-2.5 font-mono text-[11px] text-[#5A605C]" title={v.address}>
                        {shortAddr(v.address)}
                      </td>
                      <td className="px-5 py-2.5 text-right font-mono font-semibold text-[#111312]">
                        {v.balance.toLocaleString()} DAOG
                      </td>
                      <td className="px-5 py-2.5 text-right font-mono text-[#12664F]">
                        {v.votingPower.toLocaleString()}
                      </td>
                      <td className="px-5 py-2.5 text-right font-mono text-[#5A605C]">
                        {sharePct.toFixed(1)}%
                      </td>
                      <td className="px-5 py-2.5 text-right">
                        {matched && onSelectPersona ? (
                          <button
                            type="button"
                            disabled={isActive}
                            onClick={() => onSelectPersona(matched.id)}
                            className={`rounded px-2 py-1 text-[11px] font-medium ${
                              isActive
                                ? "bg-[#ECFDF5] text-[#12664F] border border-[#A7F3D0]"
                                : "border border-[#D8DCD6] bg-white text-[#111312] hover:bg-[#F1F3EF]"
                            }`}
                          >
                            {isActive ? "Active Signer" : "Use Signer"}
                          </button>
                        ) : (
                          <span className="text-[11px] text-[#8C938E]">External</span>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}
