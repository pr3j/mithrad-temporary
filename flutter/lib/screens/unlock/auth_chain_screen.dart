import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/routing/app_router.dart';
import '../../providers/auth/auth_provider.dart';
import '../../vault/models/auth_chain.dart';
import '../../shared/widgets/mithrad_card.dart';

/// Walks through the person's configured multi-step auth chain (password
/// and/or TOTP steps). Passkey/security-key steps existed here once --
/// removed along with the whole biometric-unlock feature (see
/// AuthProvider's doc comment on why) rather than left half-supported.
class AuthChainScreen extends StatefulWidget {
  const AuthChainScreen({super.key});

  @override
  State<AuthChainScreen> createState() => _AuthChainScreenState();
}

class _AuthChainScreenState extends State<AuthChainScreen> {
  final _answerController = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _answerController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    setState(() => _loading = true);
    final auth = context.read<AuthProvider>();
    final ok = await auth.verifyAuthStep(_answerController.text);
    setState(() => _loading = false);
    _answerController.clear();
    if (ok && mounted) {
      if (auth.isUnlocked) {
        Navigator.pushReplacementNamed(context, AppRoute.vault.path);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final step = auth.currentAuthStep < auth.totalSteps
        ? auth.authChain.steps[auth.currentAuthStep]
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Text('Verify Identity', style: AppTypography.textTheme.displaySmall),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LinearProgressIndicator(
              value: auth.totalSteps > 0 ? auth.currentAuthStep / auth.totalSteps : 0,
              backgroundColor: AppColors.charcoalSoft,
              valueColor: const AlwaysStoppedAnimation(AppColors.copperSecurity),
            ),
            const SizedBox(height: 8),
            Text(
              'Step ${auth.currentAuthStep + 1} of ${auth.totalSteps}',
              style: AppTypography.textTheme.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            if (step != null) ...[
              MithradCard(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        step.kind == StepKind.password ? Icons.lock_outline : Icons.timer_outlined,
                        size: 40,
                        color: AppColors.copperSecurity,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        step.question.isNotEmpty
                            ? step.question
                            : _labelForKind(step.kind),
                        style: AppTypography.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 24),
                      if (step.kind == StepKind.password) ...[
                        TextField(
                          controller: _answerController,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Enter your master password',
                          ),
                          onSubmitted: (_) => _verify(),
                        ),
                      ] else if (step.kind == StepKind.totp) ...[
                        TextField(
                          controller: _answerController,
                          maxLength: 6,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '6-digit TOTP code',
                            counterText: '',
                          ),
                          onSubmitted: (_) => _verify(),
                        ),
                      ],
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: _loading ? null : _verify,
                        child: _loading
                            ? const SizedBox(
                                width: 20, height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text('Verify', style: AppTypography.textTheme.labelLarge),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _labelForKind(StepKind kind) => switch (kind) {
        StepKind.password => 'Enter your master password',
        StepKind.totp => 'Enter the 6-digit code from your authenticator app',
      };
}
