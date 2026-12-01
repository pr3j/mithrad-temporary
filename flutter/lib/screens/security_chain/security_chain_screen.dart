import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/config_provider.dart';
import '../../vault/models/auth_chain.dart';
import '../../shared/widgets/mithrad_card.dart';

class SecurityChainScreen extends StatefulWidget {
  const SecurityChainScreen({super.key});

  @override
  State<SecurityChainScreen> createState() => _SecurityChainScreenState();
}

class _SecurityChainScreenState extends State<SecurityChainScreen> {
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final steps = auth.authChain.steps;

    return Scaffold(
      appBar: AppBar(
        title: Text('Auth Chain', style: AppTypography.textTheme.displaySmall),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add step',
            onPressed: () => _addStep(context),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Authentication Steps', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 8),
            Text(
              'Configure multi-step authentication. Steps are verified in order.',
              style: AppTypography.textTheme.bodySmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            if (steps.isEmpty)
              Expanded(
                child: Center(
                  child: Text('No auth steps configured.\nTap + to add one.',
                      textAlign: TextAlign.center,
                      style: AppTypography.textTheme.bodyMedium?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      )),
                ),
              )
            else
              Expanded(
                child: ReorderableListView.builder(
                  itemCount: steps.length,
                  onReorderItem: (oldIdx, newIdx) {
                    final updated = List<AuthStep>.from(steps);
                    final item = updated.removeAt(oldIdx);
                    updated.insert(newIdx, item);
                    final chain = AuthChain(steps: updated);
                    context.read<AuthProvider>().setAuthChain(chain);
                    context.read<AppConfig>().setAuthChain(chain);
                  },
                  itemBuilder: (_, i) => _StepCard(
                    key: ValueKey('step_$i'),
                    index: i,
                    kind: steps[i].kind,
                    onRemove: () {
                      final updated = List<AuthStep>.from(steps);
                      updated.removeAt(i);
                      final chain = AuthChain(steps: updated);
                      context.read<AuthProvider>().setAuthChain(chain);
                      context.read<AppConfig>().setAuthChain(chain);
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _addStep(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Add Auth Step', style: AppTypography.textTheme.displaySmall),
              const SizedBox(height: 16),
              for (final kind in StepKind.values) ...[
                ListTile(
                  leading: Icon(_iconForKind(kind), color: AppColors.copperSecurity),
                  title: Text(kind.name, style: AppTypography.textTheme.bodyMedium),
                  onTap: () {
                    final auth = context.read<AuthProvider>();
                    final config = context.read<AppConfig>();
                    final existing = List<AuthStep>.from(auth.authChain.steps);
                    existing.add(AuthStep(kind: kind, question: '', hash: '', saltHex: ''));
                    final chain = AuthChain(steps: existing);
                    auth.setAuthChain(chain);
                    config.setAuthChain(chain);
                    Navigator.pop(ctx);
                  },
                ),
                if (kind != StepKind.values.last) Divider(color: AppColors.outlineVariant),
              ],
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconForKind(StepKind k) => switch (k) {
    StepKind.password => Icons.lock_outline,
    StepKind.totp => Icons.timer_outlined,
  };
}

class _StepCard extends StatelessWidget {
  final int index;
  final StepKind kind;
  final VoidCallback onRemove;

  const _StepCard({super.key, required this.index, required this.kind, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MithradCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.drag_handle, color: AppColors.outline),
              const SizedBox(width: 8),
              CircleAvatar(
                radius: 14,
                backgroundColor: AppColors.copperSecurity.withValues(alpha: 0.2),
                child: Text('${index + 1}', style: AppTypography.textTheme.labelSmall?.copyWith(
                  color: AppColors.copperSecurity,
                )),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(kind.name, style: AppTypography.textTheme.bodyMedium),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.close, color: AppColors.error, size: 18),
                onPressed: onRemove,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
