import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../crypto/crypto_service_provider.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../shared/widgets/mithrad_button.dart';
import '../../shared/widgets/mithrad_switch.dart';
import '../../shared/widgets/mithrad_section_header.dart';

enum GenMode { random, diceware, pin, pronounceable, appleStyle }

class GeneratorScreen extends StatefulWidget {
  const GeneratorScreen({super.key});

  @override
  State<GeneratorScreen> createState() => _GeneratorScreenState();
}

class _GeneratorScreenState extends State<GeneratorScreen> {
  GenMode _mode = GenMode.random;
  int _length = 24;
  int _wordCount = 6;
  int _pinLength = 6;
  bool _uppercase = true;
  bool _lowercase = true;
  bool _digits = true;
  bool _symbols = true;
  String _password = '';
  double _entropy = 0;
  final List<_HistoryItem> _history = [];
  bool _showHistory = false;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  final _lengthCtrl = TextEditingController(text: '24');

  @override
  void dispose() {
    _lengthCtrl.dispose();
    super.dispose();
  }

  void _generate() {
    final crypto = CryptoServiceProvider.instance;
    _password = switch (_mode) {
      GenMode.random => crypto.generatePassword(
        length: _length,
        uppercase: _uppercase,
        lowercase: _lowercase,
        digits: _digits,
        symbols: _symbols,
      ),
      GenMode.diceware => crypto.generateDiceware(wordCount: _wordCount).join(' '),
      GenMode.pin => crypto.generatePin(length: _pinLength),
      GenMode.pronounceable => crypto.generatePronounceable(length: _length),
      GenMode.appleStyle => crypto.generateAppleStyle(groups: (_length ~/ 4).clamp(2, 12)),
    };
    _entropy = _calcEntropy();
    _history.insert(0, _HistoryItem(password: _password, entropy: _entropy, timestamp: DateTime.now()));
    if (_history.length > 50) _history.removeLast();
    setState(() {});
  }

  double _modeMaxEntropy() => switch (_mode) {
    GenMode.random => 256,
    GenMode.diceware => _wordCount * 12.9,
    GenMode.pin => _pinLength * 3.32,
    GenMode.pronounceable => 256,
    GenMode.appleStyle => _length * 2.5,
  };

  double _calcEntropy() {
    double pool = 0;
    if (_uppercase) pool += 26;
    if (_lowercase) pool += 26;
    if (_digits) pool += 10;
    if (_symbols) pool += 33;
    if (pool == 0) return 0;
    return _length * (log(pool) / log(2));
  }

  double _entropyFraction() {
    return (_entropy / _modeMaxEntropy()).clamp(0.0, 1.0);
  }

  Color _strengthColor() {
    if (_entropy >= 128) return AppColors.strengthExcellent;
    if (_entropy >= 60) return AppColors.strengthStrong;
    if (_entropy >= 36) return AppColors.strengthFair;
    if (_entropy >= 28) return AppColors.strengthWeak;
    return AppColors.strengthVeryWeak;
  }

  String _strengthLabel() {
    if (_entropy >= 128) return 'Excellent';
    if (_entropy >= 60) return 'Strong';
    if (_entropy >= 36) return 'Fair';
    if (_entropy >= 28) return 'Weak';
    return 'Very Weak';
  }

