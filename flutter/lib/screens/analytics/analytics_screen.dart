import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/models/entry.dart';
import '../../vault/providers/vault_provider.dart';

int _calcSecurityScore(List<Entry> entries) {
  if (entries.isEmpty) return 0;
  int score = 0;
  final totpRatio = entries.where((e) => e.hasTotp).length / entries.length;
  score += (totpRatio * 30).round();
  final strongPw = entries.where((e) => e.password.ciphertext.length >= 12).length;
  score += ((strongPw / entries.length) * 40).round();
  score += entries.where((e) => e.favorite).isNotEmpty ? 10 : 0;
  score += entries.where((e) => e.breachCheckedAt != null).length > 0 ? 10 : 0;
  score += entries.length > 5 ? 10 : entries.length * 2;
  return score.clamp(0, 100);
}

class AnalyticsScreen extends StatelessWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultProvider>();
    final entries = vault.allEntries;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final thirtyDaysAgo = now - 30 * 86400;

    final total = entries.length;
    final recentAdded = entries.where((e) => e.createdAt >= thirtyDaysAgo).length;
    final breachChecked = entries.where((e) => e.breachCheckedAt != null).length;
    final hasTotp = entries.where((e) => e.hasTotp).length;
    final byTier = {
      for (final t in ['Low', 'Mid', 'High'])
        t: entries.where((e) => e.tier.name == t.toLowerCase()).length,
    };
    final favorites = entries.where((e) => e.favorite).length;

    int weakPasswords = 0;
    for (final e in entries) {
      if (e.password.ciphertext.length < 8) weakPasswords++;
    }

    return Scaffold(
      appBar: AppBar(title: Text('Analytics', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            Text('Usage Overview', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            _StatCard(label: 'Total Entries', value: '$total', icon: Icons.vpn_key_outlined),
            _StatCard(label: 'Entries Added (30d)', value: '$recentAdded', icon: Icons.add_circle_outline),
            _StatCard(label: 'Favorites', value: '$favorites', icon: Icons.star_outline),
            _StatCard(label: 'TOTP Enabled', value: '$hasTotp', icon: Icons.timer_outlined),
            _StatCard(label: 'Breach Checked', value: '$breachChecked', icon: Icons.shield_outlined),
            _StatCard(label: 'Weak Passwords (<8 chars)', value: '$weakPasswords', icon: Icons.warning_amber_outlined),
            const SizedBox(height: 24),

            Text('Tier Distribution', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            ...byTier.entries.map((e) => _StatCard(
              label: '${e.key} Security',
              value: '${e.value}',
              icon: e.key == 'Low' ? Icons.lock_outline : e.key == 'Mid' ? Icons.lock : Icons.lock_outlined,
            )),
            const SizedBox(height: 24),

            Text('Activity', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Security Score: ${_calcSecurityScore(entries)}/100',
                      style: AppTypography.textTheme.bodyMedium?.copyWith(
                        color: AppColors.copperSecurity,
                      )),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: _calcSecurityScore(entries) / 100,
                      backgroundColor: AppColors.outlineVariant,
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.copperSecurity),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _StatCard({required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MithradCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: AppColors.copperSecurity, size: 24),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: AppTypography.textTheme.bodyMedium)),
              Text(value, style: AppTypography.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.copperSecurity,
              )),
            ],
          ),
        ),
      ),
    );
  }
}