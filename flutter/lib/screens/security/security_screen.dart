import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../providers/security_provider.dart';
import '../../vault/models/tier.dart';
import '../../vault/providers/vault_provider.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../shared/widgets/mithrad_section_header.dart';

class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  int _lastEntryCount = -1;

  @override
  Widget build(BuildContext context) {
    final security = context.watch<SecurityProvider>();
    final vault = context.watch<VaultProvider>();
    final entries = vault.allEntries;
    if (entries.length != _lastEntryCount) {
      _lastEntryCount = entries.length;
      security.analyze(entries);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Security', style: AppTypography.textTheme.displaySmall),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MithradSectionHeader(
              label: 'Security Overview',
              description: 'Real-time assessment of vault security posture',
            ),
            const SizedBox(height: 20),
            // Score gauge card
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 80,
                          height: 80,
                          child: CustomPaint(
                            painter: _GaugePainter(security.report.overallScore / 100, _scoreColor(security.report.overallScore.round())),
                            child: Center(
                              child: Text(
                                '${security.report.overallScore.round()}',
                                style: AppTypography.textTheme.displayMedium?.copyWith(
                                  fontFamily: 'Oswald',
                                  color: _scoreColor(security.report.overallScore.round()),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _scoreLabel(security.report.overallScore.round()),
                                style: AppTypography.textTheme.labelLarge?.copyWith(
                                  color: _scoreColor(security.report.overallScore.round()),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${security.report.totalEntries} entries',
                                style: AppTypography.textTheme.bodySmall?.copyWith(
                                  color: AppColors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Recommendations
            if (security.report.recommendations.isNotEmpty) ...[
              const SizedBox(height: 24),
              MithradSectionHeader(label: 'Recommendations'),
              const SizedBox(height: 12),
              MithradCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: List.generate(security.report.recommendations.length, (i) {
                      final rec = security.report.recommendations[i];
                      return Padding(
                        padding: EdgeInsets.only(bottom: i < security.report.recommendations.length - 1 ? 12 : 0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 20, height: 20,
                              decoration: BoxDecoration(
                                color: AppColors.copperSecurity.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Text('${i + 1}', style: AppTypography.textTheme.labelSmall?.copyWith(
                                  color: AppColors.copperSecurity, fontWeight: FontWeight.bold,
                                )),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(rec, style: AppTypography.textTheme.bodySmall),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ],
            // Strength distribution
            const SizedBox(height: 24),
            MithradSectionHeader(label: 'Password Strength'),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _strengthBar('Excellent', security.report.strengthDist.excellent, security.report.strengthDist.total, AppColors.strengthExcellent),
                    const SizedBox(height: 8),
                    _strengthBar('Strong', security.report.strengthDist.strong, security.report.strengthDist.total, AppColors.strengthStrong),
                    const SizedBox(height: 8),
                    _strengthBar('Fair', security.report.strengthDist.fair, security.report.strengthDist.total, AppColors.strengthFair),
                    const SizedBox(height: 8),
                    _strengthBar('Weak', security.report.strengthDist.weak, security.report.strengthDist.total, AppColors.strengthWeak),
                    const SizedBox(height: 8),
                    _strengthBar('Very Weak', security.report.strengthDist.veryWeak, security.report.strengthDist.total, AppColors.strengthVeryWeak),
                  ],
                ),
              ),
            ),
            // Reuse
            const SizedBox(height: 24),
            MithradSectionHeader(label: 'Password Reuse'),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: security.report.reusedGroups.isEmpty
                    ? Text('No reused passwords detected.', style: AppTypography.textTheme.bodySmall?.copyWith(
                        color: AppColors.strengthStrong,
                      ))
                    : Column(
                        children: security.report.reusedGroups.map((g) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.charcoalSoft,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.strengthFair.withValues(alpha: 0.3)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Shared by ${g.entryIds.length} entries',
                                    style: AppTypography.textTheme.labelSmall?.copyWith(
                                      color: AppColors.strengthFair, fontWeight: FontWeight.bold,
                                    )),
                                const SizedBox(height: 4),
                                Text(g.entryTitles.join('  \u00b7  '),
                                    style: AppTypography.textTheme.bodySmall?.copyWith(
                                      color: AppColors.onSurfaceVariant,
                                    )),
                              ],
                            ),
                          ),
                        )).toList(),
                      ),
              ),
            ),
            // Expiry breakdown
            const SizedBox(height: 24),
            MithradSectionHeader(label: 'Password Expiry'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _expiryBox('Expired', '${security.report.expiryDist.expired}', AppColors.strengthVeryWeak)),
                const SizedBox(width: 8),
                Expanded(child: _expiryBox('Soon', '${security.report.expiryDist.expiringSoon}', AppColors.strengthWeak)),
                const SizedBox(width: 8),
                Expanded(child: _expiryBox('Healthy', '${security.report.expiryDist.healthy}', AppColors.strengthStrong)),
                const SizedBox(width: 8),
                Expanded(child: _expiryBox('None', '${security.report.expiryDist.untracked}', AppColors.onSurfaceVariant)),
              ],
            ),
            // Breach detection
            const SizedBox(height: 24),
            MithradSectionHeader(label: 'Breach Detection'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _expiryBox('Breached', '${security.report.breachDist.breached}', AppColors.strengthVeryWeak)),
                const SizedBox(width: 8),
                Expanded(child: _expiryBox('Clean', '${security.report.breachDist.clean}', AppColors.strengthStrong)),
                const SizedBox(width: 8),
                Expanded(child: _expiryBox('Unchecked', '${security.report.breachDist.unchecked}', AppColors.onSurfaceVariant)),
              ],
            ),
            if (security.report.breaches.isNotEmpty) ...[
              const SizedBox(height: 12),
              MithradCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: security.report.breaches.map((b) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber, color: AppColors.strengthVeryWeak, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text('${b.title} (${b.username})',
                                style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.strengthVeryWeak)),
                          ),
                        ],
                      ),
                    )).toList(),
                  ),
                ),
              ),
            ],
            // Security stats
            const SizedBox(height: 24),
            MithradSectionHeader(label: 'Security Stats'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _StatBox(label: 'TOTAL', value: '${security.report.totalEntries}', icon: Icons.vpn_key_outlined)),
                const SizedBox(width: 12),
                Expanded(child: _StatBox(label: 'BREACHED', value: '${security.report.compromisedPasswords}', icon: Icons.warning_amber, color: AppColors.strengthVeryWeak)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _StatBox(label: 'EXPIRED', value: '${security.report.expiredPasswords}', icon: Icons.timer_off_outlined, color: AppColors.strengthWeak)),
                const SizedBox(width: 12),
                Expanded(child: _StatBox(label: 'WEAK', value: '${security.report.weakPasswords}', icon: Icons.error_outline, color: AppColors.strengthVeryWeak)),
              ],
            ),
            const SizedBox(height: 24),
            MithradSectionHeader(label: 'Breakdown by Tier'),
            const SizedBox(height: 12),
            _BreakdownBar(label: 'LOW', count: security.report.entriesByTier[Tier.low] ?? 0, total: security.report.totalEntries, color: AppColors.strengthStrong),
            const SizedBox(height: 8),
            _BreakdownBar(label: 'MID', count: security.report.entriesByTier[Tier.mid] ?? 0, total: security.report.totalEntries, color: AppColors.strengthFair),
            const SizedBox(height: 8),
            _BreakdownBar(label: 'HIGH', count: security.report.entriesByTier[Tier.high] ?? 0, total: security.report.totalEntries, color: AppColors.strengthWeak),
          ],
        ),
      ),
    );
  }

  Widget _strengthBar(String label, int count, int total, Color color) {
    final fraction = total > 0 ? count / total : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTypography.textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.bold)),
            Text('$count', style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant)),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction,
            backgroundColor: AppColors.charcoalSoft,
            valueColor: AlwaysStoppedAnimation(color),
            minHeight: 6,
          ),
        ),
      ],
    );
  }

  Widget _expiryBox(String label, String value, Color color) {
    return MithradCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          children: [
            Text(value, style: AppTypography.textTheme.labelLarge?.copyWith(
              color: color, fontWeight: FontWeight.bold, fontFamily: 'Oswald',
            )),
            Text(label.toUpperCase(), style: AppTypography.textTheme.labelSmall?.copyWith(
              color: AppColors.onSurfaceVariant, fontSize: 9,
            )),
          ],
        ),
      ),
    );
  }

  String _scoreLabel(int s) {
    if (s >= 80) return 'EXCELLENT';
    if (s >= 60) return 'GOOD';
    if (s >= 40) return 'FAIR';
    if (s >= 20) return 'POOR';
    return 'CRITICAL';
  }

  Color _scoreColor(int s) {
    if (s >= 80) return AppColors.strengthExcellent;
    if (s >= 60) return AppColors.strengthStrong;
    if (s >= 40) return AppColors.strengthFair;
    if (s >= 20) return AppColors.strengthWeak;
    return AppColors.strengthVeryWeak;
  }
}

