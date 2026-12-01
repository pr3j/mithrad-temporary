import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/routing/app_router.dart';
import '../../providers/auth/auth_provider.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/providers/vault_provider.dart';
import '../../vault/recovery_layers.dart';

/// The single, non-revealing "Forgot?" entry point — no separate "forgot
/// PIN" / "forgot pattern" buttons that would tell an onlooker which
/// recovery methods are configured. Leads into whatever layers were set
/// up in advance, whatever mix of types they are. If nothing is
/// configured, says so generically rather than in a way that reveals
/// anything more specific about the vault's setup.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  bool _loading = true;
  RecoveryLayerBlob? _blob;
  final Map<String, TextEditingController> _controllers = {};
  final _newPasswordController = TextEditingController();
  String? _error;
  bool _recovering = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _newPasswordController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final vault = context.read<VaultProvider>();
    final blob = await vault.loadRecoveryLayers();
    if (!mounted) return;
    setState(() {
      _blob = blob;
      if (blob != null) {
        for (final layer in blob.layers) {
          _controllers[layer.id] = TextEditingController();
        }
      }
      _loading = false;
    });
  }

  Future<void> _attemptRecovery() async {
    final blob = _blob;
    if (blob == null) return;
    if (_newPasswordController.text.isEmpty) {
      setState(() => _error = 'Choose a new master password first');
      return;
    }
    setState(() { _recovering = true; _error = null; });

    final answers = <String, String>{
      for (final entry in _controllers.entries)
        if (entry.value.text.trim().isNotEmpty) entry.key: entry.value.text,
    };

    final vault = context.read<VaultProvider>();
    final ok = await vault.recoverWithLayers(answers, _newPasswordController.text);

    if (!mounted) return;
    if (ok) {
      context.read<AuthProvider>().completeRecovery();
      Navigator.pushReplacementNamed(context, AppRoute.vault.path);
    } else {
      setState(() {
        _recovering = false;
        // Deliberately generic — doesn't say which answers were wrong or
        // how many were needed, same reasoning as the duress/emergency
        // design throughout: don't hand out information a wrong-guesser
        // could use to narrow things down.
        _error = 'Not enough correct answers to recover this vault';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Account Recovery', style: AppTypography.textTheme.displaySmall)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _blob == null
              ? _NothingConfigured()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: ListView(
                    children: [
                      Text(
                        'Answer as many of these as you can. You don\'t need '
                        'all of them.',
                        style: AppTypography.textTheme.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
                      ),
                      const SizedBox(height: 20),
                      for (final layer in _blob!.layers) ...[
                        MithradCard(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(layer.prompt, style: AppTypography.textTheme.bodyMedium),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _controllers[layer.id],
                                  obscureText: layer.type == RecoveryLayerType.password,
                                  decoration: const InputDecoration(hintText: 'Your answer'),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      const SizedBox(height: 8),
                      TextField(
                        controller: _newPasswordController,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: 'New master password',
                          errorText: _error,
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _recovering ? null : _attemptRecovery,
                          child: _recovering
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Recover Vault'),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}

class _NothingConfigured extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.help_outline, size: 48, color: AppColors.onSurfaceVariant),
          const SizedBox(height: 16),
          Text(
            'No recovery is set up for this vault.',
            textAlign: TextAlign.center,
            style: AppTypography.textTheme.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
