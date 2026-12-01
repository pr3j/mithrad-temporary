import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/models/tier.dart';
import '../../vault/providers/vault_provider.dart';

/// Quick re-auth gate shown before a locked security tier's entries
/// become visible. Verifies against that tier's real hashed PIN (see
/// tier_lock.dart) via [VaultProvider.verifyTierPin] -- never a local
/// length check, and never anything that can succeed without the
/// provider confirming it.
class PinGateScreen extends StatefulWidget {
  final Tier tier;
  final VoidCallback onVerified;

  const PinGateScreen({super.key, required this.tier, required this.onVerified});

  @override
  State<PinGateScreen> createState() => _PinGateScreenState();
}

class _PinGateScreenState extends State<PinGateScreen> {
  final _controller = TextEditingController();
  bool _error = false;
  bool _checking = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_controller.text.length < 4 || _checking) return;
    setState(() { _checking = true; _error = false; });
    final vault = context.read<VaultProvider>();
    final ok = await vault.verifyTierPin(widget.tier, _controller.text);
    if (!mounted) return;
    if (ok) {
      widget.onVerified();
      Navigator.pop(context);
    } else {
      setState(() { _error = true; _checking = false; });
      _controller.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('PIN Required', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, color: AppColors.copperSecurity, size: 64),
            const SizedBox(height: 24),
            Text('Enter PIN to view ${widget.tier.label} tier entries',
                style: AppTypography.textTheme.bodyLarge, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: _controller,
                  obscureText: true,
                  maxLength: 6,
                  enabled: !_checking,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  onSubmitted: (_) => _submit(),
                  style: AppTypography.textTheme.displayMedium?.copyWith(
                    letterSpacing: 8,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    border: InputBorder.none,
                    errorText: _error ? 'Incorrect PIN' : null,
                    hintText: '\u2022\u2022\u2022\u2022\u2022\u2022',
                    hintStyle: AppTypography.textTheme.displayMedium?.copyWith(
                      color: AppColors.onSurfaceVariant,
                      letterSpacing: 8,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _checking ? null : _submit,
                child: _checking
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Unlock'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
