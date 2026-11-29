import React, { useState } from "react";
import { ROLES, GRANT_STATUS_MAP, shortAddr } from "../lib/contracts.js";
import { saveReasonCommitment } from "../lib/reasonStore.js";

export default function IamConsoleTab({
  state,
  deployed,
  persona,
  activeSignerAddress,
  onGrantRole,
  onRevokeRole,
  onRenounceRole,
  onSuspendRole,
  onUnsuspendRole,
  onBumpEpoch,
  onBreakGlass,
  busy,
}) {
  const [grantForm, setGrantForm] = useState({
    roleId: "3",
    account: deployed.spenderAlice || "",
    ttlDays: "30",
    quota: "10",
    reason: "Q4 Treasury Spender authorization",
  });

  const [actionForm, setActionForm] = useState({
    roleId: "3",
    account: deployed.spenderAlice || "",
    reason: "SOC anomaly review / incident response",
  });

  const handleGrant = async (e) => {
    e.preventDefault();
    const salt = `salt-grant-${Date.now()}`;
    const { hash } = saveReasonCommitment(salt, {
      action: "GRANT_ROLE",
      signer: activeSignerAddress,
      roleId: grantForm.roleId,
      account: grantForm.account,
      note: grantForm.reason,
    });
    const quota = Number(grantForm.quota) > 0 ? Number(grantForm.quota) : 4294967295;
    await onGrantRole(
      BigInt(grantForm.roleId),
      grantForm.account,
      0,
      Number(grantForm.ttlDays),
      quota,
      hash
    );
  };

  const handleBreakGlass = async () => {
    const salt = `salt-bg-${Date.now()}`;
    const { hash } = saveReasonCommitment(salt, {
      action: "BREAK_GLASS",
      signer: activeSignerAddress,
      roleId: grantForm.roleId,
      account: grantForm.account,
      note: `EMERGENCY: ${grantForm.reason}`,
    });
    // DAOAccessManager MAX_BREAK_GLASS_DURATION = 1 hour (3600s), usesRemaining = 1
    await onBreakGlass(BigInt(grantForm.roleId), grantForm.account, 3600, hash);
  };

  const makeReasonHash = (actionName, targetAddr) => {
    const salt = `salt-${actionName.toLowerCase()}-${Date.now()}`;
    const { hash } = saveReasonCommitment(salt, {
      action: actionName,
      signer: activeSignerAddress,
      roleId: actionForm.roleId,
      account: targetAddr ?? actionForm.account,
      note: actionForm.reason,
    });
    return hash;
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-end justify-between gap-4 border-b border-[#E4E6E1] pb-4">
        <div>
          <h1 className="text-xl font-bold tracking-tight text-[#111312]">
            Identity, Access Policy & Revocation
          </h1>
          <p className="mt-0.5 text-xs text-[#5A605C]">
            1-slot packed RoleGrantExt (TTL, Quota, Epoch) · All calls signed strictly by Active Signer
          </p>
        </div>
        <span className="rounded border border-[#E4E6E1] bg-white px-2.5 py-1 font-mono text-[11px] text-[#4A504C]">
          SoD: GUARDIAN ⊥ SPENDER / MANAGER
        </span>
      </div>

      {/* Role Matrix Table */}
      <div className="rounded-lg border border-[#E4E6E1] bg-white overflow-hidden">
        <div className="border-b border-[#E4E6E1] bg-[#FAFBFA] px-5 py-3 flex items-center justify-between">
          <span className="text-xs font-bold uppercase tracking-wider text-[#111312]">
            Active Role Ledger
          </span>
          <span className="font-mono text-[11px] text-[#5A605C]">DAOAccessManager</span>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead>
              <tr className="border-b border-[#ECEEE9] text-[10px] font-semibold uppercase tracking-wider text-[#6A716C]">
                <th className="py-3 pl-5 pr-4">Role</th>
                <th className="py-3 pr-4">Subject</th>
                <th className="py-3 pr-4">Effective Access</th>
                <th className="py-3 pr-4">Slot Status</th>
                <th className="py-3 pr-4">Epoch (Grant / Cur)</th>
                <th className="py-3 pr-4">Quota</th>
                <th className="py-3 pr-5">Valid Until</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#ECEEE9]">
              {(state.roleMatrix || []).map((row) => {
                const statusLabel = GRANT_STATUS_MAP[row.status] || "NONE";
                const isBreakGlass = Boolean((row.flags || 0) & 1);
                return (
                  <tr key={`${row.roleId}-${row.account}`} className="hover:bg-[#FAFBFA]">
                    <td className="py-3 pl-5 pr-4 font-mono font-semibold text-[#111312]">
                      <span>{row.roleName}</span>
                      {isBreakGlass && (
                        <span className="ml-1.5 rounded bg-[#FEF2F2] px-1.5 py-0.5 text-[9px] font-semibold text-[#991B1B] border border-[#FECACA]">
                          BGAC
                        </span>
                      )}
                    </td>
                    <td className="py-3 pr-4">
                      <div className="font-medium text-[#111312]">{row.label}</div>
                      <div className="font-mono text-[11px] text-[#6A716C]">
                        {shortAddr(row.account)}
                      </div>
                    </td>
                    <td className="py-3 pr-4">
                      {row.hasRole ? (
                        <span className="inline-flex items-center gap-1.5 rounded-full bg-[#ECFDF5] px-2.5 py-0.5 font-mono text-[11px] font-medium text-[#065F46] border border-[#A7F3D0]">
                          <span className="h-1.5 w-1.5 rounded-full bg-[#12664F]" />
                          ACTIVE
                        </span>
                      ) : statusLabel === "SUSPENDED" ? (
                        <span className="inline-flex items-center gap-1.5 rounded-full bg-[#FFFBEB] px-2.5 py-0.5 font-mono text-[11px] font-medium text-[#B45309] border border-[#FDE68A]">
                          <span className="h-1.5 w-1.5 rounded-full bg-[#D97706]" />
                          SUSPENDED
                        </span>
                      ) : (
                        <span className="inline-flex items-center gap-1.5 rounded-full bg-[#FEF2F2] px-2.5 py-0.5 font-mono text-[11px] font-medium text-[#991B1B] border border-[#FECACA]">
                          <span className="h-1.5 w-1.5 rounded-full bg-[#B91C1C]" />
                          INACTIVE
                        </span>
                      )}
                    </td>
                    <td className="py-3 pr-4 font-mono text-[#4A504C]">{statusLabel}</td>
                    <td className="py-3 pr-4 font-mono tabular-nums">
                      <span
                        className={
                          row.grantEpoch < row.currentEpoch
                            ? "text-[#B91C1C] font-semibold"
                            : "text-[#111312]"
                        }
                      >
                        v{row.grantEpoch}
                      </span>
                      <span className="text-[#8C938E]"> / v{row.currentEpoch}</span>
                    </td>
                    <td className="py-3 pr-4 font-mono tabular-nums text-[#111312]">
                      {row.usesRemaining >= 4294967295 ? "Unlimited" : row.usesRemaining}
                    </td>
                    <td className="py-3 pr-5 font-mono text-[#5A605C]">
                      {row.validUntil === 0
                        ? "No Expiry"
                        : new Date(row.validUntil * 1000).toLocaleString()}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </div>

      {/* Forms */}
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-2">
        {/* Grant Form */}
        <form
          onSubmit={handleGrant}
          className="rounded-lg border border-[#E4E6E1] bg-white p-5 space-y-4"
        >
          <div className="flex items-center justify-between border-b border-[#ECEEE9] pb-3">
            <div>
              <h3 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
                Grant Role Policy
              </h3>
              <p className="mt-0.5 font-mono text-[10px] text-[#6A716C]">
                Policy: ADMIN_ROLE / RoleAdmin
              </p>
            </div>
            <span className="rounded bg-[#F6F7F5] border border-[#E4E6E1] px-2 py-0.5 font-mono text-[10px] text-[#111312]">
              Signer: {persona.name}
            </span>
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">Role</label>
              <select
                value={grantForm.roleId}
                onChange={(e) => setGrantForm({ ...grantForm, roleId: e.target.value })}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              >
                {ROLES.filter((r) => r.id !== 0n).map((r) => (
                  <option key={r.id.toString()} value={r.id.toString()}>
                    {r.name}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <div className="mb-1 flex items-center justify-between">
                <label className="text-[11px] font-medium text-[#5A605C]">Subject Address</label>
                {activeSignerAddress && (
                  <button
                    type="button"
                    onClick={() => setGrantForm({ ...grantForm, account: activeSignerAddress })}
                    className="font-mono text-[10px] text-[#12664F] hover:underline"
                  >
                    Use Signer
                  </button>
                )}
              </div>
              <input
                type="text"
                value={grantForm.account}
                onChange={(e) => setGrantForm({ ...grantForm, account: e.target.value })}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
                required
              />
            </div>
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">
                TTL (Days · 0 = None)
              </label>
              <input
                type="number"
                min="0"
                value={grantForm.ttlDays}
                onChange={(e) => setGrantForm({ ...grantForm, ttlDays: e.target.value })}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              />
            </div>
            <div>
              <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">
                Quota (Uses · 0 = Unlimited)
              </label>
              <input
                type="number"
                min="0"
                value={grantForm.quota}
                onChange={(e) => setGrantForm({ ...grantForm, quota: e.target.value })}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              />
            </div>
          </div>

          <div>
            <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">
              Audit Justification (Salted keccak256 commitment)
            </label>
            <input
              type="text"
              value={grantForm.reason}
              onChange={(e) => setGrantForm({ ...grantForm, reason: e.target.value })}
              className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              required
            />
          </div>

          <div className="flex flex-wrap gap-2 pt-1">
            <button
              type="submit"
              disabled={busy}
              className="rounded-md bg-[#111312] px-4 py-2 text-xs font-semibold text-white transition hover:bg-[#2A2E2C] disabled:opacity-40"
            >
              Grant Role
            </button>
            <button
              type="button"
              disabled={busy}
              onClick={handleBreakGlass}
              className="rounded-md border border-[#FECACA] bg-[#FEF2F2] px-3.5 py-2 text-xs font-semibold text-[#991B1B] transition hover:bg-[#FEE2E2] disabled:opacity-40"
            >
              Break-Glass (1h / 1 use)
            </button>
          </div>
        </form>

        {/* Revocation Form */}
        <div className="rounded-lg border border-[#E4E6E1] bg-white p-5 space-y-4">
          <div className="flex items-center justify-between border-b border-[#ECEEE9] pb-3">
            <div>
              <h3 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
                Revocation & Incident Response
              </h3>
              <p className="mt-0.5 font-mono text-[10px] text-[#6A716C]">
                Suspend/Revoke/Epoch: Admin or Guardian · Unsuspend: Admin · Renounce: Self
              </p>
            </div>
            <span className="rounded bg-[#F6F7F5] border border-[#E4E6E1] px-2 py-0.5 font-mono text-[10px] text-[#111312]">
              Signer: {persona.name}
            </span>
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">Role</label>
              <select
                value={actionForm.roleId}
                onChange={(e) => setActionForm({ ...actionForm, roleId: e.target.value })}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              >
                {ROLES.map((r) => (
                  <option key={r.id.toString()} value={r.id.toString()}>
                    {r.name}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <div className="mb-1 flex items-center justify-between">
                <label className="text-[11px] font-medium text-[#5A605C]">Subject Address</label>
                {activeSignerAddress && (
                  <button
                    type="button"
                    onClick={() => setActionForm({ ...actionForm, account: activeSignerAddress })}
                    className="font-mono text-[10px] text-[#12664F] hover:underline"
                  >
                    Use Signer
                  </button>
                )}
              </div>
              <input
                type="text"
                value={actionForm.account}
                onChange={(e) => setActionForm({ ...actionForm, account: e.target.value })}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              />
            </div>
          </div>

          <div>
            <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">
              Incident Ticket / Reason
            </label>
            <input
              type="text"
              value={actionForm.reason}
              onChange={(e) => setActionForm({ ...actionForm, reason: e.target.value })}
              className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
            />
          </div>

          <div className="grid grid-cols-2 gap-2.5 pt-1">
            <button
              type="button"
              disabled={busy}
              onClick={() =>
                onSuspendRole(
                  BigInt(actionForm.roleId),
                  actionForm.account,
                  makeReasonHash("SUSPEND")
                )
              }
              className="rounded-md border border-[#FDE68A] bg-[#FFFBEB] px-3 py-2 text-xs font-semibold text-[#B45309] transition hover:bg-[#FEF3C7] disabled:opacity-40"
            >
              Suspend Role
            </button>

            <button
              type="button"
              disabled={busy}
              onClick={() =>
                onUnsuspendRole(
                  BigInt(actionForm.roleId),
                  actionForm.account,
                  makeReasonHash("UNSUSPEND")
                )
              }
              className="rounded-md border border-[#A7F3D0] bg-[#ECFDF5] px-3 py-2 text-xs font-semibold text-[#065F46] transition hover:bg-[#D1FAE5] disabled:opacity-40"
            >
              Unsuspend Role
            </button>

            <button
              type="button"
              disabled={busy}
              onClick={() =>
                onRevokeRole(
                  BigInt(actionForm.roleId),
                  actionForm.account,
                  makeReasonHash("REVOKE")
                )
              }
              className="rounded-md border border-[#D8DCD6] bg-white px-3 py-2 text-xs font-semibold text-[#111312] transition hover:bg-[#F6F7F5] disabled:opacity-40"
            >
              Explicit Revoke
            </button>

            <button
              type="button"
              disabled={busy}
              onClick={() =>
                onRenounceRole(
                  BigInt(actionForm.roleId),
                  actionForm.account,
                  makeReasonHash("RENOUNCE")
                )
              }
              className="rounded-md border border-[#D8DCD6] bg-white px-3 py-2 text-xs font-semibold text-[#4A504C] transition hover:bg-[#F6F7F5] disabled:opacity-40"
            >
              Self-Renounce Role
            </button>

            <button
              type="button"
              disabled={busy}
              onClick={() =>
                onBumpEpoch(BigInt(actionForm.roleId), makeReasonHash("EPOCH_BUMP"))
              }
              className="col-span-2 rounded-md bg-[#B91C1C] px-3 py-2 text-xs font-semibold text-white transition hover:bg-[#991B1B] disabled:opacity-40"
            >
              O(1) Mass Epoch Bump
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
