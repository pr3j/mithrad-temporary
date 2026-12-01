import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/routing/app_router.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/config_provider.dart';
import '../../vault/models/chaos.dart';
import '../../vault/providers/vault_provider.dart';
import '../../shared/widgets/mithrad_card.dart';

/// Create-vault flow, ported from the desktop app's SetupScreen.tsx:
/// three explicit steps (password → chaos sequence → seed B) instead of
/// one long scrolling page.
///
/// The single-page version had a real failure mode behind "it doesn't let
/// me create a new vault": the Create button only reported a missing
/// chaos sequence through a SnackBar at the very bottom of a page you had
/// already scrolled past, so pressing it looked like nothing happened.
/// Here the button is disabled (and the reason is written inline) until
/// the step is actually valid, exactly like the desktop app.
///
/// Step 3 is new to this port, and not cosmetic: Seed B is the independent
/// backup key `createVault` already generates. Until now it was created
/// and immediately hidden, which made the encrypted-backup restore path
/// unreachable — there was no way to ever see the key it needs.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  int _step = 1;
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _suffixController = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  final List<ChaosStep> _chaosSequence = [];

  String _seedBHex = '';
  bool _copied = false;

  bool get _passwordValid =>
      _passwordController.text.length >= 8 &&
      _passwordController.text == _confirmController.text;

  @override
  void initState() {
    super.initState();
    _passwordController.addListener(_onPasswordChanged);
    _confirmController.addListener(_onPasswordChanged);
  }

  void _onPasswordChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    _suffixController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_chaosSequence.length < 2 || _loading) return;

    final suffix = _suffixController.text.trim();
    if (suffix.isNotEmpty && _passwordController.text.endsWith(suffix)) {
      setState(() => _error =
          'Your master password ends with your own duress suffix — every '
          'real login would trigger it. Choose a suffix your password '
          "doesn't end with.");
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final auth = context.read<AuthProvider>();
    final vault = context.read<VaultProvider>();
    final config = context.read<AppConfig>();
    final steps = List<ChaosStep>.of(_chaosSequence);

    try {
      auth.setupVault(_passwordController.text,
          chaosSequence: steps, chaosSuffix: suffix);
      await vault.createVault(_passwordController.text,
          chaosSuffix: suffix, chaosSequence: steps);
      if (suffix.isNotEmpty) {
        await vault.configureDuressSuffix(suffix);
      }
      auth.startAutoLockTimer(config.autoLockMinutes);
      config.setAuthChain(auth.authChain);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not create the vault: $e';
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _loading = false;
      _seedBHex = (vault.vault?.seedB ?? const [])
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      _step = 3;
    });
  }

  Future<void> _copySeed() async {
    await Clipboard.setData(ClipboardData(text: _seedBHex));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 28),
                  if (_step == 1) _buildPasswordStep(),
                  if (_step == 2) _buildChaosStep(),
                  if (_step == 3) _buildSeedStep(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.30)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Image.asset('assets/icon.png', fit: BoxFit.contain),
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Create Vault',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.onSurface,
              ),
            ),
            Text(
              'Step $_step of 3',
              style: TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
            ),
          ],
        ),
      ],
    );
  }

  Widget _stepLabel(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w600,
            color: AppColors.onSurfaceVariant,
          ),
        ),
      );

  Widget _field({
    required TextEditingController controller,
    required String hint,
    bool obscure = false,
    bool autofocus = false,
    ValueChanged<String>? onSubmitted,
    Widget? suffix,
  }) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      obscureText: obscure,
      onSubmitted: onSubmitted,
      style: TextStyle(fontSize: 14, color: AppColors.onSurface),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 14, color: AppColors.onSurfaceVariant),
        filled: true,
        fillColor: AppColors.charcoalSoft,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.primary.withValues(alpha: 0.6)),
        ),
        suffixIcon: suffix,
      ),
    );
  }

  Widget _primaryButton({
    required String label,
    required VoidCallback? onPressed,
    IconData? icon,
  }) {
    return SizedBox(
      height: 48,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.onPrimary,
          disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.4),
          disabledForegroundColor: AppColors.onPrimary.withValues(alpha: 0.6),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_loading)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(
                      AppColors.onPrimary.withValues(alpha: 0.7)),
                ),
              )
            else if (icon != null)
              Icon(icon, size: 16, color: AppColors.onPrimary),
            if (_loading || icon != null) const SizedBox(width: 8),
            Text(label,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _errorText(String text) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          text,
          style: TextStyle(fontSize: 12, color: AppColors.error, height: 1.4),
        ),
      );

  Widget _buildPasswordStep() {
    final confirm = _confirmController.text;
    final mismatch = confirm.isNotEmpty && !_passwordValid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stepLabel('Master Password'),
        _field(
          controller: _passwordController,
          hint: 'Choose a strong password (min 8 chars)',
          obscure: _obscure,
          autofocus: true,
          suffix: IconButton(
            tooltip: _obscure ? 'Show password' : 'Hide password',
            icon: Icon(
              _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              size: 18,
              color: AppColors.onSurfaceVariant,
            ),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
        ),
        const SizedBox(height: 12),
        _field(
          controller: _confirmController,
          hint: 'Confirm password',
          obscure: _obscure,
          onSubmitted: (_) {
            if (_passwordValid) setState(() => _step = 2);
          },
        ),
        if (mismatch)
          _errorText('Passwords don\'t match or too short'),
        const SizedBox(height: 8),
        Text(
          'This password cannot be recovered. Store it safely.',
          style: TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        _primaryButton(
          label: 'Next',
          icon: Icons.arrow_forward,
          onPressed: _passwordValid ? () => setState(() => _step = 2) : null,
        ),
      ],
    );
  }

  Widget _buildChaosStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stepLabel('Chaos Sequence'),
        Text(
          'This exact sequence runs when your duress word is entered with '
          "your password: swaps physically exchange two tiers' contents, "
          'wipes truly destroy that tier only, then the vault opens '
          'normally. Minimum 2 steps. This cannot be changed later.',
          style: TextStyle(
            fontSize: 12,
            color: AppColors.onSurfaceVariant,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.charcoalSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.outlineVariant),
          ),
          child: _chaosSequence.isEmpty
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Add steps below...',
                    style: TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
                  ),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(_chaosSequence.length, (i) {
                    final step = _chaosSequence[i];
                    final color = _chaosColor(step);
                    return Container(
                      padding: const EdgeInsets.only(left: 10, right: 4),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: color.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${i + 1}. ${step.label}',
                            style: TextStyle(fontSize: 11, color: color),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            iconSize: 14,
                            icon: Icon(Icons.close, color: AppColors.onSurfaceVariant),
                            onPressed: () =>
                                setState(() => _chaosSequence.removeAt(i)),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ChaosStep.values.map((step) {
            final color = _chaosColor(step);
            return OutlinedButton.icon(
              onPressed: _chaosSequence.length >= 6
                  ? null
                  : () => setState(() => _chaosSequence.add(step)),
              icon: Icon(Icons.add, size: 14, color: color),
              label: Text(
                step.label,
                style: TextStyle(fontSize: 11, color: color),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: AppColors.charcoalSoft,
                side: BorderSide(color: AppColors.outlineVariant),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        _field(
          controller: _suffixController,
          hint: 'Duress suffix (optional, e.g. _panic)',
        ),
        if (_error != null) _errorText(_error!),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: _loading ? null : () => setState(() => _step = 1),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.onSurfaceVariant,
                    side: BorderSide(color: AppColors.outlineVariant),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Back', style: TextStyle(fontSize: 14)),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _primaryButton(
                label: _loading ? 'Creating...' : 'Create Vault',
                icon: _loading ? null : Icons.shield_outlined,
                onPressed:
                    _chaosSequence.length < 2 || _loading ? null : _create,
              ),
            ),
          ],
        ),
        if (_chaosSequence.length < 2)
          _errorText('Select at least 2 chaos actions to continue.'),
      ],
    );
  }

  Widget _buildSeedStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stepLabel('Backup Seed B'),
        Text(
          'This is your Seed B, an independent backup key. Store it offline '
          '(paper, USB, different location). Without it you cannot restore '
          'encrypted backups. It will never be shown again.',
          style: TextStyle(
            fontSize: 12,
            color: AppColors.onSurfaceVariant,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 16),
        MithradCard(
          padding: const EdgeInsets.all(16),
          child: SelectableText(
            _seedBHex,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: AppColors.success,
              fontFamily: 'monospace',
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            onPressed: _copySeed,
            icon: Icon(
              _copied ? Icons.check_circle_outline : Icons.copy_outlined,
              size: 16,
              color: _copied ? AppColors.success : AppColors.onSurface,
            ),
            label: Text(
              _copied ? 'Copied!' : 'Copy to clipboard',
              style: TextStyle(
                fontSize: 14,
                color: _copied ? AppColors.success : AppColors.onSurface,
              ),
            ),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: AppColors.outlineVariant),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _primaryButton(
          label: 'Open Vault',
          icon: Icons.arrow_forward,
          onPressed: () =>
              Navigator.pushReplacementNamed(context, AppRoute.vault.path),
        ),
      ],
    );
  }

  Color _chaosColor(ChaosStep step) {
    return switch (step) {
      ChaosStep.unlockLow || ChaosStep.wipeLow => AppColors.primary,
      ChaosStep.unlockMid || ChaosStep.wipeMid => AppColors.secondary,
      ChaosStep.unlockHigh || ChaosStep.wipeHigh => AppColors.error,
      ChaosStep.swapHighLow ||
      ChaosStep.swapHighMid ||
      ChaosStep.swapLowMid =>
        AppColors.primary,
    };
  }
}
