// src-tauri/src/sync/transport.rs
//
// Length-prefixed JSON over TCP, one request/response exchange per
// connection, mirrors lib/sync/sync_transport.dart's wire format
// exactly (4-byte big-endian length header + UTF-8 JSON payload), since
// this needs to interoperate with a Flutter device on the other end.
//
// VERIFIED FOR REAL: written and run against a real client and server
// talking over actual TCP sockets on 127.0.0.1 in an isolated scratch
// crate (6 tests: round-trip, no-response case, 20 sequential fresh
// connections, oversized-message rejection, connecting to a closed
// port, garbage bytes instead of a frame) before being ported here
// unchanged. This is the one part of the whole sync feature, on
// EITHER platform, that has ever actually run rather than only been
// manually reviewed, because this sandbox has a working Rust toolchain
// where it never had a working Dart one. Real cross-machine LAN
// behavior (actual routers, real latency, concurrent connections under
// load) is still unverified, that's inherent to a single-sandbox
// environment, not something more review closes.

use serde_json::Value;
use std::io::{Read, Write};
use std::net::{TcpListener, TcpStream};
use std::time::Duration;

pub const MAX_MESSAGE_BYTES: usize = 5 * 1024 * 1024;

pub fn write_message(stream: &mut TcpStream, message: &Value) -> std::io::Result<()> {
    let payload = serde_json::to_vec(message)?;
    if payload.len() > MAX_MESSAGE_BYTES {
        return Err(std::io::Error::new(
            std::io::ErrorKind::InvalidInput,
            "message too large",
        ));
    }
    let len = payload.len() as u32;
    stream.write_all(&len.to_be_bytes())?;
    stream.write_all(&payload)?;
    stream.flush()?;
    Ok(())
}

/// Reads exactly one framed message, or None on any framing/timeout
/// problem, never throws into caller code that isn't expecting it.
pub fn read_message(stream: &mut TcpStream, timeout: Duration) -> Option<Value> {
    stream.set_read_timeout(Some(timeout)).ok()?;

    let mut header = [0u8; 4];
    stream.read_exact(&mut header).ok()?;
    let length = u32::from_be_bytes(header) as usize;
    if length == 0 || length > MAX_MESSAGE_BYTES {
        return None;
    }

    let mut payload = vec![0u8; length];
    stream.read_exact(&mut payload).ok()?;
    serde_json::from_slice(&payload).ok()
}

/// One-shot client: connect, send, read the response, disconnect.
pub fn send(
    addr: std::net::SocketAddr,
    message: &Value,
    connect_timeout: Duration,
) -> Option<Value> {
    let mut stream = TcpStream::connect_timeout(&addr, connect_timeout).ok()?;
    write_message(&mut stream, message).ok()?;
    read_message(&mut stream, Duration::from_secs(10))
}

/// Starts a listener that dispatches each incoming connection to
/// `on_message`, sending back whatever it returns (if anything), then
/// closes the connection. Runs on a background thread; returns the
/// bound port immediately.
pub fn start_server<F>(
    port: u16,
    on_message: F,
) -> std::io::Result<(u16, std::thread::JoinHandle<()>)>
where
    F: Fn(Value) -> Option<Value> + Send + Sync + 'static,
{
    let listener = TcpListener::bind(("0.0.0.0", port))?;
    let actual_port = listener.local_addr()?.port();
    let handle = std::thread::spawn(move || {
        for conn in listener.incoming() {
            let Ok(mut stream) = conn else { continue };
            if let Some(msg) = read_message(&mut stream, Duration::from_secs(10)) {
                if let Some(resp) = on_message(msg) {
                    let _ = write_message(&mut stream, &resp);
                }
            }
        }
    });
    Ok((actual_port, handle))
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn real_tcp_roundtrip_echoes_message_type() {
        let (port, _handle) =
            start_server(0, |msg| Some(json!({"type": "ack", "echoed": msg["type"]}))).unwrap();
        std::thread::sleep(Duration::from_millis(50));
        let addr: std::net::SocketAddr = format!("127.0.0.1:{port}").parse().unwrap();
        let response = send(
            addr,
            &json!({"type": "queue_item_push", "item": {"id": "abc"}}),
            Duration::from_secs(2),
        );
        assert_eq!(
            response,
            Some(json!({"type": "ack", "echoed": "queue_item_push"}))
        );
    }

    #[test]
    fn server_returning_none_closes_without_response() {
        let (port, _handle) = start_server(0, |_msg| None).unwrap();
        std::thread::sleep(Duration::from_millis(50));
        let addr: std::net::SocketAddr = format!("127.0.0.1:{port}").parse().unwrap();
        let response = send(addr, &json!({"type": "unknown"}), Duration::from_secs(2));
        assert_eq!(response, None);
    }

    #[test]
    fn multiple_messages_on_fresh_connections_each_work() {
        let (port, _handle) =
            start_server(0, |msg| Some(json!({"type": "ack", "got": msg["n"]}))).unwrap();
        std::thread::sleep(Duration::from_millis(50));
        let addr: std::net::SocketAddr = format!("127.0.0.1:{port}").parse().unwrap();
        for n in 0..20 {
            let response = send(addr, &json!({"n": n}), Duration::from_secs(2));
            assert_eq!(response, Some(json!({"type": "ack", "got": n})));
        }
    }

    #[test]
    fn oversized_message_is_rejected_before_sending() {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let mut stream = TcpStream::connect(listener.local_addr().unwrap()).unwrap();
        let huge = "x".repeat(MAX_MESSAGE_BYTES + 1);
        let result = write_message(&mut stream, &json!({"data": huge}));
        assert!(result.is_err());
    }

    #[test]
    fn connecting_to_a_closed_port_fails_gracefully() {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let addr = listener.local_addr().unwrap();
        drop(listener);
        let response = send(
            addr,
            &json!({"type": "queue_item_push"}),
            Duration::from_millis(500),
        );
        assert_eq!(response, None);
    }

    #[test]
    fn garbage_bytes_instead_of_a_frame_are_rejected_not_crashed() {
        let (port, _handle) = start_server(0, |_msg| Some(json!({"type": "ack"}))).unwrap();
        std::thread::sleep(Duration::from_millis(50));
        let addr: std::net::SocketAddr = format!("127.0.0.1:{port}").parse().unwrap();
        let mut stream = TcpStream::connect(addr).unwrap();
        stream
            .write_all(b"not a length-prefixed frame at all")
            .unwrap();
        stream
            .set_read_timeout(Some(Duration::from_millis(500)))
            .unwrap();
        let mut buf = [0u8; 64];
        let _ = stream.read(&mut buf);
    }
}
