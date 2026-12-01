import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../providers/config_provider.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/models/access_policy.dart';
import '../../vault/models/tier.dart';
import '../../vault/providers/vault_provider.dart';

/// The single real screen for per-tier PIN locking + daily access time
/// windows. Everything here reads/writes VaultProvider's persisted
/// AccessPolicy -- nothing local/ephemeral. (ParentalControlsScreen used
/// to duplicate this with its own fake, non-persisted copy; that's been
/// removed in favor of linking here.)
class TierAccessScreen extends StatelessWidget {
  const TierAccessScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultProvider>();
    final config = context.watch<AppConfig>();

    return Scaffold(
      appBar: AppBar(title: Text('Tier Access', style: AppTypography.textTheme.displaySmall)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Access Policies', style: AppTypography.textTheme.bodyLarge?.copyWith(
            color: AppColors.copperSecurity,
          )),
          const SizedBox(height: 4),
          Text('A locked tier hides its entry list behind a PIN.',
              style: AppTypography.textTheme.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              )),
          const SizedBox(height: 12),
          for (final tier in Tier.values) ...[
            _TierCard(tier: tier, vault: vault, count: vault.allEntries.where((e) => e.tier == tier).length),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 24),
          Text('Inactivity Auto-Lock', style: AppTypography.textTheme.bodyLarge?.copyWith(
            color: AppColors.copperSecurity,
          )),
          const SizedBox(height: 4),
          Text('Locks the whole app after a period with no activity -- separate from the per-tier PINs above.',
              style: AppTypography.textTheme.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              )),
          const SizedBox(height: 12),
          MithradCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.timer_outlined, color: AppColors.copperSecurity),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Lock after inactivity', style: AppTypography.textTheme.bodyMedium),
                  ),
                  DropdownButton<int>(
                    value: config.autoLockMinutes,
                    dropdownColor: AppColors.surfaceContainer,
                    underline: const SizedBox(),
                    items: [1, 5, 15, 30, 60].map((m) => DropdownMenuItem(
                      value: m,
                      child: Text('${m}min', style: AppTypography.textTheme.labelSmall),
                    )).toList(),
                    onChanged: (v) {
                      if (v != null) config.setAutoLockMinutes(v);
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TierCard extends StatelessWidget {
  final Tier tier;
  final VaultProvider vault;
  final int count;

  const _TierCard({required this.tier, required this.vault, required this.count});

  Color get _color => switch (tier) {
        Tier.low => AppColors.primary,
        Tier.mid => AppColors.secondary,
        Tier.high => AppColors.error,
      };

  @override
  Widget build(BuildContext context) {
    final locked = vault.tierHasPin(tier);
    final remember = vault.tierRemembersSession(tier);
    final window = vault.tierPolicy(tier)?.timeWindow;

    return MithradCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 12, height: 12,
                  decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${tier.label} Security Tier', style: AppTypography.textTheme.bodyMedium),
                      Text('$count entries', style: AppTypography.textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      )),
                    ],
                  ),
                ),
                Switch(
                  value: locked,
                  activeTrackColor: _color,
                  onChanged: (wantLocked) => _onToggleLock(context, wantLocked),
                ),
              ],
            ),
            if (locked) ...[
              Divider(color: AppColors.outlineVariant, height: 24),
              Row(
                children: [
                  Text('Remember for session', style: AppTypography.textTheme.labelSmall),
                  const Spacer(),
                  Switch(
                    value: remember,
                    activeTrackColor: AppColors.copperSecurity,
                    onChanged: (v) => vault.setTierRememberForSession(tier, v),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.pin_outlined, size: 16),
                  label: const Text('Change PIN'),
                  onPressed: () => _onChangePin(context),
                ),
              ),
              Divider(color: AppColors.outlineVariant, height: 8),
              _buildTimeWindowRow(context, window),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTimeWindowRow(BuildContext context, TimeWindow? window) {
    final enabled = window != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.schedule_outlined, color: AppColors.copperSecurity, size: 18),
            const SizedBox(width: 8),
            Text('Restrict to a daily time range', style: AppTypography.textTheme.labelSmall),
            const Spacer(),
            Switch(
              value: enabled,
              onChanged: (v) {
                if (v) {
                  vault.setTierTimeWindow(tier, const TimeWindow(startMinute: 9 * 60, endMinute: 17 * 60));
                } else {
                  vault.setTierTimeWindow(tier, null);
                }
              },
            ),
          ],
        ),
        if (enabled)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 26),
            child: Row(
              children: [
                TextButton(
                  onPressed: () => _pickTime(context, window!, isStart: true),
                  child: Text('From ${_fmt(window.startMinute)}',
                      style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.copperSecurity)),
                ),
                Text('\u2013', style: AppTypography.textTheme.labelSmall),
                TextButton(
                  onPressed: () => _pickTime(context, window!, isStart: false),
                  child: Text('To ${_fmt(window.endMinute)}',
                      style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.copperSecurity)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _pickTime(BuildContext context, TimeWindow current, {required bool isStart}) async {
    final base = isStart ? current.startMinute : current.endMinute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: base ~/ 60, minute: base % 60),
    );
    if (picked == null) return;
    final newMinute = picked.hour * 60 + picked.minute;
    await vault.setTierTimeWindow(
      tier,
      isStart
          ? TimeWindow(startMinute: newMinute, endMinute: current.endMinute)
          : TimeWindow(startMinute: current.startMinute, endMinute: newMinute),
    );
  }

  static String _fmt(int minute) {
    final h = minute ~/ 60;
    final m = minute % 60;
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  Future<void> _onToggleLock(BuildContext context, bool wantLocked) async {
    if (wantLocked) {
      final pin = await _promptForNewPin(context);
      if (pin != null) await vault.setTierPin(tier, pin);
    } else {
      final confirmed = await _confirmCurrentPin(context);
      if (confirmed) await vault.clearTierPin(tier);
    }
  }

  Future<void> _onChangePin(BuildContext context) async {
    final confirmed = await _confirmCurrentPin(context);
    if (!confirmed) return;
    if (!context.mounted) return;
    final pin = await _promptForNewPin(context);
    if (pin != null) await vault.setTierPin(tier, pin, rememberForSession: vault.tierRemembersSession(tier));
  }

  Future<bool> _confirmCurrentPin(BuildContext context) async {
    final ctrl = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          String? error;
          return AlertDialog(
            backgroundColor: AppColors.surfaceContainer,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: Text('Enter current PIN', style: AppTypography.textTheme.displaySmall),
            content: TextField(
              controller: ctrl,
              obscureText: true,
              maxLength: 6,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(hintText: 'PIN', errorText: error),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () async {
                  final ok = await vault.verifyTierPin(tier, ctrl.text);
                  if (ok) {
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  } else {
                    setState(() => error = 'Incorrect PIN');
                  }
                },
                child: const Text('Confirm'),
              ),
            ],
          );
        },
      ),
    );
    return result ?? false;
  }

  Future<String?> _promptForNewPin(BuildContext context) async {
    final pinCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          String? error;
          return AlertDialog(
            backgroundColor: AppColors.surfaceContainer,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: Text('Set PIN', style: AppTypography.textTheme.displaySmall),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: pinCtrl,
                  obscureText: true,
                  maxLength: 6,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(hintText: 'New PIN (4-6 digits)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: confirmCtrl,
                  obscureText: true,
                  maxLength: 6,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(hintText: 'Confirm PIN', errorText: error),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  if (pinCtrl.text.length < 4) {
                    setState(() => error = 'At least 4 digits');
                    return;
                  }
                  if (pinCtrl.text != confirmCtrl.text) {
                    setState(() => error = 'PINs do not match');
                    return;
                  }
                  Navigator.pop(ctx, pinCtrl.text);
                },
                child: const Text('Set'),
              ),
            ],
          );
        },
      ),
    );
  }
}
