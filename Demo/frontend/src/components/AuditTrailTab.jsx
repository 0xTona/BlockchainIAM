import React, { useState, useMemo } from "react";
import { Search, ShieldCheck, AlertTriangle } from "lucide-react";
import { reconstructPermissionsAtBlock } from "../lib/auditIndexer.js";
import { lookupReason, verifyReasonCommitment } from "../lib/reasonStore.js";
import { shortAddr } from "../lib/contracts.js";

export default function AuditTrailTab({ audit }) {
  const [filterKind, setFilterKind] = useState("ALL");
  const [searchQuery, setSearchQuery] = useState("");
  const [targetBlock, setTargetBlock] = useState(audit.latestBlock || 0);

  const [verifyHash, setVerifyHash] = useState("");
  const [verifySalt, setVerifySalt] = useState("");
  const [verifyPlaintext, setVerifyPlaintext] = useState("");

  const maxBlock = Math.max(audit.latestBlock || 1, 1);
  const effectiveBlock = Math.min(targetBlock || maxBlock, maxBlock);

  const reconstructed = useMemo(
    () => reconstructPermissionsAtBlock(audit.events, effectiveBlock),
    [audit.events, effectiveBlock]
  );

  const filteredEvents = useMemo(() => {
    return [...audit.events]
      .reverse()
      .filter((ev) => {
        if (filterKind !== "ALL" && ev.kind !== filterKind) return false;
        if (searchQuery.trim()) {
          const q = searchQuery.toLowerCase();
          return (
            ev.title.toLowerCase().includes(q) ||
            (ev.roleName || "").toLowerCase().includes(q) ||
            (ev.subject || "").toLowerCase().includes(q) ||
            (ev.actor || "").toLowerCase().includes(q) ||
            (ev.reasonHash || "").toLowerCase().includes(q)
          );
        }
        return true;
      });
  }, [audit.events, filterKind, searchQuery]);

  const verifyResult = useMemo(() => {
    if (!verifyHash || !verifySalt || !verifyPlaintext) return null;
    try {
      return verifyReasonCommitment(verifyHash, verifySalt, verifyPlaintext);
    } catch {
      return { valid: false, computed: "Invalid hash format" };
    }
  }, [verifyHash, verifySalt, verifyPlaintext]);

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-end justify-between gap-4 border-b border-[#E4E6E1] pb-4">
        <div>
          <h1 className="text-xl font-bold tracking-tight text-[#111312]">
            Immutable Audit Ledger & Time-Travel
          </h1>
          <p className="mt-0.5 text-xs text-[#5A605C]">
            Event-indexed permission history · Point-in-Time reconstruction · Zero-PII salted hash verification
          </p>
        </div>
      </div>

      {/* Time-Travel Reconstructor */}
      <div className="rounded-lg border border-[#E4E6E1] bg-white p-5">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
              Point-in-Time Permission Reconstruction
            </h2>
            <p className="mt-0.5 text-xs text-[#5A605C]">
              Slide to any historical block to replay exact active/suspended role states
            </p>
          </div>
          <span className="rounded border border-[#E4E6E1] bg-[#FAFBFA] px-3 py-1 font-mono text-xs font-semibold text-[#111312] tabular-nums">
            Block #{effectiveBlock} / #{maxBlock}
          </span>
        </div>

        <div className="mt-4">
          <input
            type="range"
            min={0}
            max={maxBlock}
            value={effectiveBlock}
            onChange={(e) => setTargetBlock(Number(e.target.value))}
            className="w-full accent-[#12664F]"
          />
          <div className="mt-1 flex justify-between font-mono text-[10px] text-[#6A716C]">
            <span>Block #0</span>
            <span>Head #{maxBlock}</span>
          </div>
        </div>

        <div className="mt-4 grid grid-cols-1 gap-2.5 sm:grid-cols-2 lg:grid-cols-3">
          {reconstructed.length === 0 ? (
            <div className="col-span-full rounded border border-dashed border-[#D8DCD6] p-4 text-center text-xs text-[#6A716C]">
              No active grants at Block #{effectiveBlock}
            </div>
          ) : (
            reconstructed.map((r) => (
              <div
                key={`${r.roleId}-${r.subject}`}
                className="flex items-center justify-between rounded border border-[#ECEEE9] bg-[#FAFBFA] px-3 py-2"
              >
                <div>
                  <div className="font-mono text-[11px] font-semibold text-[#111312]">
                    {r.roleName}
                  </div>
                  <div className="font-mono text-[11px] text-[#6A716C]">
                    {shortAddr(r.subject)}
                  </div>
                </div>
                <span
                  className={`font-mono text-[10px] font-semibold ${
                    r.status === "ACTIVE"
                      ? "text-[#12664F]"
                      : r.status === "SUSPENDED"
                      ? "text-[#B45309]"
                      : "text-[#B91C1C]"
                  }`}
                >
                  {r.status}
                </span>
              </div>
            ))
          )}
        </div>
      </div>

      {/* Ledger + Verifier */}
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-12">
        <div className="rounded-lg border border-[#E4E6E1] bg-white lg:col-span-8 overflow-hidden">
          <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[#E4E6E1] bg-[#FAFBFA] px-5 py-3">
            <span className="text-xs font-bold uppercase tracking-wider text-[#111312]">
              Event Stream ({filteredEvents.length})
            </span>
            <div className="flex items-center gap-2">
              <div className="relative">
                <Search className="pointer-events-none absolute left-2.5 top-2 h-3.5 w-3.5 text-[#8C938E]" />
                <input
                  type="text"
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  placeholder="Search address / hash..."
                  className="rounded-md border border-[#D8DCD6] bg-white py-1 pl-8 pr-2.5 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
                />
              </div>
              <select
                value={filterKind}
                onChange={(e) => setFilterKind(e.target.value)}
                className="rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              >
                <option value="ALL">All</option>
                <option value="GRANT">Grants</option>
                <option value="REVOKE">Revokes</option>
                <option value="EPOCH">Epochs</option>
                <option value="DISBURSE">Disbursements</option>
                <option value="FREEZE">Freezes</option>
              </select>
            </div>
          </div>

          <div className="max-h-[460px] divide-y divide-[#ECEEE9] overflow-y-auto">
            {filteredEvents.map((ev) => {
              const offchain = lookupReason(ev.reasonHash);
              return (
                <div key={ev.id} className="px-5 py-3 text-xs hover:bg-[#FAFBFA]">
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <div className="flex items-center gap-2">
                      <span className="font-mono text-[10px] text-[#6A716C]">
                        #{ev.blockNumber}
                      </span>
                      <span
                        className={`font-semibold ${
                          ev.severity === "critical"
                            ? "text-[#B91C1C]"
                            : ev.severity === "warning"
                            ? "text-[#B45309]"
                            : ev.severity === "success"
                            ? "text-[#12664F]"
                            : "text-[#111312]"
                        }`}
                      >
                        {ev.title}
                      </span>
                      <span className="rounded bg-[#F1F3EF] px-1.5 py-0.5 font-mono text-[10px] text-[#4A504C]">
                        {ev.roleName}
                      </span>
                    </div>
                    <span className="font-mono text-[11px] text-[#6A716C]">
                      actor {shortAddr(ev.actor)}
                    </span>
                  </div>

                  <div className="mt-1 flex flex-wrap items-center justify-between gap-2 text-[11px] text-[#5A605C]">
                    <span>
                      {ev.subject ? `subject ${shortAddr(ev.subject)} · ` : ""}
                      {ev.detail}
                    </span>
                    {ev.reasonHash && (
                      <button
                        type="button"
                        onClick={() => {
                          setVerifyHash(ev.reasonHash);
                          if (offchain) {
                            setVerifySalt(offchain.salt);
                            setVerifyPlaintext(offchain.plaintext);
                          }
                        }}
                        className="font-mono text-[10px] text-[#12664F] hover:underline"
                      >
                        {ev.reasonHash.slice(0, 14)}...
                      </button>
                    )}
                  </div>

                  {offchain && (
                    <div className="mt-1.5 flex items-center gap-1.5 rounded bg-[#ECFDF5] border border-[#A7F3D0] px-2.5 py-1 font-mono text-[10px] text-[#065F46]">
                      <ShieldCheck className="h-3 w-3 shrink-0" />
                      <span className="truncate">VERIFIED: {offchain.plaintext}</span>
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        </div>

        {/* Commitment Verifier */}
        <div className="rounded-lg border border-[#E4E6E1] bg-white p-5 space-y-3.5 lg:col-span-4">
          <div className="border-b border-[#ECEEE9] pb-3">
            <h3 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
              Salted Hash Verifier
            </h3>
            <p className="mt-1 text-[11px] text-[#5A605C]">
              Verify off-chain JSON against on-chain{" "}
              <code className="font-mono text-[#111312]">keccak256(salt || json)</code>
            </p>
          </div>

          <div>
            <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">
              On-Chain reasonHash
            </label>
            <input
              type="text"
              value={verifyHash}
              onChange={(e) => setVerifyHash(e.target.value)}
              placeholder="0x..."
              className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
            />
          </div>

          <div>
            <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">Salt</label>
            <input
              type="text"
              value={verifySalt}
              onChange={(e) => setVerifySalt(e.target.value)}
              placeholder="salt-..."
              className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
            />
          </div>

          <div>
            <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">
              Plaintext JSON
            </label>
            <textarea
              rows={3}
              value={verifyPlaintext}
              onChange={(e) => setVerifyPlaintext(e.target.value)}
              placeholder='{"invoiceId":"INV-2026-001"}'
              className="w-full rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
            />
          </div>

          {verifyResult && (
            <div
              className={`rounded-md border p-2.5 text-xs font-medium ${
                verifyResult.valid
                  ? "border-[#A7F3D0] bg-[#ECFDF5] text-[#065F46]"
                  : "border-[#FECACA] bg-[#FEF2F2] text-[#991B1B]"
              }`}
            >
              {verifyResult.valid ? (
                <div className="flex items-center gap-1.5">
                  <ShieldCheck className="h-4 w-4 shrink-0" />
                  <span>Commitment verified.</span>
                </div>
              ) : (
                <div className="flex items-center gap-1.5">
                  <AlertTriangle className="h-4 w-4 shrink-0" />
                  <span>Hash mismatch.</span>
                </div>
              )}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
