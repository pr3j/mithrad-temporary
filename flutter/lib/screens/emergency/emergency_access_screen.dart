import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/providers/vault_provider.dart';

/// This screen used to be a "trusted contacts" feature that didn't
/// actually work — contacts lived in ephemeral widget state (gone on
/// navigating away) and "granting access" created a vault entry holding
/// a hardcoded placeholder string, not real encrypted data or real
/// access for anyone. Replaced with the real thing the route name
/// describes: Shamir-based emergency recovery, matching the desktop
/// app's setup_emergency_access — see recovery_screen.dart for the
/// matching recovery side.
class EmergencyAccessScreen extends StatefulWidget {
  const EmergencyAccessScreen({super.key});

  @override
  State<EmergencyAccessScreen> createState() => _EmergencyAccessScreenState();
}

class _EmergencyAccessScreenState extends State<EmergencyAccessScreen> {
  int _threshold = 2;
  int _total = 3;
  bool _loading = true;
  bool _configured = false;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    final vault = context.read<VaultProvider>();
    setState(() {
      _configured = vault.hasEmergencyAccessConfigured;
      _threshold = vault.emergencyThreshold ?? 2;
      _total = vault.emergencyTotal ?? 3;
      _loading = false;
    });
  }

  Future<void> _setup() async {
    final vault = context.read<VaultProvider>();
    if (!vault.hasRealVault) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unlock the real vault first')),
      );
      return;
    }
    final shares = await vault.setupEmergencyAccess(threshold: _threshold, total: _total);
    if (shares == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to set up emergency access')),
        );
      }
      return;
    }
    if (mounted) {
      await _showShares(shares);
      await _loadStatus();
    }
  }

  Future<void> _showShares(List<String> shares) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Your Recovery Shares', style: AppTypography.textTheme.displaySmall),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Shown exactly once. Any $_threshold of these $_total recover '
                'your vault without your password — keep them separate from '
                'each other and from this device.',
                style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < shares.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          'Share ${i + 1}: ${shares[i]}',
                          style: AppTypography.textTheme.labelSmall?.copyWith(fontFamily: 'monospace'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy, size: 16),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: shares[i]));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Share ${i + 1} copied')),
                          );
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('I\'ve saved these'),
          ),
        ],
      ),
    );
  }

  Future<void> _clear() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Turn off emergency access?'),
        content: const Text('Your existing recovery shares will stop working.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Turn off'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await context.read<VaultProvider>().clearEmergencyAccess();
    await _loadStatus();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Emergency Access', style: AppTypography.textTheme.displaySmall)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: ListView(
                children: [
                  MithradCard(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(
                            _configured ? Icons.verified_user_outlined : Icons.emergency_outlined,
                            color: AppColors.copperSecurity, size: 48,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _configured ? 'Emergency Access Configured' : 'Shamir Recovery',
                            style: AppTypography.textTheme.displayMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _configured
                                ? 'Any $_threshold of your $_total recovery shares can '
                                  'restore this vault without your password.'
                                : 'Split a recovery key into pieces — any threshold of them '
                                  'reconstructs access without your master password. Give '
                                  'shares to people or places you trust, separately.',
                            textAlign: TextAlign.center,
                            style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (!_configured) ...[
                    MithradCard(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Shares needed to recover: $_threshold', style: AppTypography.textTheme.bodyMedium),
                            Slider(
                              value: _threshold.toDouble(),
                              min: 2, max: _total.toDouble(), divisions: (_total - 2).clamp(1, 8),
                              activeColor: AppColors.copperSecurity,
                              onChanged: (v) => setState(() => _threshold = v.round().clamp(2, _total)),
                            ),
                            Text('Total shares created: $_total', style: AppTypography.textTheme.bodyMedium),
                            Slider(
                              value: _total.toDouble(),
                              min: 2, max: 10, divisions: 8,
                              activeColor: AppColors.copperSecurity,
                              onChanged: (v) => setState(() {
                                _total = v.round();
                                if (_threshold > _total) _threshold = _total;
                              }),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _setup,
                        icon: const Icon(Icons.hub_outlined),
                        label: Text('Generate $_total shares (need $_threshold to recover)'),
                      ),
                    ),
                  ] else ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _clear,
                        icon: Icon(Icons.block, color: AppColors.error),
                        label: const Text('Turn off emergency access'),
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
