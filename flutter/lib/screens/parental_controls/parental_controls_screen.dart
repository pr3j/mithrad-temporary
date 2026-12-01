import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../providers/auth/auth_provider.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../shared/widgets/mithrad_switch.dart';
import '../../shared/widgets/mithrad_section_header.dart';
import '../../shared/widgets/mithrad_button.dart';
import '../../vault/models/tier.dart';
import '../../vault/providers/vault_provider.dart';
import '../tier_access/tier_access_screen.dart';

/// NOTE on what changed here: this screen used to carry its own fully
/// separate copy of the tier-lock/PIN/time-window UI -- local `State`
/// that reset on every rebuild and never touched VaultProvider, a
/// duplicate of what TierAccessScreen ALSO faked independently. That
/// duplicate system is gone; real tier-PIN/window logic lives once, for
/// real, behind VaultProvider (see tier_lock.dart) and is configured from
/// TierAccessScreen. This screen now shows a live read-only summary and
/// links out to configure it, instead of a second editable copy that
/// could silently drift from what's actually persisted.
///
/// Travel Mode below is otherwise UNCHANGED behavior, just re-pointed at
/// the real `VaultProvider.travelMode` instead of a local bool -- that
/// underlying flag is still a bare stub with no consumers elsewhere
/// (flagged separately, not part of this pass).
class ParentalControlsScreen extends StatefulWidget {
  const ParentalControlsScreen({super.key});

  @override
  State<ParentalControlsScreen> createState() => _ParentalControlsScreenState();
}

class _ParentalControlsScreenState extends State<ParentalControlsScreen> {
  bool _showBanner = true;

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultProvider>();
    final travelMode = vault.travelMode;

    return Scaffold(
      appBar: AppBar(
        title: Text('Parental Controls', style: AppTypography.textTheme.displaySmall),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          MithradSectionHeader(label: 'Travel Mode'),
          const SizedBox(height: 12),
          if (travelMode && _showBanner)
            _TravelModeBanner(onClear: () => _exitTravelMode(context)),
          MithradCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.flight_takeoff, color: AppColors.warning),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Travel Mode', style: AppTypography.textTheme.bodyMedium),
                        Text('Shows decoy entries, real data hidden',
                            style: AppTypography.textTheme.labelSmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                            )),
                      ],
                    ),
                  ),
                  MithradSwitch(value: travelMode, onChanged: (v) => _onToggleTravelMode(context, v)),
                ],
              ),
            ),
          ),
          if (travelMode) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: MithradOutlineButton(
                label: 'Configure Decoy Vault',
                icon: Icons.settings,
                onPressed: () {},
              ),
            ),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Checkbox(
                      value: _showBanner,
                      onChanged: (v) => setState(() => _showBanner = v ?? true),
                      activeColor: AppColors.copperSecurity,
                    ),
                    Text('Show travel mode banner', style: AppTypography.textTheme.bodySmall),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          MithradSectionHeader(label: 'Tier Access Policies'),
          const SizedBox(height: 4),
          Text(
            'PIN locks and daily access windows per security tier -- '
            'configured in one place.',
            style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          for (final tier in Tier.values) ...[
            _TierSummaryCard(tier: tier, vault: vault),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: MithradOutlineButton(
              label: 'Configure Tier Access',
              icon: Icons.tune,
              onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => const TierAccessScreen(),
              )),
            ),
          ),
        ],
      ),
    );
  }

  /// Turning Travel Mode ON swaps in the real decoy-loading flow (see
  /// VaultProvider.enterTravelMode) -- if nothing's configured, that's
  /// surfaced instead of silently flipping a switch that does nothing.
  Future<void> _onToggleTravelMode(BuildContext context, bool wantOn) async {
    if (!wantOn) {
      await _exitTravelMode(context);
      return;
    }
    final ok = await context.read<VaultProvider>().enterTravelMode();
    if (ok) {
      if (mounted) setState(() => _showBanner = true);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No decoy vault configured yet -- set up duress/decoy protection first.')),
      );
    }
  }

  /// Can't just flip the switch back off: entering Travel Mode already
  /// discarded the real master key (see VaultProvider.enterTravelMode),
  /// so the only honest path back is a full lock + routing to the real
  /// unlock screen, same as any other lock.
  Future<void> _exitTravelMode(BuildContext context) async {
    context.read<VaultProvider>().exitTravelMode();
    context.read<AuthProvider>().lock();
    if (context.mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil(AppRoute.unlock.path, (route) => false);
    }
  }
}

class _TierSummaryCard extends StatelessWidget {
  final Tier tier;
  final VaultProvider vault;

  const _TierSummaryCard({required this.tier, required this.vault});

  Color _tierColor() => switch (tier) {
        Tier.low => AppColors.primary,
        Tier.mid => AppColors.secondary,
        Tier.high => AppColors.error,
      };

  @override
  Widget build(BuildContext context) {
    final hasPin = vault.tierHasPin(tier);
    final windowRestricted = _tierHasWindow(vault, tier);
    final color = _tierColor();

    return MithradCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 12),
            Expanded(
              child: Text('${tier.label} Tier', style: AppTypography.textTheme.bodyMedium),
            ),
            if (hasPin)
              const Icon(Icons.pin_outlined, color: AppColors.copperSecurity, size: 18),
            if (windowRestricted) ...[
              const SizedBox(width: 8),
              Icon(Icons.schedule_outlined, color: AppColors.warning, size: 18),
            ],
            if (!hasPin && !windowRestricted)
              Text('Unrestricted', style: AppTypography.textTheme.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              )),
          ],
        ),
      ),
    );
  }

  bool _tierHasWindow(VaultProvider vault, Tier tier) {
    final tiers = vault.vault?.accessPolicy.tiers ?? const [];
    final idx = tier.tierIndex;
    if (idx < 0 || idx >= tiers.length) return false;
    return tiers[idx].timeWindow != null;
  }
}

class _TravelModeBanner extends StatelessWidget {
  final VoidCallback onClear;

  const _TravelModeBanner({required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.flight_takeoff, color: AppColors.warning, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text('TRAVEL MODE ACTIVE', style: AppTypography.textTheme.labelSmall?.copyWith(
              color: AppColors.warning, fontWeight: FontWeight.bold, letterSpacing: 0.1,
            )),
          ),
          TextButton(
            onPressed: onClear,
            child: Text('Clear', style: AppTypography.textTheme.labelSmall?.copyWith(
              color: AppColors.warning,
            )),
          ),
        ],
      ),
    );
  }
}
