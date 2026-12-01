import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

class MithradCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  const MithradCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final card = Card(
      color: Theme.of(context).brightness == Brightness.dark
          ? AppColors.charcoalSoft
          : AppColors.surfaceContainerLight,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppColors.outlineVariant
              : AppColors.onSurfaceLight.withValues(alpha: 0.1),
          width: 1,
        ),
      ),
      child: padding != null
          ? Padding(padding: padding!, child: child)
          : child,
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: card,
      );
    }

    return card;
  }
}
