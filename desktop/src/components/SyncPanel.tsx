// src/components/SyncPanel.tsx
// LAN sync: admin device pairs new devices (QR code) and reviews pending
// changes those devices propose, approving (signs + pushes back) or
// rejecting them. The admin never sees decrypted entry content in the
// approval queue, by design: approval is "do I trust this device to
// make this change," not "do I approve of this specific content." See
// sync/queue_item.rs for why.
//
// PREVIOUSLY scoped to QR *display* only (admin side of pairing).
// desktop's realistic role in this feature was reasoned to be admin,
// with the joining side left to a phone (Flutter, which already has
// mobile_scanner). Reversed on explicit request: ScanToJoinCard below
// lets this device join AS A MEMBER too, via the browser's own camera
// access (getUserMedia) and jsQR for decoding. No native scanning
// library needed, since a Tauri webview is still a browser underneath.
// Every backend command this panel calls was built and reviewed this
// session (see TODO.md items 15/20/21/24/35) but none of it has ever
// run against a real second device.

import { useState, useEffect, useRef } from "react";
import QRCode from "react-qr-code";
import { format } from "date-fns";
import type { Locale } from "date-fns";
import { faIR as faLocale, de as deLocale } from "date-fns/locale";
import {
  IconAlertTriangle,
  IconCamera,
  IconCheck,
  IconClock,
  IconQrcode,
  IconRefreshCw,
  IconTrash2,
  IconX,
} from "../lib/icons";
import jsQR from "jsqr";
import type { QueueItem } from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";

const OPERATION_LABEL: Record<QueueItem["operation"], string> = {
  create: "New entry",
  update: "Entry update",
  delete: "Entry deletion",
};

const TIER_LABEL: Record<string, string> = {
  low: "Low",
  mid: "Mid",
  high: "High",
};

const OFFER_LIFETIME_MS = 5 * 60 * 1000; // matches PairingOffer::create's hardcoded 5 minutes in main.rs

export default function SyncPanel() {
  const { t } = useI18n();
  const [isAdmin, setIsAdmin] = useState<boolean | null>(null);
  const [queue, setQueue] = useState<QueueItem[]>([]);
  const [devices, setDevices] = useState<api.DiscoveredDeviceInfo[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [started, setStarted] = useState(false);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      if (!started) {
        await api.syncStart("This device");
        setStarted(true);
      }
      const admin = await api.syncIsAdminOnThisDevice();
      setIsAdmin(admin);
      if (admin) {
        const [items, discovered] = await Promise.all([
          api.syncPendingQueue(),
          api.syncDiscoveredDevices(),
        ]);
        setQueue(items);
        setDevices(discovered);
      }
    } catch (e: any) {
      setError(String(e));
    }
    setLoading(false);
  };

  useEffect(() => {
    load();
  }, []); // eslint-disable-line react-hooks/exhaustive-deps

  if (loading) {
    return (
      <div className="flex justify-center py-8">
        <span className="w-5 h-5 border-2 border-vault-muted border-t-vault-accent rounded-full animate-spin" />
      </div>
    );
  }

  return (
    <div className="space-y-4 fade-in">
      {error && (
        <div
          className="flex items-center gap-2 text-xs text-vault-danger bg-vault-danger/5
 border border-vault-danger/20 rounded-xl px-3 py-2"
        >
          <IconAlertTriangle className="w-3.5 h-3.5 shrink-0" /> {error}
          <button onClick={() => setError(null)} className="ms-auto underline">
            {t("Dismiss")}
          </button>
        </div>
      )}

      {isAdmin === false && (
        <>
          <BecomeAdminCard onDone={() => setIsAdmin(true)} onError={setError} />
          <ScanToJoinCard onError={setError} />
        </>
      )}

      {isAdmin === true && (
        <>
          <PairDeviceCard onError={setError} />

          <div className="flex items-center justify-between pt-2">
            <p className="text-xs text-vault-muted">
              {queue.length === 0
                ? t("No pending changes.")
                : queue.length === 1
                  ? t("1 pending change")
                  : t("{count} pending changes", { count: queue.length })}
            </p>
            <button
              onClick={load}
              className="text-xs text-vault-accent hover:underline flex items-center gap-1"
            >
              <IconRefreshCw className="w-3 h-3" /> {t("Refresh")}
            </button>
          </div>

          {queue.map((item) => (
            <QueueItemCard
              key={item.id}
              item={item}
              knownDevice={devices.find(
                (d) => d.device_id === item.origin_device_id,
              )}
              onChanged={load}
              onError={setError}
            />
          ))}
        </>
      )}
    </div>
  );
}

