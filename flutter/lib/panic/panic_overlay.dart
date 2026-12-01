import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_colors.dart';
import 'panic_controller.dart';
import 'panic_gesture.dart';

/// Wraps a screen; when the controller says "hidden", shows a blank cover
/// instead of [child] and listens for whatever gesture is configured to
/// bring it back. The cover is deliberately featureless — matching the
/// active theme's plain surface color, no text, no logo, nothing that
/// identifies this as a security app mid-lockout. Anything distinctive
/// here would be exactly what an observer learns to recognize.
class PanicHideOverlay extends StatelessWidget {
  final Widget child;

  const PanicHideOverlay({super.key, required this.child});

  static const _cornerThreshold = 72.0;

  @override
  Widget build(BuildContext context) {
    final panic = context.watch<PanicHideController>();

    // Re-sync AppColors' brightness flag to the ACTUALLY resolved active
    // theme here, downstream of MaterialApp evaluating both theme: and
    // darkTheme: (which always runs buildTheme(true) last, leaving the
    // flag stuck on dark regardless of themeMode — see main.dart). This
    // runs on every app-level rebuild, before any routed screen content
    // builds beneath it, so every AppColors.xxx getter call in a screen
    // reads the correct brightness. Still a global-mutable-flag pattern
    // under the hood, not a fully robust one (see conversation) — this is
    // the minimal correct fix, not a redesign of AppColors itself.
    AppColors.setBrightness(Theme.of(context).brightness);

    if (!panic.isHidden) return child;

    final config = panic.config;
    final bg = Theme.of(context).colorScheme.surface;

    Widget gestureArea;
    switch (config.type) {
      case PanicGestureType.holdButton:
        gestureArea = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPressStart: (_) => panic.onHoldStart(),
          onLongPressEnd: (_) => panic.onHoldEnd(),
          onLongPressCancel: () => panic.onHoldEnd(),
          child: Container(color: bg),
        );
        break;
      case PanicGestureType.tapSequence:
        gestureArea = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: panic.onTap,
          child: Container(color: bg),
        );
        break;
      case PanicGestureType.cornerSwipeSequence:
        gestureArea = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) {
            final size = MediaQuery.of(context).size;
            final corner = _nearestCorner(details.globalPosition, size);
            if (corner != null) panic.onCornerTouched(corner);
          },
          child: Container(color: bg),
        );
        break;
    }

    return Scaffold(
      backgroundColor: bg,
      body: SizedBox.expand(child: gestureArea),
    );
  }

  static ScreenCorner? _nearestCorner(Offset pos, Size screen) {
    final nearLeft = pos.dx <= _cornerThreshold;
    final nearRight = pos.dx >= screen.width - _cornerThreshold;
    final nearTop = pos.dy <= _cornerThreshold;
    final nearBottom = pos.dy >= screen.height - _cornerThreshold;

    if (nearTop && nearLeft) return ScreenCorner.topLeft;
    if (nearTop && nearRight) return ScreenCorner.topRight;
    if (nearBottom && nearLeft) return ScreenCorner.bottomLeft;
    if (nearBottom && nearRight) return ScreenCorner.bottomRight;
    return null;
  }
}
