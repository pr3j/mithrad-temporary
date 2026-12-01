import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// TCP transport for sync — plain request/response over a single
/// connection per exchange (pairing handshake, one queue-item push, one
/// approval push), not a persistent stream. Matches the nature of what's
/// actually being sent: discrete events, not continuous data.
///
/// Framing is length-prefixed JSON — same pattern used throughout this
/// codebase for on-disk formats (vault_format.dart, decoy_vault_sync.dart):
/// [4 bytes: length, big-endian][UTF-8 JSON payload].
///
/// IMPORTANT: this transport carries bytes that are ALREADY encrypted at
/// the application layer (pairing responses under the token-derived key,
/// queue item payloads under the vault master key — see pairing.dart /
/// queue_item.dart). This class does not add its own transport
/// encryption; it doesn't need to, and doesn't claim to protect against
/// a network-level eavesdropper beyond what those two already provide.
class SyncTransport {
  static const int maxMessageBytes = 5 * 1024 * 1024; // 5MB — generous for a queue item, not unbounded

  static Future<void> writeMessage(Socket socket, Map<String, dynamic> message) async {
    final payload = utf8.encode(jsonEncode(message));
    if (payload.length > maxMessageBytes) {
      throw ArgumentError('message too large (${payload.length} bytes)');
    }
    final header = ByteData(4)..setUint32(0, payload.length, Endian.big);
    socket.add(header.buffer.asUint8List());
    socket.add(payload);
    await socket.flush();
  }

  /// Reads exactly one framed message, or null on any framing/timeout
  /// problem — never throws into caller code that isn't expecting it,
  /// since a malformed peer on the LAN (or just network noise) shouldn't
  /// crash the listener.
  static Future<Map<String, dynamic>?> readMessage(Socket socket, {Duration timeout = const Duration(seconds: 10)}) async {
    try {
      final header = await _readExactly(socket, 4, timeout);
      if (header == null) return null;
      final length = ByteData.sublistView(Uint8List.fromList(header)).getUint32(0, Endian.big);
      if (length == 0 || length > maxMessageBytes) return null;

      final payload = await _readExactly(socket, length, timeout);
      if (payload == null) return null;

      return jsonDecode(utf8.decode(payload)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  static Future<List<int>?> _readExactly(Socket socket, int count, Duration timeout) async {
    final buffer = BytesBuilder();
    final completer = Completer<List<int>?>();
    late StreamSubscription<Uint8List> sub;
    final timer = Timer(timeout, () {
      if (!completer.isCompleted) {
        sub.cancel();
        completer.complete(null);
      }
    });

    sub = socket.listen(
      (chunk) {
        buffer.add(chunk);
        if (buffer.length >= count) {
          timer.cancel();
          sub.cancel();
          if (!completer.isCompleted) {
            final bytes = buffer.toBytes();
            completer.complete(bytes.sublist(0, count));
          }
        }
      },
      onDone: () {
        timer.cancel();
        if (!completer.isCompleted) completer.complete(null);
      },
      onError: (_) {
        timer.cancel();
        if (!completer.isCompleted) completer.complete(null);
      },
      cancelOnError: true,
    );

    return completer.future;
  }
}

/// Listens for incoming sync connections and dispatches each one to
/// [onMessage], which returns the response to send back. One message in,
/// one message out, connection closes — the handler doesn't need to
/// manage socket lifecycle itself.
class SyncServer {
  ServerSocket? _server;
  int? get port => _server?.port;

  Future<int> start({
    int port = 0, // 0 = let the OS pick a free port; report it via .port for the discovery announcement
    required Future<Map<String, dynamic>?> Function(Map<String, dynamic> message) onMessage,
  }) async {
    await stop();
    final server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _server = server;

    server.listen((socket) async {
      try {
        final message = await SyncTransport.readMessage(socket);
        if (message != null) {
          final response = await onMessage(message);
          if (response != null) {
            await SyncTransport.writeMessage(socket, response);
          }
        }
      } catch (_) {
        // One bad connection shouldn't take down the listener.
      } finally {
        await socket.close();
      }
    });

    return server.port;
  }

  Future<void> stop() async {
    await _server?.close();
    _server = null;
  }
}

/// One-shot client: connect, send, read the response, disconnect.
class SyncClient {
  static Future<Map<String, dynamic>?> send({
    required InternetAddress address,
    required int port,
    required Map<String, dynamic> message,
    Duration connectTimeout = const Duration(seconds: 5),
  }) async {
    Socket? socket;
    try {
      socket = await Socket.connect(address, port, timeout: connectTimeout);
      await SyncTransport.writeMessage(socket, message);
      return await SyncTransport.readMessage(socket);
    } catch (_) {
      return null;
    } finally {
      socket?.destroy();
    }
  }
}