  Widget _slider({
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
    required String displayValue,
  }) {
    return MithradCard(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MithradSectionHeader(
              label: 'Sequence Length',
              description: 'Determines cryptographic complexity',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: AppColors.copperSecurity,
                      inactiveTrackColor: AppColors.outlineVariant,
                      thumbColor: AppColors.copperSecurity,
                      overlayColor: AppColors.copperSecurity.withValues(alpha: 0.2),
                      trackHeight: 4,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12),
                    ),
                    child: Slider(value: value, min: min, max: max, divisions: divisions, onChanged: onChanged),
                  ),
                ),
                const SizedBox(width: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.5)),
                  ),
                  child: Text(displayValue, style: AppTypography.textTheme.labelMedium?.copyWith(
                    color: AppColors.primary,
                  )),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLengthControl() {
    return MithradCard(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MithradSectionHeader(
              label: 'Sequence Length',
              description: 'Determines cryptographic complexity',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: AppColors.copperSecurity,
                      inactiveTrackColor: AppColors.outlineVariant,
                      thumbColor: AppColors.copperSecurity,
                      overlayColor: AppColors.copperSecurity.withValues(alpha: 0.2),
                      trackHeight: 4,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12),
                    ),
                    child: Slider(
                      value: _length.toDouble(), min: 8, max: 4096, divisions: 4088,
                      onChanged: (v) { _length = v.round(); _lengthCtrl.text = '$_length'; _generate(); },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 70,
                  child: TextField(
                    controller: _lengthCtrl,
                    keyboardType: TextInputType.number,
                    style: AppTypography.textTheme.labelMedium?.copyWith(color: AppColors.primary),
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: AppColors.outlineVariant.withValues(alpha: 0.5)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: AppColors.outlineVariant.withValues(alpha: 0.5)),
                      ),
                    ),
                    onSubmitted: (v) {
                      final parsed = int.tryParse(v);
                      if (parsed != null && parsed >= 8 && parsed <= 4096) {
                        _length = parsed;
                        _generate();
                      } else {
                        _lengthCtrl.text = '$_length';
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWordCountControl() {
    return _slider(
      value: _wordCount.toDouble(), min: 3, max: 12, divisions: 9,
      displayValue: '$_wordCount',
      onChanged: (v) { _wordCount = v.round(); _generate(); },
    );
  }

  Widget _buildPinLengthControl() {
    return _slider(
      value: _pinLength.toDouble(), min: 4, max: 12, divisions: 8,
      displayValue: '$_pinLength',
      onChanged: (v) { _pinLength = v.round(); _generate(); },
    );
  }

  Widget _buildAppleStyleControl() {
    return _slider(
      value: (_length ~/ 4).toDouble(), min: 2, max: 12, divisions: 10,
      displayValue: '${(_length ~/ 4).clamp(2, 12)}',
      onChanged: (v) { _length = v.round() * 4; _generate(); },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Generator', style: AppTypography.textTheme.displaySmall),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          MithradSectionHeader(
            label: 'Cryptographic Key Generator',
            description: 'Construct high-entropy secrets utilizing local cryptographic operations.',
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: GenMode.values.map((m) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _ModeChip(
                  label: m.name.replaceAllMapped(RegExp(r'[A-Z]'), (match) => ' ${match.group(0)}').trim(),
                  selected: _mode == m,
                  onTap: () { _mode = m; _generate(); },
                ),
              )).toList(),
            ),
          ),
          const SizedBox(height: 12),
          if (_mode == GenMode.random || _mode == GenMode.pronounceable) _buildLengthControl(),
          if (_mode == GenMode.diceware) _buildWordCountControl(),
          if (_mode == GenMode.pin) _buildPinLengthControl(),
          if (_mode == GenMode.appleStyle) _buildAppleStyleControl(),
          const SizedBox(height: 16),
          MithradCard(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('OUTPUT SEQUENCE', style: AppTypography.textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant, letterSpacing: 0.1,
                      )),
                      const Spacer(),
                      Container(width: 8, height: 8,
                          decoration: BoxDecoration(color: AppColors.primary, shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text('LIVE', style: AppTypography.textTheme.labelSmall?.copyWith(
                        color: AppColors.primary, letterSpacing: 0.1,
                      )),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.5)),
                    ),
                    child: Text(_password, style: AppTypography.textTheme.labelLarge?.copyWith(
                      fontFamily: 'JetBrainsMono', letterSpacing: 2, color: AppColors.primary,
                    )),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _strengthColor().withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          _strengthLabel(),
                          style: AppTypography.textTheme.labelSmall?.copyWith(
                            color: _strengthColor(),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.copy_outlined, color: AppColors.copperSecurity, size: 20),
                        tooltip: 'Copy to clipboard',
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _password));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Password copied to clipboard'), duration: Duration(seconds: 2)),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ENTROPY LEVEL', style: AppTypography.textTheme.labelSmall?.copyWith(
                              color: AppColors.onSurfaceVariant, letterSpacing: 0.1,
                            )),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: _entropyFraction(),
                                backgroundColor: AppColors.surface,
                                valueColor: const AlwaysStoppedAnimation(AppColors.copperSecurity),
                                minHeight: 6,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text('${_entropy.round()} bits', style: AppTypography.textTheme.labelSmall?.copyWith(
                        color: AppColors.copperSecurity, fontWeight: FontWeight.bold,
                      )),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_mode == GenMode.random) ...[
            const SizedBox(height: 24),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CHARACTER SETS', style: AppTypography.textTheme.labelSmall?.copyWith(
                      color: AppColors.onSurfaceVariant, letterSpacing: 0.1,
                    )),
                    Divider(color: AppColors.outlineVariant, height: 24),
                    _ToggleRow(label: 'Uppercase', chars: 'A-Z', value: _uppercase,
                        color: AppColors.primary, onChanged: (v) { _uppercase = v; _generate(); }),
                    Divider(color: AppColors.outlineVariant, height: 16),
                    _ToggleRow(label: 'Lowercase', chars: 'a-z', value: _lowercase,
                        color: AppColors.secondary, onChanged: (v) { _lowercase = v; _generate(); }),
                    Divider(color: AppColors.outlineVariant, height: 16),
                    _ToggleRow(label: 'Numerals', chars: '0-9', value: _digits,
                        color: AppColors.tertiary, onChanged: (v) { _digits = v; _generate(); }),
                    Divider(color: AppColors.outlineVariant, height: 16),
                    _ToggleRow(label: 'Symbols', chars: '!@#\$%^&*', value: _symbols,
                        color: AppColors.error, onChanged: (v) { _symbols = v; _generate(); }),
                  ],
                ),
              ),
            ),
          ],
            const SizedBox(height: 24),
          Row(children: [
            Expanded(child: MithradButton(label: 'Synthesize Key', icon: Icons.autorenew, onPressed: _generate)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: MithradOutlineButton(
                label: '${_showHistory ? 'Hide' : 'Show'} History (${_history.length})',
                icon: Icons.history,
                onPressed: () => setState(() => _showHistory = !_showHistory),
              ),
            ),
          ]),
          if (_showHistory && _history.isNotEmpty) ...[
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('SESSION HISTORY', style: AppTypography.textTheme.labelSmall?.copyWith(
                          color: AppColors.onSurfaceVariant, letterSpacing: 0.1,
                        )),
                        const Spacer(),
                        Text('Cleared on app close', style: AppTypography.textTheme.labelSmall?.copyWith(
                          color: AppColors.onSurfaceVariant, fontSize: 9,
                        )),
                      ],
                    ),
                    Divider(color: AppColors.outlineVariant, height: 16),
                    ..._history.asMap().entries.map((entry) {
                      final i = entry.key;
                      final item = entry.value;
                      final color = _strengthColorForBits(item.entropy);
                      final label = _strengthLabelForBits(item.entropy);
                      return Padding(
                        padding: EdgeInsets.only(bottom: i < _history.length - 1 ? 8 : 0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.password, style: AppTypography.textTheme.labelSmall?.copyWith(
                                    fontFamily: 'JetBrainsMono', color: AppColors.primary,
                                  ), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Text(label, style: AppTypography.textTheme.labelSmall?.copyWith(
                                        color: color, fontSize: 9, fontWeight: FontWeight.bold,
                                      )),
                                      const SizedBox(width: 8),
                                      Text('${item.entropy.round()} bits', style: AppTypography.textTheme.labelSmall?.copyWith(
                                        color: AppColors.onSurfaceVariant, fontSize: 9,
                                      )),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${item.timestamp.hour.toString().padLeft(2, '0')}:${item.timestamp.minute.toString().padLeft(2, '0')}',
                                        style: AppTypography.textTheme.labelSmall?.copyWith(
                                          color: AppColors.onSurfaceVariant, fontSize: 9,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(Icons.copy_outlined, size: 16, color: AppColors.outline),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: item.password));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Copied'), duration: Duration(seconds: 1)),
                                );
                              },
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}