function BecomeAdminCard({
  onDone,
  onError,
}: {
  onDone: () => void;
  onError: (msg: string) => void;
}) {
  const [expanded, setExpanded] = useState(false);
  const [passphrase, setPassphrase] = useState("");
  const [confirm, setConfirm] = useState("");
  const [busy, setBusy] = useState(false);
  const { t } = useI18n();

  const setUpAdmin = async () => {
    if (passphrase.length < 8) {
      onError(t("Choose an admin passphrase of at least 8 characters."));
      return;
    }
    if (passphrase !== confirm) {
      onError(t("Passphrases don't match."));
      return;
    }
    setBusy(true);
    try {
      await api.syncGenerateAdminIdentity(passphrase);
      onDone();
    } catch (e: any) {
      onError(String(e));
    }
    setBusy(false);
  };

  return (
    <div className="bg-vault-surface border border-vault-border rounded-2xl p-4 space-y-3">
      <p className="text-sm text-vault-text">
        {t("This device isn't set up for sync yet.")}
      </p>
      <p className="text-xs text-vault-muted">
        {t(
          "Only one device in a family should be the sync admin: the one that reviews and approves changes other paired devices propose. Set this device up as the admin only if that is the role you want it to have. Otherwise leave this alone and set it up on the device that should be the admin.",
        )}
      </p>

      {!expanded ? (
        <button
          onClick={() => setExpanded(true)}
          className="text-xs font-medium text-vault-accent hover:underline"
        >
          {t("Set up this device as the admin")}
        </button>
      ) : (
        <div className="space-y-2 pt-1 border-t border-vault-border">
          <div className="pt-2">
            <label className="text-xs text-vault-muted">
              {t("Admin passphrase (separate from your vault password)")}
            </label>
            <input
              type="password"
              value={passphrase}
              onChange={(e) => setPassphrase(e.target.value)}
              className="w-full mt-1 bg-vault-bg border border-vault-border rounded-lg px-3 py-1.5
 text-xs text-vault-text focus:outline-none focus:border-vault-accent"
            />
          </div>
          <div>
            <label className="text-xs text-vault-muted">
              {t("Confirm passphrase")}
            </label>
            <input
              type="password"
              value={confirm}
              onChange={(e) => setConfirm(e.target.value)}
              className="w-full mt-1 bg-vault-bg border border-vault-border rounded-lg px-3 py-1.5
 text-xs text-vault-text focus:outline-none focus:border-vault-accent"
            />
          </div>
          <div className="flex gap-2 pt-1">
            <button
              onClick={setUpAdmin}
              disabled={busy}
              className="flex-1 text-xs font-medium bg-vault-accent text-vault-bg rounded-xl py-2
 hover:opacity-90 transition-opacity disabled:opacity-50"
            >
              {busy ? t("Setting up...") : t("Set Up Admin")}
            </button>
            <button
              onClick={() => setExpanded(false)}
              disabled={busy}
              className="px-3 text-xs text-vault-muted hover:text-vault-text transition-colors"
            >
              <IconX className="w-4 h-4" />
            </button>
          </div>
        </div>
      )}
    </div>
  );
}

