import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../providers/auth/auth_provider.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../shared/widgets/mithrad_section_header.dart';
import '../analytics/analytics_screen.dart';
import '../breach_check/breach_check_screen.dart';
import '../emergency/emergency_access_screen.dart';
import '../panic/panic_screen.dart';
import '../parental_controls/parental_controls_screen.dart';
import '../security_chain/security_chain_screen.dart';
import '../tier_access/tier_access_screen.dart';
import '../trash/trash_screen.dart';
import '../import_export/import_export_screen.dart';
import '../family_vaults/family_vaults_screen.dart';
import '../sync/sync_setup_screen.dart';
import '../../services/import_export_service.dart';
import 'panels/backup_panel.dart';
import 'panels/security_panel.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text('Settings', style: AppTypography.textTheme.displaySmall),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          MithradSectionHeader(label: 'Preferences'),
          const SizedBox(height: 16),
          MithradCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.palette_outlined, color: AppColors.copperSecurity, size: 24),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Theme', style: AppTypography.textTheme.bodyMedium),
                        Text('Dark mode',
                            style: AppTypography.textTheme.bodySmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                            )),
                      ],
                    ),
                  ),
                  const Icon(Icons.dark_mode, color: AppColors.copperSecurity),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          MithradSectionHeader(label: 'Vault Security'),
          const SizedBox(height: 16),
          _SettingsTile(
            icon: Icons.security_outlined,
            label: 'Security Settings',
            onTap: () => _push(context, const SecurityPanel()),
          ),
          _SettingsTile(
            icon: Icons.lock_outline,
            label: 'Auth Chain',
            subtitle: auth.hasAuthChain ? '${auth.totalSteps} step(s) configured' : 'Not configured',
            onTap: () => _push(context, const SecurityChainScreen()),
          ),
          _SettingsTile(
            icon: Icons.shield_outlined,
            label: 'Access Policy',
            subtitle: 'Time windows, PIN gates, travel mode',
            onTap: () => _push(context, const TierAccessScreen()),
          ),
          const SizedBox(height: 24),
          MithradSectionHeader(label: 'Vault'),
          const SizedBox(height: 16),
          _SettingsTile(
            icon: Icons.folder_outlined,
            label: 'Manage Vaults',
            subtitle: 'Add, rename, or delete vaults',
            onTap: () => _push(context, const FamilyVaultsScreen()),
          ),
          _SettingsTile(
            icon: Icons.delete_outline,
            label: 'Trash',
            subtitle: 'Deleted entries',
            onTap: () => _push(context, const TrashScreen()),
          ),
          _SettingsTile(
            icon: Icons.import_export_outlined,
            label: 'Import / Export',
            onTap: () => _push(context, const ImportExportScreen()),
          ),
          const SizedBox(height: 24),
          MithradSectionHeader(label: 'Backup & Recovery'),
          const SizedBox(height: 16),
          _SettingsTile(
            icon: Icons.backup_outlined,
            label: 'Backup',
            onTap: () => _push(context, const BackupPanel()),
          ),
          _SettingsTile(
            icon: Icons.emergency_outlined,
            label: 'Emergency Access',
            subtitle: 'Emergency contacts, delegation',
            onTap: () => _push(context, const EmergencyAccessScreen()),
          ),
          const SizedBox(height: 24),
          MithradSectionHeader(label: 'Tools'),
          const SizedBox(height: 16),
          _SettingsTile(
            icon: Icons.shield_outlined,
            label: 'Breach Check',
            subtitle: 'HIBP local check',
            onTap: () => _push(context, const BreachCheckScreen()),
          ),
          _SettingsTile(
            icon: Icons.show_chart_outlined,
            label: 'Analytics',
            subtitle: 'Usage statistics',
            onTap: () => _push(context, const AnalyticsScreen()),
          ),
          _SettingsTile(
            icon: Icons.sync_outlined,
            label: 'Device Sync',
            subtitle: 'Sync entries between your devices over the LAN',
            onTap: () => _push(context, const SyncSetupScreen()),
          ),
          const SizedBox(height: 24),
          MithradSectionHeader(label: 'Safety'),
          const SizedBox(height: 16),
          _SettingsTile(
            icon: Icons.flight_takeoff,
            label: 'Parental Controls',
            subtitle: 'Travel mode, time windows, PIN gates',
            onTap: () => _push(context, const ParentalControlsScreen()),
          ),
          _SettingsTile(
            icon: Icons.warning_amber_outlined,
            label: 'Panic / Wipe',
            subtitle: 'Destruct sequence, emergency wipe',
            onTap: () => _push(context, const PanicScreen()),
          ),
          const SizedBox(height: 24),
          MithradSectionHeader(label: 'About'),
          const SizedBox(height: 16),
          _SettingsTile(
            icon: Icons.info_outline,
            label: 'Version',
            trailing: Text('1.0.0',
                style: AppTypography.textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant, letterSpacing: 0.05,
                )),
            onTap: () => ImportExportService.instance.openUrl('https://github.com/mh3nj/'),
          ),
          _SettingsTile(
            icon: Icons.person_outline,
            label: 'Author',
            trailing: Text('Mohsen Jafari',
                style: AppTypography.textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant, letterSpacing: 0.05,
                )),
            onTap: () => ImportExportService.instance.openUrl('https://mh3n.com'),
          ),
          const SizedBox(height: 8),
          _SettingsTile(
            icon: Icons.favorite_outline,
            label: 'Sponsored by Dahgan',
            subtitle: 'dahgan.com — Software Studio',
            onTap: () => ImportExportService.instance.openUrl('https://dahgan.com'),
          ),
        ],
      ),
    );
  }

  void _push(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingsTile({
    required this.icon,
    required this.label,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: MithradCard(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: AppColors.copperSecurity, size: 24),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppTypography.textTheme.bodyMedium),
                    if (subtitle != null)
                      Text(subtitle!, style: AppTypography.textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      )),
                  ],
                ),
              ),
              trailing ??
                  Icon(Icons.chevron_right, color: AppColors.outline, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