class _GaugePainter extends CustomPainter {
  final double fraction;
  final Color color;

  _GaugePainter(this.fraction, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(4, 4, size.width - 8, (size.height - 8) * 2);
    final bgPaint = Paint()
      ..color = AppColors.charcoalSoft
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;
    canvas.drawArc(rect, pi, pi, false, bgPaint);

    final fgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, pi, pi * fraction.clamp(0.0, 1.0), false, fgPaint);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) => old.fraction != fraction || old.color != color;
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  const _StatBox({required this.label, required this.value, required this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    return MithradCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, color: color ?? AppColors.copperSecurity, size: 28),
            const SizedBox(height: 8),
            Text(value, style: AppTypography.textTheme.displayMedium?.copyWith(
              fontFamily: 'Oswald', color: color ?? AppColors.copperSecurity,
            )),
            Text(label, style: AppTypography.textTheme.labelSmall?.copyWith(
              color: AppColors.onSurfaceVariant, letterSpacing: 0.1,
            )),
          ],
        ),
      ),
    );
  }
}

class _BreakdownBar extends StatelessWidget {
  final String label;
  final int count;
  final int total;
  final Color color;

  const _BreakdownBar({required this.label, required this.count, required this.total, required this.color});

  @override
  Widget build(BuildContext context) {
    final fraction = total > 0 ? count / total : 0.0;
    return MithradCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              child: Text(label, style: AppTypography.textTheme.labelSmall?.copyWith(
                color: color, fontWeight: FontWeight.bold,
              )),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: fraction,
                  backgroundColor: AppColors.charcoalSoft,
                  valueColor: AlwaysStoppedAnimation(color),
                  minHeight: 8,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text('$count', style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurface)),
          ],
        ),
      ),
    );
  }
}
