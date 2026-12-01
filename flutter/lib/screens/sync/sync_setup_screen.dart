import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../shared/widgets/mithrad_section_header.dart';
import '../../sync/admin_identity.dart';
import '../../sync/device_identity.dart';
import '../../sync/discovery.dart';
import '../../sync/sync_service.dart';
import '../../vault/providers/vault_provider.dart';
import 'pairing_qr_screen.dart';
import 'pairing_scan_screen.dart';
import 'pending_queue_screen.dart';
import 'sync_conflicts_screen.dart';

enum _SyncRole { unknown, admin, member, none }

/// Hub for LAN device sync: shows this device's role (admin/member/none),
/// starts the sync service accordingly, and links to pairing + the admin
/// approval queue. See lib/sync/sync_service.dart's class doc for the
/// honesty note on this feature's verification status -- everything here
/// calls real methods, none of it has run on a real two-device network.
class SyncSetupScreen extends StatefulWidget {
  const SyncSetupScreen({super.key});

  @override
  State<SyncSetupScreen> createState() => _SyncSetupScreenState();
}

class _SyncSetupScreenState extends State<SyncSetupScreen> {
  _SyncRole _role = _SyncRole.unknown;
  String? _adminName;
  List<DiscoveredDevice> _discovered = [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    SyncService.instance.bindVault(context.read<VaultProvider>());
    SyncService.instance.discoveredDevices.listen((d) {
      if (mounted) setState(() => _discovered = d);
    });
    _loadRole();
  }

  Future<void> _loadRole() async {
    final isAdminDevice = await AdminIdentity.existsOnThisDevice();
    final admin = await TrustedDeviceStore.currentAdmin();
    if (!mounted) return;
    setState(() {
      if (isAdminDevice) {
        _role = _SyncRole.admin;
      } else if (admin != null) {
        _role = _SyncRole.member;
        _adminName = admin.displayName;
      } else {
        _role = _SyncRole.none;
      }
    });
  }

