import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../crypto/crypto_service_provider.dart';
import '../../vault/models/auth_chain.dart';
import '../../vault/models/chaos.dart';

enum AuthStatus {
  uninitialized,
  locked,
  authenticating,
  unlocked,
}

class AuthProvider extends ChangeNotifier {
  AuthStatus _status = AuthStatus.uninitialized;
  bool _hasVault = false;
  bool _hasAuthChain = false;
  int _currentStep = 0;
  AuthChain _authChain = const AuthChain();
  String? _error;

  // Chaos engine
  ChaosEngine _chaosEngine = ChaosEngine();
  String _chaosSuffix = '';

  // Duress mode
  bool _isDuressMode = false;
  bool _duressDetected = false;

  // Auto-lock
  int _autoLockMinutes = 5;
  int _lastActivity = 0;
  Timer? _autoLockTimer;
  bool _ignoreNextPause = false;

  bool get hasDuressSuffix => _chaosSuffix.isNotEmpty;
  bool get isDuressMode => _isDuressMode;
  bool get duressDetected => _duressDetected;

  AuthStatus get status => _status;
  bool get hasVault => _hasVault;
  bool get hasAuthChain => _hasAuthChain;
  int get currentAuthStep => _currentStep;
  AuthChain get authChain => _authChain;
  String? get error => _error;
  bool get isLocked => _status == AuthStatus.locked;
  bool get isUnlocked => _status == AuthStatus.unlocked;
  int get totalSteps => _authChain.steps.length;
  bool get hasMoreSteps => _currentStep < totalSteps;
  bool get ignoreNextPause => _ignoreNextPause;

  void setIgnoreNextPause(bool ignore) {
    _ignoreNextPause = ignore;
  }

  // Chaos
  ChaosEngine get chaosEngine => _chaosEngine;
  bool get hasChaosSequence => _chaosEngine.hasSequence;
  bool get hasActiveChaos => _chaosEngine.isActive;
  bool get hasChaosStepsRemaining => _chaosEngine.isActive && _chaosEngine.stepsRemaining > 0;
  ChaosStep? get currentChaosStep => _chaosEngine.currentStep;
  String get chaosProgress =>
      '${_chaosEngine.currentIndex}/${_chaosEngine.sequence.length}';

