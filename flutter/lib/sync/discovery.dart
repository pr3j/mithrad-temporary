import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// LAN peer discovery via UDP broadcast — chosen over mDNS deliberately.
/// mDNS would need an unverified third-party pub.dev package (this
/// session already avoided adding a color-picker package and chose WebP
/// over AVIF for exactly this reason: prefer what's verifiable over
/// what's merely convenient). UDP broadcast needs nothing beyond
/// dart:io's own Socket/RawDatagramSocket, which is core, stable API —
/// still unverified in the sense that nothing in this sandbox can
/// actually run it, but at least there's no second unverifiable layer
/// (a plugin's own correctness) stacked on top.
///
/// This is intentionally simple: a fixed UDP port, a periodic broadcast
/// announcing {deviceId, deviceName, tcpPort}, and a listener that
/// collects what it hears. No attempt at NAT traversal or cross-subnet
/// discovery — the whole point, per the original ask, is LAN-only, never
/// the internet.
class DiscoveredDevice {
  final String deviceId;
  final String deviceName;
  final InternetAddress address;
  final int tcpPort;
  final DateTime lastSeen;

  const DiscoveredDevice({
    required this.deviceId,
    required this.deviceName,
    required this.address,
    required this.tcpPort,
    required this.lastSeen,
  });
}

class SyncDiscovery {
  /// Arbitrary fixed port for the announcement broadcast — chosen in the
  /// unassigned/private range, not a well-known service port. Both
  /// devices need to agree on this; it's not configurable per-device.
  static const int broadcastPort = 47891;
  static const Duration announceInterval = Duration(seconds: 3);
  static const Duration staleAfter = Duration(seconds: 12);

  RawDatagramSocket? _announceSocket;
  RawDatagramSocket? _listenSocket;
  Timer? _announceTimer;
  Timer? _pruneTimer;
  final Map<String, DiscoveredDevice> _devices = {};
  final _devicesController = StreamController<List<DiscoveredDevice>>.broadcast();

  /// Emits the current known-device list every time it changes (a new
  /// device is heard from, or one goes stale and is dropped).
  Stream<List<DiscoveredDevice>> get devices => _devicesController.stream;

  /// Starts broadcasting this device's presence. Call once at app start
  /// (or when entering a "pairing" screen) — safe to call repeatedly,
  /// later calls replace the announced identity.
  Future<void> startAnnouncing({
    required String deviceId,
    required String deviceName,
    required int tcpPort,
  }) async {
    await stopAnnouncing();
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    _announceSocket = socket;

    final payload = utf8.encode(jsonEncode({
      'v': 1,
      'device_id': deviceId,
      'device_name': deviceName,
      'tcp_port': tcpPort,
    }));

    _announceTimer = Timer.periodic(announceInterval, (_) {
      try {
        socket.send(payload, InternetAddress('255.255.255.255'), broadcastPort);
      } catch (_) {
        // A single failed broadcast (e.g. network briefly unavailable)
        // isn't fatal — the next periodic tick tries again.
      }
    });
  }

  Future<void> stopAnnouncing() async {
    _announceTimer?.cancel();
    _announceTimer = null;
    _announceSocket?.close();
    _announceSocket = null;
  }

  /// Starts listening for other devices' announcements. Call from a
  /// "pairing" / "find devices" screen — no reason to listen constantly
  /// in the background otherwise.
  Future<void> startListening() async {
    await stopListening();
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, broadcastPort, reuseAddress: true, reusePort: true);
    _listenSocket = socket;

    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null) return;
      try {
        final json = jsonDecode(utf8.decode(datagram.data)) as Map<String, dynamic>;
        if (json['v'] != 1) return;
        final id = json['device_id'] as String?;
        final name = json['device_name'] as String?;
        final port = json['tcp_port'] as int?;
        if (id == null || name == null || port == null) return;

        _devices[id] = DiscoveredDevice(
          deviceId: id,
          deviceName: name,
          address: datagram.address,
          tcpPort: port,
          lastSeen: DateTime.now(),
        );
        _pruneStaleAndNotify();
      } catch (_) {
        // Malformed/foreign packet on this port — ignore, not our concern.
      }
    });

    // Periodically drop devices we haven't heard from recently, even if
    // no new packet arrives to trigger a check.
    _pruneTimer = Timer.periodic(const Duration(seconds: 4), (_) => _pruneStaleAndNotify());
  }

  Future<void> stopListening() async {
    _pruneTimer?.cancel();
    _pruneTimer = null;
    _listenSocket?.close();
    _listenSocket = null;
    _devices.clear();
  }

  void _pruneStaleAndNotify() {
    final cutoff = DateTime.now().subtract(staleAfter);
    _devices.removeWhere((_, d) => d.lastSeen.isBefore(cutoff));
    if (!_devicesController.isClosed) {
      _devicesController.add(_devices.values.toList());
    }
  }

  Future<void> dispose() async {
    await stopAnnouncing();
    await stopListening();
    await _devicesController.close();
  }
}