function PairDeviceCard({ onError }: { onError: (msg: string) => void }) {
  const { t } = useI18n();
  const [expanded, setExpanded] = useState(false);
  const [passphrase, setPassphrase] = useState("");
  const [qrPayload, setQrPayload] = useState<string | null>(null);
  const [expiresAt, setExpiresAt] = useState<number | null>(null);
  const [busy, setBusy] = useState(false);
  const [now, setNow] = useState(Date.now());
  const intervalRef = useRef<number | null>(null);

  useEffect(() => {
    intervalRef.current = window.setInterval(() => setNow(Date.now()), 1000);
    return () => {
      if (intervalRef.current) window.clearInterval(intervalRef.current);
    };
  }, []);

  const generate = async () => {
    if (!passphrase) {
      onError(t("Enter the admin passphrase to generate a pairing code."));
      return;
    }
    setBusy(true);
    try {
      const payload = await api.syncCreatePairingOffer(passphrase);
      setQrPayload(payload);
      setExpiresAt(Date.now() + OFFER_LIFETIME_MS);
    } catch (e: any) {
      onError(String(e));
    }
    setBusy(false);
  };

  const expired = expiresAt !== null && now >= expiresAt;
  const secondsLeft =
    expiresAt !== null ? Math.max(0, Math.ceil((expiresAt - now) / 1000)) : 0;

  return (
    <div className="bg-vault-surface border border-vault-border rounded-2xl p-4 space-y-3">
      {!expanded ? (
        <button
          onClick={() => setExpanded(true)}
          className="flex items-center gap-2 text-sm text-vault-text hover:text-vault-accent transition-colors"
        >
          <IconQrcode className="w-4 h-4" /> {t("Pair a New Device")}
        </button>
      ) : (
        <>
          <p className="text-sm text-vault-text flex items-center gap-2">
            <IconQrcode className="w-4 h-4" /> {t("Pair a New Device")}
          </p>

          {!qrPayload || expired ? (
            <div className="space-y-2">
              {expired && (
                <p className="text-xs text-vault-warn">
                  {t("That code expired. Generate a new one.")}
                </p>
              )}
              <p className="text-xs text-vault-muted">
                {t(
                  "Scan the code on the other device to pair it. The code is valid for 5 minutes.",
                )}
              </p>
              <div>
                <label className="text-xs text-vault-muted">
                  {t("Admin passphrase")}
                </label>
                <input
                  type="password"
                  value={passphrase}
                  onChange={(e) => setPassphrase(e.target.value)}
                  className="w-full mt-1 bg-vault-bg border border-vault-border rounded-lg px-3 py-1.5
 text-xs text-vault-text focus:outline-none focus:border-vault-accent"
                />
              </div>
              <div className="flex gap-2">
                <button
                  onClick={generate}
                  disabled={busy}
                  className="flex-1 text-xs font-medium bg-vault-accent text-vault-bg rounded-xl py-2
 hover:opacity-90 transition-opacity disabled:opacity-50"
                >
                  {busy ? t("Generating...") : t("Generate Code")}
                </button>
                <button
                  onClick={() => {
                    setExpanded(false);
                    setQrPayload(null);
                    setPassphrase("");
                  }}
                  disabled={busy}
                  className="px-3 text-xs text-vault-muted hover:text-vault-text transition-colors"
                >
                  <IconX className="w-4 h-4" />
                </button>
              </div>
            </div>
          ) : (
            <div className="space-y-3">
              <div className="bg-white p-4 rounded-xl w-fit mx-auto">
                <QRCode value={qrPayload} size={200} />
              </div>
              <p className="text-xs text-vault-muted text-center flex items-center justify-center gap-1">
                <IconClock className="w-3 h-3" />{" "}
                {t("Expires in {seconds}s", { seconds: secondsLeft })}
              </p>
              <button
                onClick={() => {
                  setQrPayload(null);
                  setExpiresAt(null);
                }}
                className="w-full text-xs text-vault-muted hover:text-vault-text transition-colors"
              >
                {t("Close")}
              </button>
            </div>
          )}
        </>
      )}
    </div>
  );
}

