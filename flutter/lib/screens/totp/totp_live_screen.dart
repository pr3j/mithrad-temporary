import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../crypto/crypto_service_provider.dart';
import '../../vault/models/entry.dart';
import '../../shared/widgets/mithrad_card.dart';

class TotpLiveScreen extends StatefulWidget {
  final String? entryId;
  final String? title;
  final String? account;
  final List<int>? secretBytes;
  final TotpConfigData? config;

  const TotpLiveScreen({
    super.key,
    this.entryId,
    this.title,
    this.account,
    this.secretBytes,
    this.config,
  });

  @override
  State<TotpLiveScreen> createState() => _TotpLiveScreenState();
}

class _TotpLiveScreenState extends State<TotpLiveScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animCtrl;
  String _code = '------';
  String _account = '';
  int _period = 30;
  int _digits = 6;
  String _algorithm = 'SHA1';
  TotpKind _kind = TotpKind.totp;

  Timer? _codeTimer;

  @override
  void initState() {
    super.initState();
    _period = widget.config?.period ?? 30;
    _digits = widget.config?.digits ?? 6;
    _algorithm = widget.config?.algorithm ?? 'SHA1';
    _kind = widget.config?.kind ?? TotpKind.totp;
    _account = widget.account ?? widget.title ?? 'Mithrad';

    _animCtrl = AnimationController(
      vsync: this,
      duration: Duration(seconds: _period),
    )..repeat();
    _animCtrl.addListener(() => setState(() {}));

    _generateCode();
    _codeTimer = Timer.periodic(const Duration(seconds: 1), (_) => _generateCode());
  }

  @override
  void dispose() {
    _animCtrl.removeListener(() {});
    _animCtrl.dispose();
    _codeTimer?.cancel();
    super.dispose();
  }

  Future<void> _generateCode() async {
    if (widget.secretBytes == null) return;
    try {
      final crypto = CryptoServiceProvider.instance;
      final code = await crypto.totpCode(
        secret: widget.secretBytes!,
        digits: _digits,
        period: _period,
        algorithm: _algorithm,
      );
      if (mounted) setState(() => _code = code);
    } catch (_) {
      if (mounted) setState(() => _code = '------');
    }
  }

  @override
  Widget build(BuildContext context) {
    final period = _period.toDouble();
    final elapsed = _animCtrl.value * period;
    final remaining = period - elapsed;
    final progress = remaining / period;

    return Scaffold(
      appBar: AppBar(title: Text('TOTP Code', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    const Icon(Icons.timer, color: AppColors.copperSecurity, size: 48),
                    const SizedBox(height: 16),
                    Text(_kind == TotpKind.steam ? 'Steam Code' : 'Current Code',
                      style: AppTypography.textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      )),
                    const SizedBox(height: 12),
                    Text(_code,
                      style: AppTypography.textTheme.displayLarge?.copyWith(
                        fontFamily: 'JetBrainsMono',
                        fontSize: _kind == TotpKind.steam ? 36 : 48,
                        letterSpacing: 8,
                        color: AppColors.copperSecurity,
                      )),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: 64, height: 64,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 64, height: 64,
                            child: CircularProgressIndicator(
                              value: progress,
                              strokeWidth: 4,
                              backgroundColor: AppColors.charcoalSoft,
                              valueColor: AlwaysStoppedAnimation(
                                remaining < 5 ? AppColors.error : AppColors.copperSecurity,
                              ),
                            ),
                          ),
                          Text('${remaining.ceil()}',
                            style: AppTypography.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            )),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _code));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Code copied')),
                          );
                        },
                        icon: const Icon(Icons.copy),
                        label: Text('Copy Code'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.copperSecurity,
                          side: const BorderSide(color: AppColors.copperSecurity),
                        ),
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
                    const Icon(Icons.account_circle_outlined, color: AppColors.copperSecurity),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Account', style: AppTypography.textTheme.labelSmall?.copyWith(
                            color: AppColors.onSurfaceVariant,
                          )),
                          Text(_account, style: AppTypography.textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
