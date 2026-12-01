enum ChaosStep {
  unlockLow,
  unlockMid,
  unlockHigh,
  wipeLow,
  wipeMid,
  wipeHigh,
  swapHighLow,
  swapHighMid,
  swapLowMid;

  String get label {
    switch (this) {
      case ChaosStep.unlockLow: return 'Unlock Low';
      case ChaosStep.unlockMid: return 'Unlock Mid';
      case ChaosStep.unlockHigh: return 'Unlock High';
      case ChaosStep.wipeLow: return 'Wipe Low';
      case ChaosStep.wipeMid: return 'Wipe Mid';
      case ChaosStep.wipeHigh: return 'Wipe High';
      case ChaosStep.swapHighLow: return 'Swap High ↔ Low';
      case ChaosStep.swapHighMid: return 'Swap High ↔ Mid';
      case ChaosStep.swapLowMid: return 'Swap Low ↔ Mid';
    }
  }

  IconType get icon => switch (this) {
    ChaosStep.unlockLow
    || ChaosStep.unlockMid
    || ChaosStep.unlockHigh => IconType.unlock,
    ChaosStep.wipeLow
    || ChaosStep.wipeMid
    || ChaosStep.wipeHigh => IconType.wipe,
    ChaosStep.swapHighLow
    || ChaosStep.swapHighMid
    || ChaosStep.swapLowMid => IconType.swap,
  };

  static ChaosStep fromString(String s) {
    for (final step in ChaosStep.values) {
      if (step.name == s) return step;
    }
    return ChaosStep.unlockLow;
  }
}

enum IconType { unlock, wipe, swap }

class ChaosEngine {
  final List<ChaosStep> sequence;
  int _currentIndex;
  bool _completed;

  ChaosEngine({this.sequence = const []})
      : _currentIndex = 0,
        _completed = false;

  int get currentIndex => _currentIndex;
  bool get hasSequence => sequence.isNotEmpty;
  bool get isActive => sequence.isNotEmpty && !_completed;
  bool get isCompleted => _completed;
  int get stepsRemaining => sequence.length - _currentIndex;
  ChaosStep? get currentStep =>
      isActive && _currentIndex < sequence.length ? sequence[_currentIndex] : null;

  void reset() {
    _currentIndex = 0;
    _completed = false;
  }

  List<ChaosStep> executeAll() {
    if (_completed || sequence.isEmpty) return [];
    final remaining = sequence.sublist(_currentIndex);
    _currentIndex = sequence.length;
    _completed = true;
    return remaining;
  }

  Map<String, dynamic> toJson() => {
        'sequence': sequence.map((s) => s.name).toList(),
        'currentIndex': _currentIndex,
        'completed': _completed,
      };

  factory ChaosEngine.fromJson(Map<String, dynamic> json) {
    final engine = ChaosEngine(
      sequence: (json['sequence'] as List<dynamic>?)
              ?.map((s) => ChaosStep.fromString(s as String))
              .toList() ?? [],
    );
    engine._currentIndex = json['currentIndex'] as int? ?? 0;
    engine._completed = json['completed'] as bool? ?? false;
    return engine;
  }
}
