import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../sync/sync_service.dart';

/// Joining-device screen: scans the admin's QR code, then completes the
/// pairing handshake over the LAN (see SyncService.pairUsingScannedQr).
///
/// VERIFIED against pub.dev directly (fetched, not guessed): the
/// pinned `mobile_scanner: ^6.0.0` genuinely does still support a bare
/// `MobileScanner(onDetect: ...)` with no controller -- the "controller
/// is now required" breaking change some v5.0.0 release notes mention
/// was reverted in 5.1.0, well before 6.0.0. But the CURRENT official
/// usage docs for 6.0.11 (the version actually resolvable under this
/// pin) recommend a different, more involved pattern: an explicit
/// MobileScannerController, a WidgetsBindingObserver to pause/resume the
/// camera on app background/foreground, and explicit disposal -- none of
/// which the previous version of this screen did. That's not a
/// hypothetical nitpick: leaving the camera running while the app is
/// backgrounded is a real battery/resource concern on a screen the user
/// might background mid-pairing (e.g. to switch to the admin device),
/// and skipping controller.dispose() risks a resource leak every time
/// this screen is left. Rewritten to match the documented pattern
/// exactly, field-by-field.
class PairingScanScreen extends StatefulWidget {
  final String displayName;
  const PairingScanScreen({super.key, required this.displayName});

  @override
  State<PairingScanScreen> createState() => _PairingScanScreenState();
}

class _PairingScanScreenState extends State<PairingScanScreen> with WidgetsBindingObserver {
  final MobileScannerController _controller = MobileScannerController();
  StreamSubscription<BarcodeCapture>? _subscription;

  bool _handling = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscription = _controller.barcodes.listen(_onDetect);
    unawaited(_controller.start());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permission dialogs can trigger lifecycle changes before the
    // controller is ready -- mirrors the documented guard exactly.
    if (!_controller.value.hasCameraPermission) return;

    switch (state) {
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        return;
      case AppLifecycleState.resumed:
        _subscription = _controller.barcodes.listen(_onDetect);
        unawaited(_controller.start());
      case AppLifecycleState.inactive:
        unawaited(_subscription?.cancel());
        _subscription = null;
        unawaited(_controller.stop());
    }
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handling) return;
    final raw = capture.barcodes.isNotEmpty ? capture.barcodes.first.rawValue : null;
    if (raw == null) return;

    setState(() { _handling = true; _error = null; });
    final ok = await SyncService.instance.pairUsingScannedQr(raw, displayName: widget.displayName);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        _handling = false;
        _error = 'Pairing failed -- code may be expired, or the admin device isn\'t reachable on this network.';
      });
    }
  }

  @override
  Future<void> dispose() async {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    _subscription = null;
    super.dispose();
    await _controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Scan Pairing Code', style: AppTypography.textTheme.displaySmall)),
      body: Stack(
        children: [
          MobileScanner(controller: _controller),
          if (_handling)
            Container(
              color: Colors.black54,
              child: const Center(child: CircularProgressIndicator()),
            ),
          if (_error != null)
            Positioned(
              left: 16, right: 16, bottom: 32,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
                ),
                child: Text(_error!, style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.error)),
              ),
            ),
        ],
      ),
    );
  }
}
