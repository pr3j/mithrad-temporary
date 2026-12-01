import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../vault/models/entry.dart';
import '../../vault/models/tier.dart';

class EntryCard extends StatelessWidget {
  final EntrySummary entry;
  final VoidCallback onTap;

  const EntryCard({super.key, required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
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
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              _iconForKind(entry.entryKind),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      style: AppTypography.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.username.isNotEmpty ? entry.username : entry.url,
                      style: AppTypography.textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (entry.favorite)
                const Icon(Icons.star, color: AppColors.copperSecurity, size: 18),
              if (entry.hasTotp) ...[
                const SizedBox(width: 4),
                Icon(Icons.timer_outlined, color: AppColors.secondary, size: 18),
              ],
              const SizedBox(width: 4),
              _tierBadge(entry.tier),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, color: AppColors.outline, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Color? _colorFromHex(String? hex) {
    if (hex == null) return null;
    try { return Color(int.parse(hex)); } catch (_) { return null; }
  }

  Widget _iconForKind(EntryKind kind) {
    final bg = _colorFromHex(entry.bgColor) ?? AppColors.copperSecurity.withValues(alpha: 0.15);
    if (entry.emoji != null && entry.emoji!.isNotEmpty) {
      return Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(entry.emoji!, style: const TextStyle(fontSize: 22)),
      );
    }
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        switch (kind) {
          EntryKind.login => Icons.vpn_key_outlined,
          EntryKind.creditCard => Icons.credit_card_outlined,
          EntryKind.identity => Icons.badge_outlined,
          EntryKind.sshKey => Icons.terminal_outlined,
          EntryKind.secureNote => Icons.note_outlined,
          EntryKind.folder => Icons.folder_outlined,
        },
        color: AppColors.copperSecurity,
        size: 24,
      ),
    );
  }

  Widget _tierBadge(Tier tier) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: switch (tier) {
          Tier.low => AppColors.error.withValues(alpha: 0.2),
          Tier.mid => AppColors.copperSecurity.withValues(alpha: 0.2),
          Tier.high => AppColors.secondary.withValues(alpha: 0.2),
        },
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        tier.label,
        style: AppTypography.textTheme.labelSmall?.copyWith(
          fontSize: 10,
          color: switch (tier) {
            Tier.low => AppColors.error,
            Tier.mid => AppColors.copperSecurity,
            Tier.high => AppColors.secondary,
          },
        ),
      ),
    );
  }
}