/// Joining-device side of pairing, via the browser's own camera:
/// getUserMedia for the video feed, jsQR decoding frames drawn to a
/// hidden canvas. Deliberately no external native scanning dependency:
/// a Tauri webview already IS a browser, so the same APIs a web page
/// would use for this work here too, no different from react-qr-code
/// already being used for DISPLAYING the QR on the admin side.
///
/// No admin address is ever asked for here, see
/// sync::service::pair_using_scanned_qr's doc comment for why: the
/// admin's device ID isn't even in the QR payload, only its public key
/// is, so the encrypted handshake succeeding against SOME currently-
/// discovered device is the real proof of which one is the admin. The
/// person only ever has to do the one obviously-necessary thing: point
/// the camera at the code.
function ScanToJoinCard({ onError }: { onError: (msg: string) => void }) {
  const { t } = useI18n();
  const [expanded, setExpanded] = useState(false);
  const [displayName, setDisplayName] = useState("This device");
  const [scanning, setScanning] = useState(false);
  const [result, setResult] = useState<string | null>(null);
  const videoRef = useRef<HTMLVideoElement>(null);
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const rafRef = useRef<number | null>(null);

  const stopCamera = () => {
    if (rafRef.current !== null) cancelAnimationFrame(rafRef.current);
    rafRef.current = null;
    streamRef.current?.getTracks().forEach((t) => t.stop());
    streamRef.current = null;
  };

  // Stop the camera on unmount regardless of scan state. Collapsing
  // the card or navigating away mid-scan must not leave the webcam
  // light on.
  useEffect(() => stopCamera, []);

  const handleDecoded = async (qrPayload: string) => {
    stopCamera();
    setScanning(false);
    try {
      await api.syncPairWithScannedQr(
        qrPayload,
        displayName.trim() || "This device",
      );
      setResult("Paired. This device is now a trusted member of that admin.");
    } catch (e: any) {
      onError(String(e));
    }
  };

  const tick = () => {
    const video = videoRef.current;
    const canvas = canvasRef.current;
    if (
      !video ||
      !canvas ||
      video.readyState !== HTMLMediaElement.HAVE_ENOUGH_DATA
    ) {
      rafRef.current = requestAnimationFrame(tick);
      return;
    }
    canvas.width = video.videoWidth;
    canvas.height = video.videoHeight;
    const ctx = canvas.getContext("2d");
    if (!ctx) {
      rafRef.current = requestAnimationFrame(tick);
      return;
    }
    ctx.drawImage(video, 0, 0, canvas.width, canvas.height);
    const frame = ctx.getImageData(0, 0, canvas.width, canvas.height);
    const code = jsQR(frame.data, frame.width, frame.height, {
      inversionAttempts: "dontInvert",
    });
    if (code && code.data) {
      handleDecoded(code.data); // stops the loop itself via stopCamera above, no further requestAnimationFrame
      return;
    }
    rafRef.current = requestAnimationFrame(tick);
  };

  const startScanning = async () => {
    setResult(null);
    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: "environment" },
      });
      streamRef.current = stream;
      if (videoRef.current) {
        videoRef.current.srcObject = stream;
        await videoRef.current.play();
      }
      setScanning(true);
      rafRef.current = requestAnimationFrame(tick);
    } catch (e: any) {
      onError(
        t("Could not access the camera: {error}", {
          error: String(e?.message ?? e),
        }),
      );
    }
  };

  const cancelScanning = () => {
    stopCamera();
    setScanning(false);
  };

  return (
    <div className="bg-vault-surface border border-vault-border rounded-2xl p-4 space-y-3">
      {!expanded ? (
        <button
          onClick={() => setExpanded(true)}
          className="flex items-center gap-2 text-sm text-vault-text hover:text-vault-accent transition-colors"
        >
          <IconCamera className="w-4 h-4" /> {t("Join by Scanning a QR Code")}
        </button>
      ) : (
        <>
          <p className="text-sm text-vault-text flex items-center gap-2">
            <IconCamera className="w-4 h-4" />{" "}
            {t("Join by Scanning a QR Code")}
          </p>
          <p className="text-xs text-vault-muted">
            {t(
              "Point this device's camera at the pairing code shown on the admin device.",
            )}
          </p>

          {!scanning && !result && (
            <div className="space-y-2">
              <div>
                <label className="text-xs text-vault-muted">
                  {t("Call this device")}
                </label>
                <input
                  value={displayName}
                  onChange={(e) => setDisplayName(e.target.value)}
                  className="w-full mt-1 bg-vault-bg border border-vault-border rounded-lg px-3 py-1.5
 text-xs text-vault-text focus:outline-none focus:border-vault-accent"
                />
              </div>
              <div className="flex gap-2">
                <button
                  onClick={startScanning}
                  className="flex-1 text-xs font-medium bg-vault-accent text-vault-bg rounded-xl py-2
 hover:opacity-90 transition-opacity"
                >
                  {t("Start Camera")}
                </button>
                <button
                  onClick={() => setExpanded(false)}
                  className="px-3 text-xs text-vault-muted hover:text-vault-text transition-colors"
                >
                  <IconX className="w-4 h-4" />
                </button>
              </div>
            </div>
          )}

          {scanning && (
            <div className="space-y-2">
              <div className="relative rounded-xl overflow-hidden bg-black aspect-square max-w-[280px] mx-auto">
                {/* eslint-disable-next-line jsx-a11y/media-has-caption */}
                <video
                  ref={videoRef}
                  className="w-full h-full object-cover"
                  muted
                  playsInline
                />
              </div>
              <canvas ref={canvasRef} className="hidden" />
              <p className="text-xs text-vault-muted text-center">
                {t("Looking for a code...")}
              </p>
              <button
                onClick={cancelScanning}
                className="w-full text-xs text-vault-muted hover:text-vault-text transition-colors"
              >
                {t("Cancel")}
              </button>
            </div>
          )}

          {result && (
            <div className="space-y-2">
              <p className="text-xs text-vault-ok flex items-center gap-1.5">
                <IconCheck className="w-3.5 h-3.5" /> {t(result)}
              </p>
              <button
                onClick={() => {
                  setExpanded(false);
                  setResult(null);
                }}
                className="w-full text-xs text-vault-muted hover:text-vault-text transition-colors"
              >
                {t("Close")}
              </button>
            </div>
          )}
        </>
      )}
    </div>
  );
}

