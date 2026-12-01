import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/config_provider.dart';
import '../../vault/models/auth_chain.dart';
import '../../vault/providers/vault_provider.dart';

/// Port of the desktop app's FactoryResetConfirm.tsx — the same dialog,
/// same "type RESET to confirm" guard, same one-way warning.
///
/// Why this has to exist and why it must work while LOCKED: the vault
/// file is the only thing standing between the app and a fresh start. If
/// the master password is lost (or the file is unreadable), nothing else
/// in the app can create a new vault — the Setup route is never reached
/// again. That made the app permanently unusable, which is the actual
/// flaw. This is the escape hatch: it does not need, and cannot use, the
/// old password, because it destroys rather than opens what's there.
Future<void> showFactoryResetDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _FactoryResetDialog(),
  );
}

class _FactoryResetDialog extends StatefulWidget {
  const _FactoryResetDialog();

  @override
  State<_FactoryResetDialog> createState() => _FactoryResetDialogState();
}

class _FactoryResetDialogState extends State<_FactoryResetDialog> {
  static const _confirmPhrase = 'RESET';

  final _controller = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _fire() async {
    if (_controller.text != _confirmPhrase) return;
    setState(() => _loading = true);

    final auth = context.read<AuthProvider>();
    final vault = context.read<VaultProvider>();
    final config = context.read<AppConfig>();
    final navigator = Navigator.of(context);

    await vault.factoryReset();
    // The auth chain lived alongside the vault it protected — leaving it
    // behind would make the next, unrelated vault demand answers nobody
    // ever set for it.
    config.setAuthChain(const AuthChain());
    auth.reset();

    if (!mounted) return;
    navigator.pop();
    navigator.pushNamedAndRemoveUntil(AppRoute.setup.path, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final canFire = _controller.text == _confirmPhrase && !_loading;

    return AlertDialog(
      backgroundColor: AppColors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      title: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.error),
          const SizedBox(width: 10),
          Text('Factory Reset', style: TextStyle(color: AppColors.error, fontSize: 16, fontWeight: FontWeight.w600)),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'This permanently deletes the vault file, its decoy shadow, '
            'recovery layers, attachments, and sync state on this device, '
            'then returns Mithrad to the create-vault screen. '
            'This cannot be undone.',
            style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 16),
          RichText(
            text: TextSpan(
              style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12),
              children: [
                const TextSpan(text: 'Type '),
                TextSpan(
                  text: _confirmPhrase,
                  style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold),
                ),
                const TextSpan(text: ' to confirm'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            autofocus: true,
            enabled: !_loading,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _fire(),
            style: TextStyle(color: AppColors.error),
            decoration: InputDecoration(
              hintText: _confirmPhrase,
              isDense: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: Text('Cancel', style: TextStyle(color: AppColors.onSurfaceVariant)),
        ),
        ElevatedButton(
          onPressed: canFire ? _fire : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.error.withValues(alpha: 0.18),
            foregroundColor: AppColors.error,
            disabledBackgroundColor: AppColors.error.withValues(alpha: 0.08),
            disabledForegroundColor: AppColors.error.withValues(alpha: 0.35),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          child: Text(_loading ? 'Resetting...' : 'Delete Everything'),
        ),
      ],
    );
  }
}
