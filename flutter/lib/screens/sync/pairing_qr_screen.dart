import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../sync/sync_service.dart';

/// Admin-side pairing screen: shows a QR code the joining device scans.
/// The physical act of scanning -- one device's camera pointed at
/// another device the person has in hand -- is the actual trust anchor
/// here (see pairing.dart's PairingOffer doc), not anything over the
/// network. Regenerates on a timer once the offer's 5-minute window
/// (PairingOffer.create's default) is likely to have expired, rather
/// than leaving a dead QR code on screen with no explanation.
class PairingQrScreen extends StatefulWidget {
  const PairingQrScreen({super.key});

  @override
  State<PairingQrScreen> createState() => _PairingQrScreenState();
}

class _PairingQrScreenState extends State<PairingQrScreen> {
  String? _payload;
  DateTime? _generatedAt;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  void _generate() {
    setState(() {
      _payload = SyncService.instance.generatePairingQr();
      _generatedAt = DateTime.now();
    });
  }

  @override
  Widget build(BuildContext context) {
    final expired = _generatedAt != null &&
        DateTime.now().difference(_generatedAt!) > const Duration(minutes: 5);

    return Scaffold(
      appBar: AppBar(title: Text('Pair a Device', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(
              'On the new device, choose "Join an existing vault group" and scan this code.',
              style: AppTypography.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            if (_payload == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Text('Could not generate a pairing code -- admin key not unlocked.'),
              )
            else
              MithradCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Opacity(
                      opacity: expired ? 0.25 : 1.0,
                      child: QrImageView(
                        data: _payload!,
                        version: QrVersions.auto,
                        size: 240,
                        backgroundColor: Colors.white,
                      ),
                    ),
                    if (expired) ...[
                      const SizedBox(height: 16),
                      Text('This code has expired.', style: AppTypography.textTheme.bodySmall?.copyWith(
                        color: AppColors.error,
                      )),
                      const SizedBox(height: 8),
                      ElevatedButton(onPressed: _generate, child: const Text('Generate a new code')),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 16),
            if (!expired && _payload != null)
              Text('Valid for 5 minutes from generation.',
                  style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