function QueueItemCard({
  item,
  knownDevice,
  onChanged,
  onError,
}: {
  item: QueueItem;
  knownDevice: api.DiscoveredDeviceInfo | undefined;
  onChanged: () => void;
  onError: (msg: string) => void;
}) {
  const [expanded, setExpanded] = useState(false);
  const [passphrase, setPassphrase] = useState("");
  const [address, setAddress] = useState(
    knownDevice ? `${knownDevice.address}:${knownDevice.tcp_port}` : "",
  );
  const [busy, setBusy] = useState(false);
  const { lang, t } = useI18n();
  const locale =
    lang === "fa" ? faLocale : lang === "de" ? deLocale : undefined;

  const approve = async () => {
    if (!address.trim()) {
      onError(
        t(
          "Enter the origin device's address (ip:port). It isn't currently discovered on this network.",
        ),
      );
      return;
    }
    if (!passphrase) {
      onError(t("Enter the admin passphrase to sign this approval."));
      return;
    }
    setBusy(true);
    try {
      await api.syncApproveQueueItem(item.id, passphrase, address.trim());
      onChanged();
    } catch (e: any) {
      onError(String(e));
    }
    setBusy(false);
  };

  const reject = async () => {
    setBusy(true);
    try {
      await api.syncRejectQueueItem(item.id);
      onChanged();
    } catch (e: any) {
      onError(String(e));
    }
    setBusy(false);
  };

  return (
    <div className="bg-vault-surface border border-vault-border rounded-2xl p-4 space-y-3">
      <div className="flex items-start justify-between">
        <div>
          <p className="text-sm text-vault-text font-medium">
            {t(OPERATION_LABEL[item.operation])}
          </p>
          <p className="text-xs text-vault-muted mt-0.5">
            {t("{tier} tier", { tier: t(TIER_LABEL[item.tier] ?? item.tier) })}{" "}
            ·{" "}
            {t("from {device}", {
              device:
                knownDevice?.device_name ??
                t("device {id}...", {
                  id: item.origin_device_id.slice(0, 8),
                }),
            })}
          </p>
        </div>
        <span className="text-xs text-vault-muted flex items-center gap-1 shrink-0">
          <IconClock className="w-3 h-3" />{" "}
          {format(new Date(item.created_at), "yyyy-MM-dd HH:mm", { locale })}
        </span>
      </div>

      <p className="text-[11px] text-vault-muted">
        {t(
          "Entry ID {id}... Content isn't visible here. Approving means you trust this device to make this change, not that you reviewed what it contains.",
          { id: item.entry_id.slice(0, 8) },
        )}
      </p>

      {!expanded ? (
        <div className="flex gap-2">
          <button
            onClick={() => setExpanded(true)}
            disabled={busy}
            className="flex-1 flex items-center justify-center gap-1.5 text-xs font-medium
 bg-vault-accent/10 text-vault-accent rounded-xl py-2 hover:bg-vault-accent/20 transition-colors"
          >
            <IconCheck className="w-3.5 h-3.5" /> {t("Approve")}
          </button>
          <button
            onClick={reject}
            disabled={busy}
            className="flex-1 flex items-center justify-center gap-1.5 text-xs font-medium
 bg-vault-danger/10 text-vault-danger rounded-xl py-2 hover:bg-vault-danger/20 transition-colors"
          >
            <IconTrash2 className="w-3.5 h-3.5" /> {t("Reject")}
          </button>
        </div>
      ) : (
        <div className="space-y-2 pt-1 border-t border-vault-border">
          <div className="pt-2">
            <label className="text-xs text-vault-muted">
              {t("Origin device address (ip:port)")}
            </label>
            <input
              value={address}
              onChange={(e) => setAddress(e.target.value)}
              placeholder="192.168.1.42:51824"
              className="w-full mt-1 bg-vault-bg border border-vault-border rounded-lg px-3 py-1.5
 text-xs text-vault-text placeholder:text-vault-muted/60 focus:outline-none focus:border-vault-accent"
            />
          </div>
          <div>
            <label className="text-xs text-vault-muted">
              {t("Admin passphrase")}
            </label>
            <input
              type="password"
              value={passphrase}
              onChange={(e) => setPassphrase(e.target.value)}
              className="w-full mt-1 bg-vault-bg border border-vault-border rounded-lg px-3 py-1.5
 text-xs text-vault-text focus:outline-none focus:border-vault-accent"
            />
          </div>
          <div className="flex gap-2 pt-1">
            <button
              onClick={approve}
              disabled={busy}
              className="flex-1 text-xs font-medium bg-vault-accent text-vault-bg rounded-xl py-2
 hover:opacity-90 transition-opacity disabled:opacity-50"
            >
              {busy ? t("Signing...") : t("Confirm approval")}
            </button>
            <button
              onClick={() => {
                setExpanded(false);
                setPassphrase("");
              }}
              disabled={busy}
              className="px-3 text-xs text-vault-muted hover:text-vault-text transition-colors"
            >
              <IconX className="w-4 h-4" />
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
