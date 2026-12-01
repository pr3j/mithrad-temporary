import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../panic/panic_controller.dart';
import '../../panic/panic_gesture.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/config_provider.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/models/auth_chain.dart';
import '../../vault/providers/vault_provider.dart';

class PanicScreen extends StatefulWidget {
  const PanicScreen({super.key});

  @override
  State<PanicScreen> createState() => _PanicScreenState();
}

class _PanicScreenState extends State<PanicScreen> {
  bool _confirmed = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final vaultProv = context.watch<VaultProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text('Panic & Wipe', style: AppTypography.textTheme.displaySmall),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 48),
                    const SizedBox(height: 16),
                    Text('Travel Mode', style: AppTypography.textTheme.displayMedium?.copyWith(
                      color: AppColors.error,
                    )),
                    const SizedBox(height: 8),
                    Text(
                      'When enabled, the vault will display decoy entries. '
                      'Your real data remains encrypted and hidden behind a separate PIN.',
                      textAlign: TextAlign.center,
                      style: AppTypography.textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(Icons.shield_outlined, color: AppColors.copperSecurity),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('Travel Mode Active', style: AppTypography.textTheme.bodyMedium),
                    ),
                    Switch(
                      value: vaultProv.travelMode,
                      onChanged: (v) => _onToggleTravelMode(context, v),
                      activeTrackColor: AppColors.error,
                      activeThumbColor: AppColors.offBlack,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            _GestureConfigCard(),
            const SizedBox(height: 24),
            Text('Panic Actions', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.error,
            )),
            const SizedBox(height: 12),
            // The reveal gesture used to be triggered by a wrong password.
            // That made every typo black out the whole app (the real
            // complaint behind "any password unlocks and then shows a
            // black screen"), so it is no longer wired to the unlock
            // screen. This button is the honest replacement: the gesture
            // now hides the UI when you actually ask it to.
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => context.read<PanicHideController>().hide(),
                icon: const Icon(Icons.visibility_off_outlined),
                label: Text(
                  'Hide Screen Now (reveal with ${_gestureLabel()})',
                  textAlign: TextAlign.center,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.onSurfaceVariant,
                  side: BorderSide(color: AppColors.outlineVariant),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _confirmed ? () => _wipeVault(context, auth) : null,
                icon: const Icon(Icons.delete_forever),
                label: Text(_confirmed ? 'Confirm Wipe Vault' : 'Wipe Vault'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.error,
                  disabledBackgroundColor: AppColors.error.withValues(alpha: 0.4),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Checkbox(
                  value: _confirmed,
                  onChanged: (v) => setState(() => _confirmed = v ?? false),
                  activeColor: AppColors.error,
                ),
                Text('I understand this cannot be undone',
                    style: AppTypography.textTheme.labelSmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    )),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Turning Travel Mode ON swaps in the real decoy-loading flow (see
  /// VaultProvider.enterTravelMode) -- if nothing's configured, that's
  /// surfaced instead of silently flipping a switch that does nothing.
  /// Turning it OFF can't just flip back: entering already discarded the
  /// real master key, so the only honest path is a full lock + routing
  /// to the real unlock screen, same as any other lock.
  Future<void> _onToggleTravelMode(BuildContext context, bool wantOn) async {
    final vaultProv = context.read<VaultProvider>();
    if (wantOn) {
      final ok = await vaultProv.enterTravelMode();
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No decoy vault configured yet -- set up duress/decoy protection first.')),
        );
      }
    } else {
      vaultProv.exitTravelMode();
      context.read<AuthProvider>().lock();
      if (context.mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil(AppRoute.unlock.path, (route) => false);
      }
    }
  }

  String _gestureLabel() {
    final config = context.read<PanicHideController>().config;
    return switch (config.type) {
      PanicGestureType.holdButton =>
        'hold ${(config.holdDurationMs / 1000).toStringAsFixed(1)}s',
      PanicGestureType.tapSequence =>
        '${config.tapCount} taps',
      PanicGestureType.cornerSwipeSequence => 'corners',
    };
  }

  /// Wipe Vault now goes through VaultProvider.factoryReset() — the same
  /// operation as the unlock screen's "Reset vault" — instead of deleting
  /// the whole application documents directory. The old version took
  /// app_config.json and the theme with it, so "wipe" also silently reset
  /// unrelated preferences; this keeps the desktop app's scope (vault and
  /// its traces only).
  void _wipeVault(BuildContext context, AuthProvider auth) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Wipe Vault', style: AppTypography.textTheme.displaySmall),
        content: const Text('All data will be permanently destroyed. This cannot be recovered.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final vaultProv = context.read<VaultProvider>();
              final config = context.read<AppConfig>();
              final navigator = Navigator.of(ctx);
              await vaultProv.factoryReset();
              config.setAuthChain(const AuthChain());
              auth.reset();
              navigator.pop();
              navigator.pushNamedAndRemoveUntil('/setup', (route) => false);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Wipe'),
          ),
        ],
      ),
    );
  }
}