class _HistoryItem {
  final String password;
  final double entropy;
  final DateTime timestamp;

  const _HistoryItem({required this.password, required this.entropy, required this.timestamp});
}

Color _strengthColorForBits(double bits) {
  if (bits >= 128) return AppColors.strengthExcellent;
  if (bits >= 60) return AppColors.strengthStrong;
  if (bits >= 36) return AppColors.strengthFair;
  if (bits >= 28) return AppColors.strengthWeak;
  return AppColors.strengthVeryWeak;
}

String _strengthLabelForBits(double bits) {
  if (bits >= 128) return 'Excellent';
  if (bits >= 60) return 'Strong';
  if (bits >= 36) return 'Fair';
  if (bits >= 28) return 'Weak';
  return 'Very Weak';
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.copperSecurity.withValues(alpha: 0.2) : AppColors.charcoalSoft,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: selected ? AppColors.copperSecurity : AppColors.outlineVariant),
        ),
        child: Text(label.toUpperCase(), style: AppTypography.textTheme.labelSmall?.copyWith(
          color: selected ? AppColors.copperSecurity : AppColors.onSurfaceVariant,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          letterSpacing: 0.05,
        )),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final String label;
  final String chars;
  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;

  const _ToggleRow({required this.label, required this.chars, required this.value, required this.color, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 32, height: 32,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.5)),
          ),
          child: Center(child: Text(chars, style: AppTypography.textTheme.labelSmall?.copyWith(
            color: color, fontSize: 11,
          ))),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: AppTypography.textTheme.bodyMedium)),
        MithradSwitch(value: value, onChanged: onChanged),
      ],
    );
  }
}
