import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../vault/models/entry.dart';

class EntryTypePickerScreen extends StatelessWidget {
  final void Function(EntryKind kind)? onSelected;

  const EntryTypePickerScreen({super.key, this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('New Entry', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text('Choose entry type', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 24),
            Expanded(
              child: GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.2,
                children: EntryKind.values.map((kind) => _TypeCard(
                  kind: kind,
                  onTap: () {
                    onSelected?.call(kind);
                    Navigator.pop(context, kind);
                  },
                )).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeCard extends StatelessWidget {
  final EntryKind kind;
  final VoidCallback onTap;

  const _TypeCard({required this.kind, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceContainer,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(_iconForKind(kind), color: AppColors.copperSecurity, size: 36),
              const SizedBox(height: 8),
              Text(kind.label, style: AppTypography.textTheme.bodyMedium,
                  textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconForKind(EntryKind k) => switch (k) {
    EntryKind.login => Icons.vpn_key_outlined,
    EntryKind.creditCard => Icons.credit_card_outlined,
    EntryKind.identity => Icons.badge_outlined,
    EntryKind.sshKey => Icons.terminal_outlined,
    EntryKind.secureNote => Icons.note_outlined,
    EntryKind.folder => Icons.folder_outlined,
  };
}