/// Lets the person pick which gesture reveals the UI after it hides
/// itself (wrong password, or duress-safe idle lock — see PanicHideOverlay)
/// and tune its parameters. Deliberately offers more than one type and
/// lets each be tuned, per the original ask: an observer shouldn't be
/// able to assume "it's always a long-press" of a fixed length.
class _GestureConfigCard extends StatefulWidget {
  @override
  State<_GestureConfigCard> createState() => _GestureConfigCardState();
}

class _GestureConfigCardState extends State<_GestureConfigCard> {
  bool _loaded = false;
  late PanicGestureConfig _config;
  final List<ScreenCorner> _building = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _config = context.read<PanicHideController>().config;
      _building.addAll(_config.cornerSequence);
      _loaded = true;
    }
  }

  Future<void> _save(PanicGestureConfig next) async {
    setState(() => _config = next);
    await context.read<PanicHideController>().setConfig(next);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Reveal Gesture', style: AppTypography.textTheme.bodyLarge?.copyWith(
          color: AppColors.copperSecurity,
        )),
        const SizedBox(height: 4),
        Text(
          'One-time setup — like the duress suffix. Forget it and there\'s no '
          'backup way in besides your password.',
          style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        MithradCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<PanicGestureType>(
                  segments: const [
                    ButtonSegment(value: PanicGestureType.holdButton, label: Text('Hold'), icon: Icon(Icons.touch_app)),
                    ButtonSegment(value: PanicGestureType.tapSequence, label: Text('Taps'), icon: Icon(Icons.fingerprint)),
                    ButtonSegment(value: PanicGestureType.cornerSwipeSequence, label: Text('Corners'), icon: Icon(Icons.crop_free)),
                  ],
                  selected: {_config.type},
                  onSelectionChanged: (s) => _save(_config.copyWith(type: s.first)),
                ),
                const SizedBox(height: 20),
                if (_config.type == PanicGestureType.holdButton) ...[
                  Text('Hold anywhere for ${(_config.holdDurationMs / 1000).toStringAsFixed(1)}s',
                      style: AppTypography.textTheme.bodyMedium),
                  Slider(
                    value: _config.holdDurationMs.toDouble(),
                    min: 1000, max: 8000, divisions: 14,
                    activeColor: AppColors.copperSecurity,
                    onChanged: (v) => _save(_config.copyWith(holdDurationMs: v.round())),
                  ),
                ],
                if (_config.type == PanicGestureType.tapSequence) ...[
                  Text('${_config.tapCount} taps anywhere, within ${_config.tapMaxIntervalMs}ms each',
                      style: AppTypography.textTheme.bodyMedium),
                  Slider(
                    value: _config.tapCount.toDouble(),
                    min: 2, max: 10, divisions: 8,
                    activeColor: AppColors.copperSecurity,
                    onChanged: (v) => _save(_config.copyWith(tapCount: v.round())),
                  ),
                  Text('Timing window: ${_config.tapMaxIntervalMs}ms', style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant)),
                  Slider(
                    value: _config.tapMaxIntervalMs.toDouble(),
                    min: 200, max: 2000, divisions: 18,
                    activeColor: AppColors.copperSecurity,
                    onChanged: (v) => _save(_config.copyWith(tapMaxIntervalMs: v.round())),
                  ),
                ],
                if (_config.type == PanicGestureType.cornerSwipeSequence) ...[
                  Text('Tap corners in order to set the sequence:', style: AppTypography.textTheme.bodyMedium),
                  const SizedBox(height: 4),
                  Text(
                    _building.isEmpty ? '(none yet)' : _building.map(_cornerLabel).join(' → '),
                    style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 140,
                    child: Stack(
                      children: [
                        Positioned(top: 0, left: 0, child: _cornerButton(ScreenCorner.topLeft)),
                        Positioned(top: 0, right: 0, child: _cornerButton(ScreenCorner.topRight)),
                        Positioned(bottom: 0, left: 0, child: _cornerButton(ScreenCorner.bottomLeft)),
                        Positioned(bottom: 0, right: 0, child: _cornerButton(ScreenCorner.bottomRight)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => setState(() => _building.clear()),
                        child: const Text('Clear'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _building.length < 2
                            ? null
                            : () => _save(_config.copyWith(cornerSequence: List.of(_building))),
                        child: const Text('Save sequence'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _cornerButton(ScreenCorner corner) {
    final active = _building.contains(corner);
    return IconButton.filled(
      style: IconButton.styleFrom(
        backgroundColor: active ? AppColors.copperSecurity.withValues(alpha: 0.3) : AppColors.surfaceContainer,
      ),
      onPressed: () => setState(() => _building.add(corner)),
      icon: Icon(Icons.circle_outlined, color: active ? AppColors.copperSecurity : AppColors.onSurfaceVariant),
    );
  }

  String _cornerLabel(ScreenCorner c) => switch (c) {
        ScreenCorner.topLeft => 'TL',
        ScreenCorner.topRight => 'TR',
        ScreenCorner.bottomLeft => 'BL',
        ScreenCorner.bottomRight => 'BR',
      };
}
