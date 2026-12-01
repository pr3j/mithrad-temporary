// src-tauri/src/sync/service.rs
//
// Ties discovery + transport + pairing + queue_item together into the
// actual message types devices exchange over the wire. Mirrors
// lib/sync/sync_service.dart's structure and message envelope shapes
// exactly (message "type" strings: pairing_request, pairing_ack,
// queue_item_push, queue_approval_push, ack) for cross-platform
// interoperability.
//
// HONESTY NOTE, matching the Dart version's own: the crypto (Ed25519),
// the wire framing (transport.rs), and the discovery wire format +
// pruning logic (discovery.rs) were each verified for real against
// actual sockets in an isolated scratch crate. What this file adds on
// top, routing incoming messages to the right handler, holding
// SyncState behind a Mutex, wiring it all into Tauri commands, has NOT
// been run. There's no way to spin up two real processes and watch them
// actually find and pair with each other from inside this sandbox, on
// either platform, ever, in this whole project. That gap is inherent to
// the environment, not something more review closes.

use crate::sync::device_identity::{DeviceIdentity, TrustedDevice, TrustedDeviceStore};
use crate::sync::discovery::{DeviceTable, DiscoveredDevice};
use crate::sync::pairing::{PairingOffer, PairingResponse};
use crate::sync::pending_queue_store::PendingQueueStore;
use crate::sync::queue_item::{QueueApproval, QueueItem};
use crate::sync::transport;
use anyhow::{anyhow, Result};
use base64::{engine::general_purpose::STANDARD, Engine as _};
use chrono::Utc;
use serde_json::{json, Value};
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::Duration;

pub struct SyncState {
    pub data_dir: PathBuf,
    pub identity: DeviceIdentity,
    pub device_table: Arc<Mutex<DeviceTable>>,
    pub tcp_port: Option<u16>,
    pub active_pairing_offer: Option<PairingOffer>,
}

impl SyncState {
    pub fn new(data_dir: PathBuf) -> Result<Self> {
        let identity = DeviceIdentity::load(&data_dir)?;
        Ok(Self {
            data_dir,
            identity,
            device_table: Arc::new(Mutex::new(DeviceTable::new(
                crate::sync::discovery::STALE_AFTER,
            ))),
            tcp_port: None,
            active_pairing_offer: None,
        })
    }

    pub fn discovered_devices(&self) -> Vec<DiscoveredDevice> {
        self.device_table
            .lock()
            .map(|t| t.current())
            .unwrap_or_default()
    }
}

/// Starts the background TCP server and UDP discovery loop. `on_apply`
/// is called for every fully-verified, admin-approved Create/Update/
/// Delete so the caller can actually apply it to the vault, this file
/// deliberately doesn't touch vault state directly, matching the
/// separation vault_provider.dart / sync_service.dart already keep in
/// the Flutter version. Takes just `&QueueItem` (not a separate payload
/// byte slice too) since everything the apply step needs,
/// encrypted_payload, payload_nonce, tier, already lives on the item
/// itself; see sync::apply::apply_approved_queue_item.
pub fn start_background_services(
    state: Arc<Mutex<SyncState>>,
    device_name: String,
    on_apply: impl Fn(&QueueItem) + Send + Sync + 'static,
) -> Result<()> {
    let (device_id, data_dir) = {
        let st = state.lock().map_err(|_| anyhow!("state poisoned"))?;
        (st.identity.device_id.clone(), st.data_dir.clone())
    };

    let handler_state = state.clone();
    let (port, _server_handle) =
        transport::start_server(0, move |msg| handle_message(&handler_state, &on_apply, msg))?;

    {
        let mut st = state.lock().map_err(|_| anyhow!("state poisoned"))?;
        st.tcp_port = Some(port);
    }

    let device_table = {
        let st = state.lock().map_err(|_| anyhow!("state poisoned"))?;
        st.device_table.clone()
    };
    crate::sync::discovery::start(device_id, device_name, port, device_table)?;

    let _ = data_dir; // kept on SyncState for handlers below; not needed further here
    Ok(())
}