  /// Start the auto-lock timer. Call after unlocking.
  void startAutoLockTimer([int? minutes]) {
    if (minutes != null) _autoLockMinutes = minutes;
    _lastActivity = DateTime.now().millisecondsSinceEpoch;
    _autoLockTimer?.cancel();
    if (_autoLockMinutes <= 0) return;
    _autoLockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_status != AuthStatus.unlocked) return;
      final elapsed = DateTime.now().millisecondsSinceEpoch - _lastActivity;
      if (elapsed >= _autoLockMinutes * 60000) {
        lock();
      }
    });
  }

  /// Record user activity to reset the auto-lock timer.
  void recordActivity() {
    if (_status == AuthStatus.unlocked) {
      _lastActivity = DateTime.now().millisecondsSinceEpoch;
    }
  }

  void stopAutoLockTimer() {
    _autoLockTimer?.cancel();
    _autoLockTimer = null;
  }

  Future<void> initialize({AuthChain? authChain, bool hasVault = true}) async {
    _hasVault = hasVault;
    if (authChain != null) {
      _authChain = authChain;
      _hasAuthChain = authChain.steps.isNotEmpty;
    }
    _status = AuthStatus.locked;
    notifyListeners();
  }

  void setChaosData({List<ChaosStep>? chaosSequence, String? chaosSuffix}) {
    if (chaosSequence != null) _chaosEngine = ChaosEngine(sequence: chaosSequence);
    if (chaosSuffix != null) _chaosSuffix = chaosSuffix;
  }

  /// Strips a configured duress suffix off the end of an entered password,
  /// if present. Callers should derive/attempt-decrypt with the returned
  /// `actual` password — never the raw input — and use `duress` to decide
  /// whether a successful decrypt should also trigger the chaos sequence.
  ({String actual, bool duress}) checkDuress(String input) {
    if (_chaosSuffix.isNotEmpty && input.endsWith(_chaosSuffix)) {
      return (actual: input.substring(0, input.length - _chaosSuffix.length), duress: true);
    }
    return (actual: input, duress: false);
  }

  /// Returns the remaining chaos steps if duress suffix is configured,
  /// otherwise null. The caller should fire these all at once.
  List<ChaosStep>? consumeChaosOnDuress() {
    if (!_chaosEngine.hasSequence || _chaosEngine.isCompleted) return null;
    return _chaosEngine.executeAll();
  }

  /// Call before starting an async unlock attempt so the UI can show its
  /// loading state; follow up with [completeUnlock] once the real
  /// (VaultProvider.unlock) result is known.
  void beginAuthenticating() {
    _status = AuthStatus.authenticating;
    _error = null;
    _duressDetected = false;
    notifyListeners();
  }

  /// Records the outcome of a real unlock attempt. The actual password
  /// check now happens in VaultProvider.unlock() — an AES-256-GCM decrypt
  /// either succeeds or it doesn't, there's no separate hash to compare
  /// and no length-based fallback that could accept a wrong password.
  ///
  /// [passwordCorrect] is the result of that decrypt attempt.
  /// [isDuress] is whether the entered password carried the duress suffix
  /// (only meaningful when [passwordCorrect] is true — a wrong password is
  /// always treated as duress-worthy so chaos still triggers on failure,
  /// matching the existing panic design).
  void completeUnlock({required bool passwordCorrect, bool isDuress = false}) {
    if (passwordCorrect) {
      _currentStep = 0;
      _status = AuthStatus.unlocked;
      _duressDetected = isDuress;
      _error = null;
      startAutoLockTimer(_autoLockMinutes);
    } else {
      _duressDetected = true;
      _error = 'Invalid password';
      _status = AuthStatus.locked;
    }
    notifyListeners();
  }

  /// Verifies an auth-chain step (password / TOTP) against the salted
  /// hash stored for it, instead of unconditionally passing. Used to
  /// also accept `passkey`/`securityKey` steps that trusted whichever
  /// screen called this to have already done a real hardware check --
  /// removed along with that feature entirely (see the class doc above)
  /// rather than left as an unconditional pass any caller could reach.
  Future<bool> verifyAuthStep(String answer) async {
    final step = _currentStep < _authChain.steps.length ? _authChain.steps[_currentStep] : null;
    final ok = step == null ? true : await _verifyStepAnswer(step, answer);

    if (ok) {
      _currentStep++;
      _error = null;
      if (!hasMoreSteps) {
        _status = AuthStatus.unlocked;
        startAutoLockTimer(_autoLockMinutes);
      }
    } else {
      _error = 'Incorrect answer';
    }
    notifyListeners();
    return ok;
  }

  Future<bool> _verifyStepAnswer(AuthStep step, String answer) async {
    switch (step.kind) {
      case StepKind.password:
      case StepKind.totp:
        // TODO(auth-chain): a TOTP step should verify a rolling 30s code
        // via CryptoService.totpCode, not a static salted hash like a
        // password/PIN/security-question step would. Treated the same as
        // 'password' for now — flagged, not silently assumed correct.
        if (step.hash.isEmpty || step.saltHex.isEmpty) return false;
        final crypto = CryptoServiceProvider.instance;
        final salt = _hexToBytes(step.saltHex);
        final hash = await crypto.sha256([...salt, ...answer.codeUnits]);
        return _bytesToHex(hash) == step.hash;
    }
  }

  static List<int> _hexToBytes(String hex) {
    final clean = hex.length.isOdd ? '0$hex' : hex;
    return [
      for (var i = 0; i < clean.length; i += 2)
        int.parse(clean.substring(i, i + 2), radix: 16),
    ];
  }

  static String _bytesToHex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  /// Fake unlock under duress — executes chaos silently and enters unlocked state
  /// with the fake tier data. The user sees a fully functional app with decoy data.
  void duressUnlock() {
    _isDuressMode = true;
    _duressDetected = false;
    _currentStep = 0;
    _status = AuthStatus.unlocked;
    _error = null;
    notifyListeners();
  }

  // Biometric/passkey unlock has been removed by design — password-only
  // is safer (and per your call, better) than layering an OS biometric
  // prompt or a passkey step on top. This used to leave enablePasskey/
  // hasPasskey in place "in case passkey infrastructure is still wanted
  // for something else" — that something else turned out to be the
  // auth-chain's passkey/securityKey step kinds, which had an
  // unconditional-pass verification (see the removed StepKind cases
  // above). Removed for real this pass, not left half-available.

  void setAuthChain(AuthChain chain) {
    _authChain = chain;
    _hasAuthChain = chain.steps.isNotEmpty;
    notifyListeners();
  }

  void setupVault(String password,
      {List<ChaosStep>? chaosSequence,
      List<AuthStep>? steps,
      String? chaosSuffix}) {
    _authChain = AuthChain(steps: steps ?? []);
    _chaosEngine = ChaosEngine(sequence: chaosSequence ?? []);
    _chaosSuffix = chaosSuffix ?? '';
    _hasVault = true;
    _hasAuthChain = _authChain.steps.isNotEmpty;
    _status = AuthStatus.unlocked;
    startAutoLockTimer(_autoLockMinutes);
    notifyListeners();
  }

  /// Call after a REAL recovery succeeds — either VaultProvider's
  /// backup+seedB restore or its recoverWithShares (Shamir) — to move
  /// auth status to unlocked. The two former stub methods that lived
  /// here (recoverWithSeedB/recoverWithShard) always returned true
  /// unconditionally, without any real recovery happening; removed
  /// rather than left as a trap for a future caller. The actual
  /// cryptographic recovery now lives entirely in VaultProvider, which
  /// only reaches this point on genuine success.
  void completeRecovery() {
    _status = AuthStatus.unlocked;
    _hasVault = true;
    _currentStep = 0;
    startAutoLockTimer(_autoLockMinutes);
    notifyListeners();
  }

  void lock() {
    _status = AuthStatus.locked;
    _currentStep = 0;
    _isDuressMode = false;
    _duressDetected = false;
    _chaosEngine.reset();
    stopAutoLockTimer();
    notifyListeners();
  }

  void reset() {
    stopAutoLockTimer();
    _status = AuthStatus.locked;
    _hasVault = false;
    _hasAuthChain = false;
    _currentStep = 0;
    _authChain = const AuthChain();
    _error = null;
    _isDuressMode = false;
    _chaosEngine = ChaosEngine();
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
