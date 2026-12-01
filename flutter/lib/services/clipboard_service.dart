import 'dart:async';
import 'package:flutter/services.dart';

class ClipboardService {
  Timer? _clearTimer;
  final void Function()? onCleared;

  ClipboardService({this.onCleared});

  void copyWithAutoClear(String text, {Duration? duration}) {
    Clipboard.setData(ClipboardData(text: text));
    _clearTimer?.cancel();
    _clearTimer = Timer(duration ?? const Duration(seconds: 10), () {
      Clipboard.setData(const ClipboardData(text: ''));
      onCleared?.call();
    });
  }

  void cancelAutoClear() {
    _clearTimer?.cancel();
    _clearTimer = null;
  }

  void dispose() {
    _clearTimer?.cancel();
  }
}