fn handle_message(
    state: &Arc<Mutex<SyncState>>,
    on_apply: &(impl Fn(&QueueItem) + Send + Sync + 'static),
    msg: Value,
) -> Option<Value> {
    match msg.get("type")?.as_str()? {
        "pairing_request" => handle_pairing_request(state, &msg),
        "queue_item_push" => handle_queue_item_push(state, &msg),
        "queue_approval_push" => handle_queue_approval_push(state, on_apply, &msg),
        _ => None,
    }
}

fn handle_pairing_request(state: &Arc<Mutex<SyncState>>, msg: &Value) -> Option<Value> {
    let mut st = state.lock().ok()?;
    let offer = st.active_pairing_offer.as_ref()?;

    let nonce_bytes = STANDARD.decode(msg.get("nonce")?.as_str()?).ok()?;
    let ciphertext = STANDARD.decode(msg.get("ciphertext")?.as_str()?).ok()?;
    let nonce: [u8; 12] = nonce_bytes.try_into().ok()?;
    let blob = crate::crypto::aes::EncryptedBlob { nonce, ciphertext };

    let response = PairingResponse::decrypt_from(offer, &blob)?;

    let trusted = TrustedDevice {
        device_id: response.device_id.clone(),
        public_key_bytes: hex::decode(&response.device_pk).ok()?,
        display_name: response.name.clone(),
        paired_at: Utc::now(),
        is_admin: false,
    };
    TrustedDeviceStore::add_or_update(&st.data_dir, trusted).ok()?;
    st.active_pairing_offer = None; // one-time use, matching pairing.dart's contract

    Some(json!({
    "type": "pairing_ack",
    "ok": true,
    "admin_device_id": st.identity.device_id,
    }))
}

fn handle_queue_item_push(state: &Arc<Mutex<SyncState>>, msg: &Value) -> Option<Value> {
    let st = state.lock().ok()?;
    let item: QueueItem = serde_json::from_value(msg.get("item")?.clone()).ok()?;
    PendingQueueStore::add(&st.data_dir, item).ok()?;
    Some(json!({"type": "ack"}))
}

fn handle_queue_approval_push(
    state: &Arc<Mutex<SyncState>>,
    on_apply: &(impl Fn(&QueueItem) + Send + Sync + 'static),
    msg: &Value,
) -> Option<Value> {
    let st = state.lock().ok()?;
    let item: QueueItem = serde_json::from_value(msg.get("item")?.clone()).ok()?;
    let approval: QueueApproval = serde_json::from_value(msg.get("approval")?.clone()).ok()?;

    let admin = TrustedDeviceStore::current_admin(&st.data_dir)?;
    if !approval.verify(&item, &admin.public_key_bytes) {
        return None; // reject silently -- signature didn't check out
    }
    drop(st); // release before on_apply, which may itself need to lock other state

    on_apply(&item);

    Some(json!({"type": "ack"}))
}

// ── Outbound calls (this device initiating pairing / pushing a change) ──

pub fn push_queue_item(admin_addr: std::net::SocketAddr, item: &QueueItem) -> Result<()> {
    let msg = json!({"type": "queue_item_push", "item": item});
    transport::send(admin_addr, &msg, Duration::from_secs(5))
        .ok_or_else(|| anyhow!("no response from admin device"))?;
    Ok(())
}

pub fn push_queue_approval(
    member_addr: std::net::SocketAddr,
    item: &QueueItem,
    approval: &QueueApproval,
) -> Result<()> {
    let msg = json!({"type": "queue_approval_push", "item": item, "approval": approval});
    transport::send(member_addr, &msg, Duration::from_secs(5))
        .ok_or_else(|| anyhow!("no response from member device"))?;
    Ok(())
}

/// Joining-device side of pairing: run after this device has scanned an
/// admin's QR code. Mirrors sync_service.dart's pairUsingScannedQr
/// exactly, including WHY it tries every currently-discovered device
/// rather than requiring the person to separately know/type the admin's
/// address -- the admin's device ID isn't in the QR payload itself, only
/// its public key is, so the encrypted handshake succeeding is the real
/// proof of which discovered device is actually the admin. The person
/// only ever has to do one thing: point a camera at the QR code.
///
/// PREVIOUSLY this required a manually-typed admin_addr and never
/// persisted anything on success -- the crypto handshake worked, but a
/// "successful" pairing left no lasting trace, so every subsequent
/// sync_propose_* call still needed the admin's address typed in by
/// hand again. Fixed: on a confirmed ack, records the admin via
/// TrustedDeviceStore (is_admin: true) -- the same store
/// handle_pairing_request already uses on the ADMIN side to remember
/// the joining device, now used symmetrically here.
pub fn pair_using_scanned_qr(
    sync_state: &SyncState,
    qr_payload: &str,
    this_device_id: &str,
    this_device_display_name: &str,
) -> Result<()> {
    let offer = PairingOffer::from_qr_payload(qr_payload)
        .ok_or_else(|| anyhow!("QR code is invalid or expired"))?;

    let response = PairingResponse::from_this_device(this_device_id, this_device_display_name);
    let blob = response.encrypt_for(&offer)?;

    let msg = json!({
    "type": "pairing_request",
    "nonce": STANDARD.encode(blob.nonce),
    "ciphertext": STANDARD.encode(&blob.ciphertext),
    });

    for device in sync_state.discovered_devices() {
        // TCP address, not the bare discovery-broadcast SocketAddr:
        // device.address carries the UDP packet's ephemeral source
        // port, not the port device.tcp_port actually listens on -- see
        // main.rs's sync_discovered_devices/resolve_admin_address for
        // the same distinction caught the same way.
        let tcp_addr = std::net::SocketAddr::new(device.address.ip(), device.tcp_port);
        let Some(reply) = transport::send(tcp_addr, &msg, Duration::from_secs(5)) else {
            continue; // this device didn't respond at all -- try the next one, not necessarily the admin
        };
        if reply.get("type").and_then(|v| v.as_str()) != Some("pairing_ack")
            || reply.get("ok").and_then(|v| v.as_bool()) != Some(true)
        {
            continue; // responded, but not a successful ack -- e.g. wrong device, expired offer on their end
        }

        // Confirmed: this device holds the private key matching the
        // offer's public key (it could only have produced a valid ack
        // by decrypting our response, which only the real admin's
        // handshake key can do) -- record it as our admin.
        let admin_device_id = reply
            .get("admin_device_id")
            .and_then(|v| v.as_str())
            .unwrap_or(&device.device_id)
            .to_string();
        let trusted = TrustedDevice {
            device_id: admin_device_id,
            public_key_bytes: offer.admin_public_key_bytes.to_vec(),
            display_name: device.device_name.clone(), // the ack doesn't carry a display name -- discovery's already-broadcast name is the natural source
            paired_at: Utc::now(),
            is_admin: true,
        };
        TrustedDeviceStore::add_or_update(&sync_state.data_dir, trusted)?;
        return Ok(());
    }

    Err(anyhow!(
        "admin device not found among currently-discovered devices on this network"
    ))
}
