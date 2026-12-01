import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

class MithradSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const MithradSwitch({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged?.call(!value),
      child: Container(
        width: 44,
        height: 24,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: value ? AppColors.copperSecurity : AppColors.charcoalSoft,
          border: Border.all(
            color: value ? AppColors.copperSecurity : AppColors.outlineVariant,
          ),
        ),
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 200),
              left: value ? 22 : 2,
              top: 2,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: value ? AppColors.offBlack : AppColors.onSurface,
                  border: Border.all(
                    color: value ? AppColors.copperSecurity : AppColors.outline,
                    width: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
