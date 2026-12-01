import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/config_provider.dart';
import '../../shared/widgets/factory_reset_dialog.dart';
import '../../vault/providers/vault_provider.dart';

/// Login screen, rebuilt to match the desktop app's UnlockScreen.tsx —
/// same layout (small bordered logo tile, "Mithrad", the offline tagline,
/// ONE password field in a single bordered card, the Unlock button with a
/// lock glyph, then the quiet footer links), same palette, and the same
/// behavior on a wrong password: an inline error, nothing else.
///
/// Two deliberate departures from the earlier Flutter version:
///
/// 1. A wrong password no longer calls PanicHideController.hide(). That
///    was a whole-screen, featureless black cover with an undiscoverable
///    gesture to get back — so every typo made the app look locked/broken
///    and, because the cover never says what it is, read as "any password
///    unlocks, then black screen". The desktop app answers a wrong
///    password with "Invalid password"; this now does the same. The panic
///    cover is still available for an actual panic situation (see
///    panic_screen.dart), just not as the response to a typo.
/// 2. The password fingerprint phrase box is gone: it does not exist in
///    the desktop app, and it was the single most visually divergent
///    element on this screen.
///
/// Duress suffix handling is unchanged: a typed password ending in the
/// configured suffix still fires the real wipe, checked before anything
/// else, exactly as before.
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key});

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final typed = _passwordController.text;
    if (typed.isEmpty || _loading) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    final auth = context.read<AuthProvider>();
    final vault = context.read<VaultProvider>();
    final config = context.read<AppConfig>();

    // Duress check runs FIRST and independently of password correctness:
    // anything typed that ends in the configured suffix trips it.
    final isDuress = await vault.checkDuressSuffix(typed);
    if (isDuress) {
      await vault.triggerDuressWipe(typed);
      auth.duressUnlock();
      if (!mounted) return;
      setState(() => _loading = false);
      _passwordController.clear();
      Navigator.pushReplacementNamed(context, AppRoute.vault.path);
      return;
    }

    auth.beginAuthenticating();
    final ok = await vault.unlock(typed);
    auth.completeUnlock(passwordCorrect: ok);

    if (!mounted) return;
    setState(() {
      _loading = false;
      // The desktop app's exact wording for a failed unlock, unless the
      // provider has something more specific to say (an unreadable or
      // incompatible vault file, which no password can open) -- that case
      // has to be distinguishable or "Reset vault" is undiscoverable.
      _error = ok ? null : (vault.error ?? 'Invalid password.');
    });

    if (!ok) {
      _passwordController.clear();
      return;
    }

    auth.startAutoLockTimer(config.autoLockMinutes);
    _passwordController.clear();
    if (auth.hasMoreSteps) {
      Navigator.pushNamed(context, AppRoute.authChain.path);
    } else if (auth.isUnlocked) {
      Navigator.pushReplacementNamed(context, AppRoute.vault.path);
    }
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
              constraints: const BoxConstraints(maxWidth: 384),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 40),
                  _buildForm(),
                  const SizedBox(height: 20),
                  Text(
                    'No internet. No cloud. No traces.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () => Navigator.pushNamed(context, AppRoute.recovery.path),
                    child: Text(
                      'Lost access? Recover with emergency shares',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
                    ),
                  ),
                  // Wrap, not Row: at the 384px max width these two links
                  // and their separator are a few pixels too wide, which
                  // drew a yellow/black overflow stripe (and clipped the
                  // label in release) on narrow phones.
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _footerLink(
                        label: 'Forgot password?',
                        onPressed: _loading
                            ? null
                            : () => Navigator.pushNamed(
                                context, AppRoute.forgotPassword.path),
                      ),
                      Text(
                        '·',
                        style: TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
                      ),
                      _footerLink(
                        label: 'Reset vault',
                        dimmed: true,
                        onPressed:
                            _loading ? null : () => showFactoryResetDialog(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _footerLink({
    required String label,
    required VoidCallback? onPressed,
    bool dimmed = false,
  }) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: dimmed
              ? AppColors.onSurfaceVariant.withValues(alpha: 0.75)
              : AppColors.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.30)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Image.asset('assets/icon.png', fit: BoxFit.contain),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Mithrad',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            color: AppColors.onSurface,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Offline · Encrypted · Coercion-Resistant',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _buildForm() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.graphiteDeep,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _passwordController,
            autofocus: true,
            enabled: !_loading,
            obscureText: _obscure,
            onSubmitted: (_) => _unlock(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            style: TextStyle(fontSize: 14, color: AppColors.onSurface),
            decoration: InputDecoration(
              hintText: 'Master password',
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
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 18,
                  color: AppColors.onSurfaceVariant,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(fontSize: 12, color: AppColors.error),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _loading ? null : _unlock,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.4),
                disabledForegroundColor: AppColors.onPrimary.withValues(alpha: 0.6),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _loading
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation(AppColors.onPrimary.withValues(alpha: 0.7)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text('Unlocking...',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.lock_outline, size: 16, color: AppColors.onPrimary),
                        const SizedBox(width: 8),
                        Text('Unlock',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
