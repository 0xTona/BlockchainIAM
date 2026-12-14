import React, { useState } from "react";
import { Vote, PlusCircle, CheckCircle2, XCircle, MinusCircle, Clock, Play, Layers } from "lucide-react";
import { ROLES, shortAddr } from "../lib/contracts.js";

const PROPOSAL_STATES = [
  "Pending",
  "Active",
  "Defeated",
  "Succeeded",
  "Queued",
  "Executed",
  "Canceled",
];

const STATE_BADGE = {
  Pending: "bg-[#FEF3C7] text-[#92400E] border-[#FDE68A]",
  Active: "bg-[#DBEAFE] text-[#1E40AF] border-[#BFDBFE]",
  Defeated: "bg-[#FEF2F2] text-[#991B1B] border-[#FECACA]",
  Succeeded: "bg-[#ECFDF5] text-[#065F46] border-[#A7F3D0]",
  Queued: "bg-[#F3E8FF] text-[#6B21A8] border-[#E9D5FF]",
  Executed: "bg-[#111312] text-white border-[#111312]",
  Canceled: "bg-[#F3F4F6] text-[#4B5563] border-[#D1D5DB]",
};

export default function GovernanceTab({
  state,
  deployed,
  persona,
  activeSignerAddress,
  onCreateProposal,
  onCastVote,
  onQueueProposal,
  onExecuteProposal,
  onMineBlocks,
  busy,
}) {
  const [actionType, setActionType] = useState("grant");
  const [roleId, setRoleId] = useState("3");
  const [account, setAccount] = useState(deployed.spenderAlice || "");
  const [validDays, setValidDays] = useState("30");
  const [maxUses, setMaxUses] = useState("10");
  const [description, setDescription] = useState("");

  const gov = state.governance || {
    votingDelayBlocks: 2,
    votingPeriodBlocks: 10,
    quorumVotes: 100000,
    proposalThreshold: 10000,
    proposals: [],
  };

  const proposals = gov.proposals || [];

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!onCreateProposal) return;
    await onCreateProposal({
      actionType,
      roleId: BigInt(roleId),
      account: account.trim() || deployed.spenderAlice,
      validDays: Number(validDays || 30),
      maxUses: Number(maxUses || 10),
      description: description.trim() || `${actionType === "grant" ? "Grant" : "Revoke"} role #${roleId}`,
    });
    setDescription("");
  };

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-wrap items-end justify-between gap-4 border-b border-[#E4E6E1] pb-4">
        <div>
          <h1 className="text-xl font-bold tracking-tight text-[#111312]">
            DAO Governance · Proposals & Voting
          </h1>
          <p className="mt-0.5 text-xs text-[#5A605C]">
            LinearVotingDAO (1 DAOG = 1 Vote · Quorum {gov.quorumVotes.toLocaleString()} · Threshold{" "}
            {gov.proposalThreshold.toLocaleString()} · Delay {gov.votingDelayBlocks} blk · Period{" "}
            {gov.votingPeriodBlocks} blk)
          </p>
        </div>
        <div className="flex items-center gap-2">
          <button
            type="button"
            disabled={busy}
            onClick={() => onMineBlocks?.(3)}
            className="inline-flex items-center gap-1.5 rounded-md border border-[#D8DCD6] bg-white px-3 py-1.5 text-xs font-medium text-[#111312] hover:bg-[#F6F7F5] disabled:opacity-40"
          >
            <Layers className="h-3.5 w-3.5 text-[#5A605C]" />
            Mine +3 Blocks
          </button>
          <button
            type="button"
            disabled={busy}
            onClick={() => onMineBlocks?.(11)}
            className="inline-flex items-center gap-1.5 rounded-md border border-[#D8DCD6] bg-white px-3 py-1.5 text-xs font-medium text-[#111312] hover:bg-[#F6F7F5] disabled:opacity-40"
          >
            <Layers className="h-3.5 w-3.5 text-[#5A605C]" />
            Mine +11 Blocks
          </button>
        </div>
      </div>

      {/* Create Proposal Form */}
      <form
        onSubmit={handleSubmit}
        className="rounded-lg border border-[#E4E6E1] bg-white p-5 space-y-4"
      >
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div className="flex items-center gap-2">
            <PlusCircle className="h-4 w-4 text-[#12664F]" />
            <h2 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
              Create Proposal
            </h2>
          </div>
          <span className="font-mono text-[11px] text-[#5A605C]">
            Proposer: {persona?.name} ({shortAddr(activeSignerAddress)})
          </span>
        </div>

        <div className="grid grid-cols-1 gap-3 md:grid-cols-12">
          <div className="md:col-span-3">
            <label className="block text-[10px] font-semibold uppercase tracking-wider text-[#5A605C] mb-1">
              IAM Action
            </label>
            <select
              value={actionType}
              onChange={(e) => setActionType(e.target.value)}
              className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
            >
              <option value="grant">grantRoleWithPolicy</option>
              <option value="revoke">revokeRoleWithReason</option>
            </select>
          </div>

          <div className="md:col-span-3">
            <label className="block text-[10px] font-semibold uppercase tracking-wider text-[#5A605C] mb-1">
              Target Role
            </label>
            <select
              value={roleId}
              onChange={(e) => setRoleId(e.target.value)}
              className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
            >
              {ROLES.filter((r) => r.id >= 2n).map((r) => (
                <option key={r.id.toString()} value={r.id.toString()}>
                  {r.name}
                </option>
              ))}
            </select>
          </div>

          <div className="md:col-span-6">
            <label className="block text-[10px] font-semibold uppercase tracking-wider text-[#5A605C] mb-1">
              Target Account Address
            </label>
            <input
              type="text"
              required
              value={account}
              onChange={(e) => setAccount(e.target.value)}
              placeholder="0x..."
              className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
            />
          </div>

          {actionType === "grant" && (
            <>
              <div className="md:col-span-3">
                <label className="block text-[10px] font-semibold uppercase tracking-wider text-[#5A605C] mb-1">
                  Valid Days (0 = No Expiry)
                </label>
                <input
                  type="number"
                  min="0"
                  value={validDays}
                  onChange={(e) => setValidDays(e.target.value)}
                  className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
                />
              </div>
              <div className="md:col-span-3">
                <label className="block text-[10px] font-semibold uppercase tracking-wider text-[#5A605C] mb-1">
                  Max Uses
                </label>
                <input
                  type="number"
                  min="1"
                  value={maxUses}
                  onChange={(e) => setMaxUses(e.target.value)}
                  className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
                />
              </div>
            </>
          )}

          <div className={actionType === "grant" ? "md:col-span-6" : "md:col-span-12"}>
            <label className="block text-[10px] font-semibold uppercase tracking-wider text-[#5A605C] mb-1">
              Description / Reason
            </label>
            <input
              type="text"
              value={description}
              onChange={(e) => setDescription(e.target.value)}
              placeholder="e.g. Grant SPENDER_ROLE to contractor for Q4"
              className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
            />
          </div>
        </div>

        <div className="flex justify-end">
          <button
            type="submit"
            disabled={busy}
            className="inline-flex items-center gap-1.5 rounded-md bg-[#111312] px-4 py-2 text-xs font-semibold text-white transition hover:bg-[#2A2E2C] disabled:opacity-40"
          >
            <Vote className="h-3.5 w-3.5" />
            {busy ? "Submitting..." : "Submit Proposal"}
          </button>
        </div>
      </form>

      {/* Proposals List */}
      <div className="rounded-lg border border-[#E4E6E1] bg-white overflow-hidden">
        <div className="border-b border-[#E4E6E1] bg-[#FAFBFA] px-5 py-3 flex items-center justify-between">
          <h2 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
            On-Chain Proposals ({proposals.length})
          </h2>
          <span className="font-mono text-[11px] text-[#5A605C]">
            Current Block: #{state.blockNumber}
          </span>
        </div>

        {proposals.length === 0 ? (
          <div className="p-8 text-center text-xs text-[#6A716C]">
            No proposals yet. Switch Active Signer to a Voter (&ge; 10,000 DAOG) and submit one above.
          </div>
        ) : (
          <div className="divide-y divide-[#ECEEE9]">
            {proposals.map((p) => {
              const stateLabel = PROPOSAL_STATES[p.stateIndex] || "Unknown";
              const badgeCls = STATE_BADGE[stateLabel] || "bg-[#F3F4F6] text-[#111312]";
              const quorumPct =
                gov.quorumVotes > 0 ? Math.min(100, (p.forVotes / gov.quorumVotes) * 100) : 0;

              return (
                <div key={p.id} className="p-5 space-y-3">
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <div className="flex items-center gap-2.5">
                      <span className="font-mono text-xs font-bold text-[#111312]">
                        Proposal #{p.id}
                      </span>
                      <span
                        className={`rounded border px-2 py-0.5 font-mono text-[10px] font-semibold ${badgeCls}`}
                      >
                        {stateLabel.toUpperCase()}
                      </span>
                      <span className="text-xs text-[#4A504C]">{p.description}</span>
                    </div>
                    <div className="font-mono text-[11px] text-[#6A716C]">
                      Proposer: {shortAddr(p.proposer)} · Blocks #{p.snapshotBlock} → #{p.endBlock}
                    </div>
                  </div>

                  {/* Vote Tally */}
                  <div className="grid grid-cols-1 gap-3 md:grid-cols-3 text-xs">
                    <div className="rounded border border-[#A7F3D0] bg-[#ECFDF5] px-3 py-2 flex justify-between">
                      <span className="font-semibold text-[#065F46]">For</span>
                      <span className="font-mono font-bold text-[#065F46]">
                        {p.forVotes.toLocaleString()} DAOG
                      </span>
                    </div>
                    <div className="rounded border border-[#FECACA] bg-[#FEF2F2] px-3 py-2 flex justify-between">
                      <span className="font-semibold text-[#991B1B]">Against</span>
                      <span className="font-mono font-bold text-[#991B1B]">
                        {p.againstVotes.toLocaleString()} DAOG
                      </span>
                    </div>
                    <div className="rounded border border-[#E4E6E1] bg-[#FAFBFA] px-3 py-2 flex justify-between">
                      <span className="font-semibold text-[#4A504C]">Abstain</span>
                      <span className="font-mono font-bold text-[#4A504C]">
                        {p.abstainVotes.toLocaleString()} DAOG
                      </span>
                    </div>
                  </div>

                  {/* Quorum progress */}
                  <div>
                    <div className="flex justify-between text-[11px] text-[#5A605C] mb-1">
                      <span>Quorum Progress ({gov.quorumVotes.toLocaleString()} DAOG required)</span>
                      <span className="font-mono">{quorumPct.toFixed(0)}%</span>
                    </div>
                    <div className="h-1.5 w-full overflow-hidden rounded-full bg-[#ECEEE9]">
                      <div className="h-full bg-[#12664F]" style={{ width: `${quorumPct}%` }} />
                    </div>
                  </div>

                  {/* Actions */}
                  <div className="flex flex-wrap items-center gap-2 pt-1">
                    {stateLabel === "Active" && (
                      <>
                        <button
                          type="button"
                          disabled={busy || p.currentSignerHasVoted}
                          onClick={() => onCastVote?.(p.id, 1)}
                          className="inline-flex items-center gap-1 rounded-md bg-[#12664F] px-3 py-1.5 text-xs font-semibold text-white hover:bg-[#0E523F] disabled:opacity-40"
                        >
                          <CheckCircle2 className="h-3.5 w-3.5" />
                          Vote For
                        </button>
                        <button
                          type="button"
                          disabled={busy || p.currentSignerHasVoted}
                          onClick={() => onCastVote?.(p.id, 0)}
                          className="inline-flex items-center gap-1 rounded-md bg-[#B91C1C] px-3 py-1.5 text-xs font-semibold text-white hover:bg-[#991B1B] disabled:opacity-40"
                        >
                          <XCircle className="h-3.5 w-3.5" />
                          Vote Against
                        </button>
                        <button
                          type="button"
                          disabled={busy || p.currentSignerHasVoted}
                          onClick={() => onCastVote?.(p.id, 2)}
                          className="inline-flex items-center gap-1 rounded-md border border-[#D8DCD6] bg-white px-3 py-1.5 text-xs font-semibold text-[#111312] hover:bg-[#F1F3EF] disabled:opacity-40"
                        >
                          <MinusCircle className="h-3.5 w-3.5" />
                          Abstain
                        </button>
                        {p.currentSignerHasVoted && (
                          <span className="text-[11px] font-medium text-[#12664F]">
                            (Current signer already voted)
                          </span>
                        )}
                      </>
                    )}

                    {stateLabel === "Succeeded" && (
                      <button
                        type="button"
                        disabled={busy}
                        onClick={() => onQueueProposal?.(p.id)}
                        className="inline-flex items-center gap-1.5 rounded-md bg-[#6B21A8] px-3 py-1.5 text-xs font-semibold text-white hover:bg-[#581C87] disabled:opacity-40"
                      >
                        <Clock className="h-3.5 w-3.5" />
                        Queue into Timelock (48h)
                      </button>
                    )}

                    {stateLabel === "Queued" && (
                      <button
                        type="button"
                        disabled={busy}
                        onClick={() => onExecuteProposal?.(p.id)}
                        className="inline-flex items-center gap-1.5 rounded-md bg-[#111312] px-3 py-1.5 text-xs font-semibold text-white hover:bg-[#2A2E2C] disabled:opacity-40"
                      >
                        <Play className="h-3.5 w-3.5" />
                        Execute Proposal
                      </button>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}
