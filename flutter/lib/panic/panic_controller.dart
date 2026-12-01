import 'package:flutter/foundation.dart';
import 'panic_gesture.dart';

/// Owns whether the UI is currently hidden after a failed unlock, and
/// evaluates whatever gesture is configured to bring it back. Kept
/// completely separate from the duress-suffix/chaos-wipe path — this is
/// the non-destructive response (wrong password, try again unnoticed);
/// duress is the destructive one (see unlock_screen.dart).
class PanicHideController extends ChangeNotifier {
  bool _isHidden = false;
  PanicGestureConfig _config = const PanicGestureConfig();

  /// Set by whoever calls [hide] — runs once, right after [reveal]
  /// succeeds. This is how the wrong-password flow gets from "gesture
  /// completed" back to "now show the decoy vault" without PanicHideOverlay
  /// (which sits above the Navigator) needing to navigate itself.
  Future<void> Function()? _onRevealed;

  bool get isHidden => _isHidden;
  PanicGestureConfig get config => _config;

  Future<void> loadConfig() async {
    _config = await PanicGestureConfig.load();
    notifyListeners();
  }

  Future<void> setConfig(PanicGestureConfig config) async {
    _config = config;
    await config.save();
    notifyListeners();
  }

  void hide({Future<void> Function()? onRevealed}) {
    _isHidden = true;
    _onRevealed = onRevealed;
    _resetGestureState();
    notifyListeners();
  }

  void reveal() {
    _isHidden = false;
    _resetGestureState();
    notifyListeners();
    final callback = _onRevealed;
    _onRevealed = null;
    if (callback != null) callback();
  }

  // --- holdButton: press and hold anywhere on the hidden screen ---
  DateTime? _holdStart;

  void onHoldStart() {
    if (_config.type != PanicGestureType.holdButton) return;
    _holdStart = DateTime.now();
  }

  void onHoldEnd() {
    if (_config.type != PanicGestureType.holdButton || _holdStart == null) return;
    final elapsed = DateTime.now().difference(_holdStart!).inMilliseconds;
    _holdStart = null;
    if (elapsed >= _config.holdDurationMs) reveal();
  }

  // --- tapSequence: N taps anywhere, each within the configured gap ---
  final List<DateTime> _taps = [];

  void onTap() {
    if (_config.type != PanicGestureType.tapSequence) return;
    final now = DateTime.now();
    if (_taps.isNotEmpty && now.difference(_taps.last).inMilliseconds > _config.tapMaxIntervalMs) {
      _taps.clear();
    }
    _taps.add(now);
    if (_taps.length >= _config.tapCount) {
      _taps.clear();
      reveal();
    }
  }

  // --- cornerSwipeSequence: touch the configured corners in order ---
  final List<ScreenCorner> _corners = [];

  void onCornerTouched(ScreenCorner corner) {
    if (_config.type != PanicGestureType.cornerSwipeSequence) return;
    _corners.add(corner);
    while (_corners.length > _config.cornerSequence.length) {
      _corners.removeAt(0);
    }
    if (_corners.length == _config.cornerSequence.length && _sequenceMatches()) {
      _corners.clear();
      reveal();
    }
  }

  bool _sequenceMatches() {
    for (var i = 0; i < _corners.length; i++) {
      if (_corners[i] != _config.cornerSequence[i]) return false;
    }
    return true;
  }

  void _resetGestureState() {
    _holdStart = null;
    _taps.clear();
    _corners.clear();
  }
}
