import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/theme_tokens.dart';
import '../../providers/theme_provider.dart';
import '../../services/import_export_service.dart';
import '../../shared/widgets/mithrad_card.dart';

class ThemeEditorScreen extends StatefulWidget {
  const ThemeEditorScreen({super.key});

  @override
  State<ThemeEditorScreen> createState() => _ThemeEditorScreenState();
}

class _ThemeEditorScreenState extends State<ThemeEditorScreen> {
  double _cardRadius = 24;
  String _selectedAccent = 'Copper';
  final _accents = ['Copper', 'Gold', 'Teal', 'Ruby', 'Amethyst'];

  // Full custom-theme editor state — mirrors the desktop app's editor.
  // Starts from whatever custom theme is already active, or the current
  // built-in dark/light defaults if none is.
  bool _customLoaded = false;
  late ThemeTokens _tokens;
  final _nameController = TextEditingController(text: 'My Theme');
  bool _savedFlash = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _apply(ThemeTokens next) {
    setState(() => _tokens = next);
    context.read<ThemeProvider>().setCustomTokens(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    _selectedAccent = theme.accentColor;
    _cardRadius = theme.cardRadius;
    if (!_customLoaded) {
      _tokens = theme.customTokens ?? (theme.isDark ? ThemeTokens.darkDefaults : ThemeTokens.lightDefaults);
      _customLoaded = true;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Theme Editor', style: AppTypography.textTheme.displaySmall),
        actions: [
          IconButton(
            tooltip: 'Export theme',
            icon: const Icon(Icons.download),
            onPressed: () => _exportTheme(context),
          ),
          IconButton(
            tooltip: 'Import theme',
            icon: const Icon(Icons.upload),
            onPressed: () => _importTheme(context),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            Text('Accent Color', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _accents.map((a) => ChoiceChip(
                label: Text(a, style: AppTypography.textTheme.labelSmall),
                selected: _selectedAccent == a,
                onSelected: (v) {
                  if (v) theme.setAccentColor(a);
                },
                selectedColor: theme.customAccent.withValues(alpha: 0.3),
                backgroundColor: AppColors.charcoalSoft,
                labelStyle: TextStyle(
                  color: _selectedAccent == a ? AppColors.onSurface : AppColors.onSurfaceVariant,
                ),
              )).toList(),
            ),
            const SizedBox(height: 24),
            Text('Card Radius', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${_cardRadius.round()}px', style: AppTypography.textTheme.bodyMedium),
                    Slider(
                      value: _cardRadius,
                      min: 0,
                      max: 40,
                      divisions: 8,
                      onChanged: (v) => theme.setCardRadius(v),
                      activeColor: theme.customAccent,
                      inactiveColor: AppColors.charcoalSoft,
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
                    Expanded(
                      child: Text('Dark Mode', style: AppTypography.textTheme.bodyMedium),
                    ),
                    Switch(
                      value: theme.isDark,
                      activeThumbColor: theme.customAccent,
                      onChanged: (v) => theme.setMode(v ? ThemeMode.dark : ThemeMode.light),
                    ),
                  ],
                ),
              ),
            ),

            const Divider(height: 48),

            Row(
              children: [
                Expanded(
                  child: Text('Full Custom Theme', style: AppTypography.textTheme.bodyLarge?.copyWith(
                    color: AppColors.copperSecurity,
                  )),
                ),
                if (theme.customTokens != null)
                  TextButton(
                    onPressed: () => theme.setCustomTokens(null),
                    child: const Text('Turn off'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Every color the app uses, tunable directly — for when the accent '
              'picker above isn\'t enough.',
              style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _apply(ThemeTokens.darkDefaults),
                    icon: const Icon(Icons.restart_alt, size: 16),
                    label: const Text('Reset: Dark'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _apply(ThemeTokens.lightDefaults),
                    icon: const Icon(Icons.restart_alt, size: 16),
                    label: const Text('Reset: Light'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('FONT SIZE', style: AppTypography.textTheme.labelSmall?.copyWith(
                      color: AppColors.onSurfaceVariant, letterSpacing: 1.2,
                    )),
                    Row(
                      children: [
                        const Text('11px'),
                        Expanded(
                          child: Slider(
                            value: _tokens.fontSizeBase.clamp(11, 18),
                            min: 11, max: 18, divisions: 7,
                            activeColor: AppColors.copperSecurity,
                            onChanged: (v) => _apply(_tokens.copyWith(fontSizeBase: v)),
                          ),
                        ),
                        const Text('18px'),
                        const SizedBox(width: 8),
                        Text('${_tokens.fontSizeBase.round()}px', style: AppTypography.textTheme.labelSmall),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            ..._sections(),

            const SizedBox(height: 16),
            Text('LIVE PREVIEW', style: AppTypography.textTheme.labelSmall?.copyWith(
              color: AppColors.onSurfaceVariant, letterSpacing: 1.2,
            )),
            const SizedBox(height: 8),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 8, runSpacing: 8,
                  children: [
                    _previewChip('Normal text', _tokens.text, _tokens.card),
                    _previewChip('Accent', _tokens.accent, _tokens.accent.withValues(alpha: 0.1)),
                    _previewChip('Danger', _tokens.danger, _tokens.danger.withValues(alpha: 0.1)),
                    _previewChip('Success', _tokens.ok, _tokens.ok.withValues(alpha: 0.1)),
                    _previewChip('Warning', _tokens.warn, _tokens.warn.withValues(alpha: 0.1)),
                    _previewDot('Low', _tokens.low),
                    _previewDot('Mid', _tokens.mid),
                    _previewDot('High', _tokens.high),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),
            Text('SAVE THEME', style: AppTypography.textTheme.labelSmall?.copyWith(
              color: AppColors.onSurfaceVariant, letterSpacing: 1.2,
            )),
            const SizedBox(height: 8),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _nameController,
                            decoration: const InputDecoration(hintText: 'Theme name…'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          onPressed: () async {
                            final name = _nameController.text.trim();
                            if (name.isEmpty) return;
                            await theme.saveNamedTheme(name, _tokens);
                            setState(() => _savedFlash = true);
                            Future.delayed(const Duration(milliseconds: 1400), () {
                              if (mounted) setState(() => _savedFlash = false);
                            });
                          },
                          icon: Icon(_savedFlash ? Icons.check : Icons.add, size: 16),
                          label: Text(_savedFlash ? 'Saved!' : 'Save'),
                        ),
                      ],
                    ),
                    if (theme.savedThemes.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('Saved themes:', style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      ...theme.savedThemes.map((t) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextButton(
                                onPressed: () {
                                  _apply(t.tokens);
                                  _nameController.text = t.name;
                                },
                                child: Align(alignment: Alignment.centerLeft, child: Text(t.name)),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () => theme.deleteNamedTheme(t.name),
                            ),
                          ],
                        ),
                      )),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _sections() {
    Widget section(String title, List<Widget> rows) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(), style: AppTypography.textTheme.labelSmall?.copyWith(
            color: AppColors.onSurfaceVariant, letterSpacing: 1.2,
          )),
          const SizedBox(height: 8),
          MithradCard(child: Column(children: rows)),
        ],
      ),
    );

    return [
      section('Background', [
        _tokenRow('Page background', 'Outermost background', _tokens.bg, (c) => _apply(_tokens.copyWith(bg: c))),
        _tokenRow('Surface / panel', 'Cards, headers, sidebars', _tokens.surface, (c) => _apply(_tokens.copyWith(surface: c))),
        _tokenRow('Card background', 'Entry cards, input backgrounds', _tokens.card, (c) => _apply(_tokens.copyWith(card: c))),
        _tokenRow('Border', 'All dividers and borders', _tokens.border, (c) => _apply(_tokens.copyWith(border: c)), last: true),
      ]),
      section('Text', [
        _tokenRow('Primary text', 'Main readable text', _tokens.text, (c) => _apply(_tokens.copyWith(text: c))),
        _tokenRow('Muted text', 'Labels, timestamps, secondary info', _tokens.muted, (c) => _apply(_tokens.copyWith(muted: c)), last: true),
      ]),
      section('Accent & Semantic', [
        _tokenRow('Accent (primary)', 'Buttons, links, active states', _tokens.accent, (c) => _apply(_tokens.copyWith(accent: c))),
        _tokenRow('Accent (secondary)', 'Gradient start, hover states', _tokens.accent2, (c) => _apply(_tokens.copyWith(accent2: c))),
        _tokenRow('Danger / error', 'Delete, breach warnings', _tokens.danger, (c) => _apply(_tokens.copyWith(danger: c))),
        _tokenRow('Warning', 'Expiry, caution', _tokens.warn, (c) => _apply(_tokens.copyWith(warn: c))),
        _tokenRow('Success', 'Saved, clean passwords', _tokens.ok, (c) => _apply(_tokens.copyWith(ok: c)), last: true),
      ]),
      section('Tier Colours', [
        _tokenRow('Low tier (Decoy)', 'Green — junk/decoy entries', _tokens.low, (c) => _apply(_tokens.copyWith(low: c))),
        _tokenRow('Mid tier (Daily)', 'Yellow — everyday use entries', _tokens.mid, (c) => _apply(_tokens.copyWith(mid: c))),
        _tokenRow('High tier (Sensitive)', 'Red — banking, crypto, identity', _tokens.high, (c) => _apply(_tokens.copyWith(high: c)), last: true),
      ]),
      section('Gradient', [
        _tokenRow('Gradient start', 'Lock screen gradient begin', _tokens.gradientStart, (c) => _apply(_tokens.copyWith(gradientStart: c))),
        _tokenRow('Gradient end', 'Lock screen gradient end', _tokens.gradientEnd, (c) => _apply(_tokens.copyWith(gradientEnd: c)), last: true),
      ]),
    ];
  }

  Widget _tokenRow(String label, String hint, Color value, ValueChanged<Color> onChanged, {bool last = false}) {
    return Container(
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: AppColors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _pickColor(value, onChanged),
            child: Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: value,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.outline, width: 2),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTypography.textTheme.bodyMedium),
                Text(hint, style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant)),
              ],
            ),
          ),
          SizedBox(
            width: 90,
            child: TextFormField(
              key: ValueKey(ThemeTokens.hexOf(value)),
              initialValue: ThemeTokens.hexOf(value),
              textAlign: TextAlign.right,
              style: AppTypography.textTheme.labelSmall?.copyWith(fontFamily: 'monospace'),
              decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
              onFieldSubmitted: (v) {
                final c = ThemeTokens.tryParseHex(v);
                if (c != null) onChanged(c);
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickColor(Color initial, ValueChanged<Color> onChanged) async {
    var r = (initial.r * 255).round();
    var g = (initial.g * 255).round();
    var b = (initial.b * 255).round();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('Pick a color'),
          content: SizedBox(
            width: 280,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: Color.fromARGB(255, r, g, b),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.outline),
                  ),
                ),
                const SizedBox(height: 16),
                _rgbSlider('R', r, (v) { r = v; onChanged(Color.fromARGB(255, r, g, b)); setDialogState(() {}); }),
                _rgbSlider('G', g, (v) { g = v; onChanged(Color.fromARGB(255, r, g, b)); setDialogState(() {}); }),
                _rgbSlider('B', b, (v) { b = v; onChanged(Color.fromARGB(255, r, g, b)); setDialogState(() {}); }),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
          ],
        ),
      ),
    );
  }

  Widget _rgbSlider(String label, int value, ValueChanged<int> onChanged) {
    return Row(
      children: [
        SizedBox(width: 16, child: Text(label)),
        Expanded(
          child: Slider(
            value: value.toDouble(), min: 0, max: 255,
            activeColor: AppColors.copperSecurity,
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
        SizedBox(width: 32, child: Text('$value')),
      ],
    );
  }

  Widget _previewChip(String label, Color fg, Color bg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: fg.withValues(alpha: 0.3))),
    child: Text(label, style: AppTypography.textTheme.labelSmall?.copyWith(color: fg)),
  );

  Widget _previewDot(String label, Color c) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 10, color: c),
      const SizedBox(width: 4),
      Text(label, style: AppTypography.textTheme.labelSmall?.copyWith(color: c)),
    ],
  );

  Future<void> _exportTheme(BuildContext context) async {
    final name = _nameController.text.trim().isEmpty ? 'My Theme' : _nameController.text.trim();
    final payload = {'name': name, 'tokens': _tokens.toJson()};
    final filename = 'mithrad-theme-${name.replaceAll(RegExp(r'\s+'), '-').toLowerCase()}.json';
    final content = const JsonEncoder.withIndent('  ').convert(payload);
    final path = await ImportExportService.instance.exportFile(filename, content);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(path != null ? 'Theme exported' : 'Export cancelled')),
    );
  }

  Future<void> _importTheme(BuildContext context) async {
    final path = await ImportExportService.instance.pickFile();
    if (path == null) return;
    try {
      final file = File(path);
      if (!await file.exists()) throw Exception('File not found');
      final content = await file.readAsString();
      final json = jsonDecode(content) as Map<String, dynamic>;
      final tokensJson = json['tokens'];
      if (tokensJson is! Map) throw Exception('Invalid theme file');
      final tokens = ThemeTokens.fromJson(tokensJson.cast<String, dynamic>());
      _apply(tokens);
      if (json['name'] is String) _nameController.text = json['name'] as String;
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Theme imported')));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Invalid theme file: $e')));
    }
  }
}
