import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/models/entry.dart';
import '../../vault/providers/vault_provider.dart';

class EntryHistoryScreen extends StatelessWidget {
  final String entryId;

  const EntryHistoryScreen({super.key, required this.entryId});

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultProvider>();
    final entry = vault.allEntries.where((e) => e.id == entryId).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: Text('Entry History', style: AppTypography.textTheme.displaySmall)),
      body: entry == null || entry.history.isEmpty
          ? const Center(child: Text('No history available'))
          : ListView.builder(
              padding: const EdgeInsets.all(24),
              itemCount: entry.history.length,
              itemBuilder: (_, i) {
                final record = entry.history[i];
                return _HistoryItem(record: record);
              },
            ),
    );
  }
}

class _HistoryItem extends StatelessWidget {
  final HistoryRecord record;

  const _HistoryItem({required this.record});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MithradCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.history, color: AppColors.copperSecurity, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(record.field, style: AppTypography.textTheme.bodyMedium),
                    const SizedBox(height: 4),
                    Text(_formatDate(record.timestamp),
                        style: AppTypography.textTheme.labelSmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                        )),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text('Old: ', style: AppTypography.textTheme.labelSmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                        )),
                        Text(record.oldValue.name, style: AppTypography.textTheme.labelSmall),
                        const SizedBox(width: 16),
                        Text('New: ', style: AppTypography.textTheme.labelSmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                        )),
                        Text(record.newValue.name, style: AppTypography.textTheme.labelSmall),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(int timestamp) {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