  Future<void> _becomeAdmin() async {
    final passphrase = await _promptPassphrase(
      title: 'Set an admin passphrase',
      helper: 'This protects the signing key that approves changes from every '
          'other device. Separate from your vault password -- write it down '
          'somewhere safe, there is no recovery for it here.',
      confirm: true,
    );
    if (passphrase == null) return;
    setState(() { _busy = true; _error = null; });
    final ok = await SyncService.instance.startAsAdmin(passphrase);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      await _loadRole();
    } else {
      setState(() => _error = 'Could not start as admin.');
    }
  }

  Future<void> _unlockAdmin() async {
    final passphrase = await _promptPassphrase(title: 'Enter admin passphrase');
    if (passphrase == null) return;
    setState(() { _busy = true; _error = null; });
    final ok = await SyncService.instance.startAsAdmin(passphrase);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ok ? null : 'Incorrect passphrase.';
    });
  }

  Future<void> _joinAsMember() async {
    final name = await _promptDeviceName();
    if (name == null || !mounted) return;
    setState(() { _busy = true; _error = null; });
    if (!SyncService.instance.isRunning) {
      await SyncService.instance.startAsMember();
    }
    if (!mounted) return;
    setState(() => _busy = false);
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => PairingScanScreen(displayName: name),
    )).then((_) => _loadRole());
  }

  Future<void> _startMember() async {
    setState(() { _busy = true; _error = null; });
    await SyncService.instance.startAsMember();
    if (!mounted) return;
    setState(() => _busy = false);
  }

  Future<String?> _promptPassphrase({required String title, String? helper, bool confirm = false}) {
    final ctrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          String? err;
          return AlertDialog(
            backgroundColor: AppColors.surfaceContainer,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: Text(title, style: AppTypography.textTheme.displaySmall),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (helper != null) ...[
                  Text(helper, style: AppTypography.textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  )),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: ctrl,
                  obscureText: true,
                  decoration: const InputDecoration(hintText: 'Passphrase'),
                ),
                if (confirm) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: true,
                    decoration: InputDecoration(hintText: 'Confirm passphrase', errorText: err),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  if (ctrl.text.length < 6) {
                    setState(() => err = 'At least 6 characters');
                    return;
                  }
                  if (confirm && ctrl.text != confirmCtrl.text) {
                    setState(() => err = 'Passphrases do not match');
                    return;
                  }
                  Navigator.pop(ctx, ctrl.text);
                },
                child: const Text('Continue'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<String?> _promptDeviceName() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Name this device', style: AppTypography.textTheme.displaySmall),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'e.g. My Phone'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim().isEmpty ? 'My Device' : ctrl.text.trim()),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Device Sync', style: AppTypography.textTheme.displaySmall)),
      body: _role == _SyncRole.unknown
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                MithradCard(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Syncs entries between your devices over the local network only -- '
                      'never the internet. One device holds admin approval authority; every '
                      'change from any other device waits for that device to approve it.',
                      style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                if (_role == _SyncRole.none) ...[
                  _RoleCard(
                    icon: Icons.verified_user_outlined,
                    title: 'Make this the admin device',
                    subtitle: 'Approves changes from every other paired device',
                    busy: _busy,
                    onTap: _becomeAdmin,
                  ),
                  const SizedBox(height: 8),
                  _RoleCard(
                    icon: Icons.qr_code_scanner_outlined,
                    title: 'Join an existing vault group',
                    subtitle: 'Scan the admin device\'s pairing QR code',
                    busy: _busy,
                    onTap: _joinAsMember,
                  ),
                ],

                if (_role == _SyncRole.admin) ...[
                  MithradSectionHeader(label: 'THIS IS THE ADMIN DEVICE'),
                  const SizedBox(height: 12),
                  if (!SyncService.instance.isAdminUnlocked)
                    _RoleCard(
                      icon: Icons.lock_open_outlined,
                      title: 'Unlock admin sync',
                      subtitle: 'Enter the admin passphrase to start',
                      busy: _busy,
                      onTap: _unlockAdmin,
                    )
                  else ...[
                    _RoleCard(
                      icon: Icons.qr_code_2,
                      title: 'Pair a new device',
                      subtitle: 'Show a QR code for another device to scan',
                      onTap: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const PairingQrScreen(),
                      )),
                    ),
                    const SizedBox(height: 8),
                    _RoleCard(
                      icon: Icons.pending_actions_outlined,
                      title: 'Review pending changes',
                      subtitle: 'Approve or reject changes pushed by other devices',
                      onTap: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const PendingQueueScreen(),
                      )),
                    ),
                  ],
                ],

                if (_role == _SyncRole.member) ...[
                  MithradSectionHeader(label: 'PAIRED AS A MEMBER DEVICE'),
                  const SizedBox(height: 12),
                  MithradCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          const Icon(Icons.verified_user_outlined, color: AppColors.copperSecurity),
                          const SizedBox(width: 12),
                          Expanded(child: Text('Admin: ${_adminName ?? "Unknown"}',
                              style: AppTypography.textTheme.bodyMedium)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (!SyncService.instance.isRunning)
                    _RoleCard(
                      icon: Icons.sync,
                      title: 'Start sync',
                      subtitle: 'Listen for approved changes from the admin device',
                      busy: _busy,
                      onTap: _startMember,
                    ),
                ],

                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.error)),
                ],

                // Visible regardless of role (admin or member) -- a
                // conflict can be flagged on either kind of device, see
                // VaultProvider.tryApplyQueueItem's SyncApplyOutcome.conflict.
                if (_role == _SyncRole.admin || _role == _SyncRole.member) ...[
                  const SizedBox(height: 8),
                  _RoleCard(
                    icon: Icons.warning_amber_rounded,
                    title: 'Sync conflicts',
                    subtitle: 'Resolve edits from paired devices that couldn\'t be applied automatically',
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => const SyncConflictsScreen(),
                    )),
                  ),
                ],

                const SizedBox(height: 24),
                MithradSectionHeader(label: 'DEVICES ON THIS NETWORK (${_discovered.length})'),
                const SizedBox(height: 12),
                if (_discovered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text('None seen yet -- both devices need sync started to find each other.',
                        style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.outline)),
                  )
                else
                  for (final d in _discovered)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: MithradCard(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Icon(Icons.devices_other, color: AppColors.onSurfaceVariant, size: 18),
                              const SizedBox(width: 10),
                              Text(d.deviceName, style: AppTypography.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ),
                    ),
              ],
            ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool busy;

  const _RoleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    return MithradCard(
      onTap: busy ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: AppColors.copperSecurity, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.textTheme.bodyMedium),
                  Text(subtitle, style: AppTypography.textTheme.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  )),
                ],
              ),
            ),
            if (busy)
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            else
              Icon(Icons.chevron_right, color: AppColors.outline, size: 20),
          ],
        ),
      ),
    );
  }
}
