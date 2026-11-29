import React, { useState } from "react";
import { saveReasonCommitment } from "../lib/reasonStore.js";
import { shortAddr } from "../lib/contracts.js";

export default function TreasuryTab({
  state,
  deployed,
  onDisburseEth,
  onDisburseUsdc,
  onToggleWhitelist,
  onToggleFreeze,
  busy,
}) {
  const [asset, setAsset] = useState("ETH");
  const [recipient, setRecipient] = useState(deployed.vendor || "");
  const [amount, setAmount] = useState("1.5");
  const [invoiceId, setInvoiceId] = useState("INV-2026-042");
  const [purpose, setPurpose] = useState("Smart Contract Security Audit Retainer");
  const [wlAddr, setWlAddr] = useState(deployed.vendor || "");

  const ethAllow = state.ethAllowance || { maxPerPeriod: 0, spentInPeriod: 0, maxSingleTx: 0 };
  const usdcAllow = state.usdcAllowance || { maxPerPeriod: 0, spentInPeriod: 0, maxSingleTx: 0 };

  const ethPct =
    ethAllow.maxPerPeriod > 0
      ? Math.min(100, (ethAllow.spentInPeriod / ethAllow.maxPerPeriod) * 100)
      : 0;
  const usdcPct =
    usdcAllow.maxPerPeriod > 0
      ? Math.min(100, (usdcAllow.spentInPeriod / usdcAllow.maxPerPeriod) * 100)
      : 0;

  const handleDisburse = async (e) => {
    e.preventDefault();
    const salt = `salt-disb-${Date.now()}`;
    const { hash } = saveReasonCommitment(salt, {
      invoiceId,
      asset,
      amount,
      recipient,
      purpose,
    });
    if (asset === "ETH") {
      await onDisburseEth(recipient, amount, hash);
    } else {
      await onDisburseUsdc(recipient, amount, hash);
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-end justify-between gap-4 border-b border-[#E4E6E1] pb-4">
        <div>
          <h1 className="text-xl font-bold tracking-tight text-[#111312]">
            Treasury Disbursements & Guard Controls
          </h1>
          <p className="mt-0.5 text-xs text-[#5A605C]">
            PeriodicAllowance enforcement · Whitelisted recipients · Atomic Safe v1.5 module execution
          </p>
        </div>
      </div>

      {/* Allowance Meters */}
      <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
        <div className="rounded-lg border border-[#E4E6E1] bg-white p-5">
          <div className="flex items-center justify-between text-xs">
            <span className="font-semibold uppercase tracking-wider text-[#5A605C]">
              ETH 7-Day Allowance
            </span>
            <span className="font-mono text-[11px] text-[#6A716C]">
              Max/Tx: {ethAllow.maxSingleTx} ETH
            </span>
          </div>
          <div className="mt-2.5 flex items-baseline justify-between">
            <span className="font-mono text-lg font-bold text-[#111312] tabular-nums">
              {ethAllow.spentInPeriod.toFixed(2)} / {ethAllow.maxPerPeriod.toFixed(2)} ETH
            </span>
            <span className="font-mono text-xs text-[#12664F]">{ethPct.toFixed(1)}%</span>
          </div>
          <div className="mt-2 h-1.5 w-full overflow-hidden rounded-full bg-[#ECEEE9]">
            <div className="h-full bg-[#12664F]" style={{ width: `${ethPct}%` }} />
          </div>
        </div>

        <div className="rounded-lg border border-[#E4E6E1] bg-white p-5">
          <div className="flex items-center justify-between text-xs">
            <span className="font-semibold uppercase tracking-wider text-[#5A605C]">
              USDC 7-Day Allowance
            </span>
            <span className="font-mono text-[11px] text-[#6A716C]">
              Max/Tx: {usdcAllow.maxSingleTx.toLocaleString()} USDC
            </span>
          </div>
          <div className="mt-2.5 flex items-baseline justify-between">
            <span className="font-mono text-lg font-bold text-[#111312] tabular-nums">
              {usdcAllow.spentInPeriod.toLocaleString()} / {usdcAllow.maxPerPeriod.toLocaleString()}{" "}
              USDC
            </span>
            <span className="font-mono text-xs text-[#111312]">{usdcPct.toFixed(1)}%</span>
          </div>
          <div className="mt-2 h-1.5 w-full overflow-hidden rounded-full bg-[#ECEEE9]">
            <div className="h-full bg-[#111312]" style={{ width: `${usdcPct}%` }} />
          </div>
        </div>
      </div>

      {/* Disbursement + Controls */}
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-12">
        <form
          onSubmit={handleDisburse}
          className="rounded-lg border border-[#E4E6E1] bg-white p-5 space-y-4 lg:col-span-7"
        >
          <div className="flex items-center justify-between border-b border-[#ECEEE9] pb-3">
            <h3 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
              Initiate Transfer
            </h3>
            <span className="font-mono text-[10px] text-[#12664F]">SPENDER_ROLE</span>
          </div>

          <div className="grid grid-cols-3 gap-3">
            <div>
              <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">Asset</label>
              <select
                value={asset}
                onChange={(e) => {
                  setAsset(e.target.value);
                  setAmount(e.target.value === "ETH" ? "1.5" : "5000");
                }}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              >
                <option value="ETH">Native ETH</option>
                <option value="USDC">USDC</option>
              </select>
            </div>
            <div className="col-span-2">
              <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">
                Amount ({asset})
              </label>
              <input
                type="number"
                step="any"
                min="0"
                value={amount}
                onChange={(e) => setAmount(e.target.value)}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
                required
              />
            </div>
          </div>

          <div>
            <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">
              Whitelisted Recipient
            </label>
            <input
              type="text"
              value={recipient}
              onChange={(e) => setRecipient(e.target.value)}
              className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              required
            />
          </div>

          <div className="grid grid-cols-3 gap-3">
            <div>
              <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">
                Invoice Ref
              </label>
              <input
                type="text"
                value={invoiceId}
                onChange={(e) => setInvoiceId(e.target.value)}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
                required
              />
            </div>
            <div className="col-span-2">
              <label className="mb-1 block text-[11px] font-medium text-[#5A605C]">
                Purpose (Hashed off-chain)
              </label>
              <input
                type="text"
                value={purpose}
                onChange={(e) => setPurpose(e.target.value)}
                className="w-full rounded-md border border-[#D8DCD6] bg-white px-3 py-2 text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
                required
              />
            </div>
          </div>

          <button
            type="submit"
            disabled={busy}
            className="rounded-md bg-[#12664F] px-4 py-2.5 text-xs font-semibold text-white transition hover:bg-[#0D4D3B] disabled:opacity-40"
          >
            Execute Disbursement ({amount} {asset})
          </button>
        </form>

        {/* Right Controls */}
        <div className="space-y-6 lg:col-span-5">
          {/* Freeze */}
          <div className="rounded-lg border border-[#E4E6E1] bg-white p-5">
            <div className="flex items-center justify-between">
              <h3 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
                Emergency Circuit Breaker
              </h3>
              <span
                className={`font-mono text-[10px] font-semibold uppercase ${
                  state.emergencyFrozen ? "text-[#B91C1C]" : "text-[#12664F]"
                }`}
              >
                {state.emergencyFrozen ? "Frozen" : "Normal"}
              </span>
            </div>
            <p className="mt-2 text-xs text-[#5A605C]">
              Guardian Council can halt all Safe module disbursements immediately. Unfreezing
              requires Safe 3-of-5 Multi-sig.
            </p>
            <button
              type="button"
              disabled={busy}
              onClick={() => {
                const salt = `salt-freeze-${Date.now()}`;
                const { hash } = saveReasonCommitment(salt, {
                  action: state.emergencyFrozen ? "UNFREEZE" : "EMERGENCY_FREEZE",
                  ts: Date.now(),
                });
                onToggleFreeze(!state.emergencyFrozen, hash);
              }}
              className={`mt-4 w-full rounded-md px-4 py-2 text-xs font-semibold transition disabled:opacity-40 ${
                state.emergencyFrozen
                  ? "bg-[#12664F] text-white hover:bg-[#0D4D3B]"
                  : "bg-[#B91C1C] text-white hover:bg-[#991B1B]"
              }`}
            >
              {state.emergencyFrozen
                ? "Lift Emergency Freeze (Safe 3-of-5)"
                : "Activate Emergency Freeze (Guardian)"}
            </button>
          </div>

          {/* Whitelist */}
          <div className="rounded-lg border border-[#E4E6E1] bg-white p-5">
            <h3 className="text-xs font-bold uppercase tracking-wider text-[#111312]">
              Recipient Whitelist
            </h3>
            <div className="mt-3 flex items-center justify-between rounded border border-[#ECEEE9] bg-[#FAFBFA] px-3 py-2 text-xs">
              <span className="font-mono text-[#111312]">
                Vendor ({shortAddr(deployed.vendor)})
              </span>
              <span
                className={`font-mono text-[11px] font-semibold ${
                  state.vendorWhitelisted ? "text-[#12664F]" : "text-[#B91C1C]"
                }`}
              >
                {state.vendorWhitelisted ? "ALLOWED" : "BLOCKED"}
              </span>
            </div>
            <div className="mt-3 flex gap-2">
              <input
                type="text"
                value={wlAddr}
                onChange={(e) => setWlAddr(e.target.value)}
                placeholder="0x..."
                className="flex-1 rounded-md border border-[#D8DCD6] bg-white px-2.5 py-1.5 font-mono text-xs text-[#111312] focus:border-[#12664F] focus:outline-none"
              />
              <button
                type="button"
                disabled={busy}
                onClick={() => onToggleWhitelist(wlAddr, true)}
                className="rounded-md bg-[#111312] px-3 py-1.5 text-xs font-semibold text-white hover:bg-[#2A2E2C] disabled:opacity-40"
              >
                Allow
              </button>
              <button
                type="button"
                disabled={busy}
                onClick={() => onToggleWhitelist(wlAddr, false)}
                className="rounded-md border border-[#D8DCD6] bg-white px-3 py-1.5 text-xs font-semibold text-[#111312] hover:bg-[#F6F7F5] disabled:opacity-40"
              >
                Remove
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
