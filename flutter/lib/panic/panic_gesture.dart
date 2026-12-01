import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

/// Deliberately more than one gesture type, and each one has a tunable
/// parameter — per your spec, an observer shouldn't be able to assume
/// "it's always a long-press" and shouldn't be able to guess the exact
/// duration/count/pattern even if they guess the type.
enum PanicGestureType { holdButton, tapSequence, cornerSwipeSequence }

enum ScreenCorner { topLeft, topRight, bottomLeft, bottomRight }

class PanicGestureConfig {
  final PanicGestureType type;

  /// holdButton: how long to hold, in ms.
  final int holdDurationMs;

  /// tapSequence: how many taps, and the max gap allowed between
  /// consecutive taps before the sequence resets.
  final int tapCount;
  final int tapMaxIntervalMs;

  /// cornerSwipeSequence: the ordered sequence of corners to touch.
  final List<ScreenCorner> cornerSequence;

  const PanicGestureConfig({
    this.type = PanicGestureType.holdButton,
    this.holdDurationMs = 3000,
    this.tapCount = 5,
    this.tapMaxIntervalMs = 600,
    this.cornerSequence = const [ScreenCorner.topLeft, ScreenCorner.bottomRight],
  });

  PanicGestureConfig copyWith({
    PanicGestureType? type,
    int? holdDurationMs,
    int? tapCount,
    int? tapMaxIntervalMs,
    List<ScreenCorner>? cornerSequence,
  }) => PanicGestureConfig(
        type: type ?? this.type,
        holdDurationMs: holdDurationMs ?? this.holdDurationMs,
        tapCount: tapCount ?? this.tapCount,
        tapMaxIntervalMs: tapMaxIntervalMs ?? this.tapMaxIntervalMs,
        cornerSequence: cornerSequence ?? this.cornerSequence,
      );

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'hold_ms': holdDurationMs,
        'tap_count': tapCount,
        'tap_interval_ms': tapMaxIntervalMs,
        'corners': cornerSequence.map((c) => c.name).toList(),
      };

  factory PanicGestureConfig.fromJson(Map<String, dynamic> json) => PanicGestureConfig(
        type: PanicGestureType.values.byName(json['type'] as String? ?? 'holdButton'),
        holdDurationMs: json['hold_ms'] as int? ?? 3000,
        tapCount: json['tap_count'] as int? ?? 5,
        tapMaxIntervalMs: json['tap_interval_ms'] as int? ?? 600,
        cornerSequence: (json['corners'] as List<dynamic>? ?? ['topLeft', 'bottomRight'])
            .map((c) => ScreenCorner.values.byName(c as String))
            .toList(),
      );

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/panic_gesture_config.json');
  }

  static Future<PanicGestureConfig> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return const PanicGestureConfig();
      return PanicGestureConfig.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
    } catch (_) {
      return const PanicGestureConfig();
    }
  }

  Future<void> save() async {
    final file = await _file();
    await file.writeAsString(jsonEncode(toJson()));
  }
}
