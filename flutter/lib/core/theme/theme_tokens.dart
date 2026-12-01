import 'dart:ui' show Color;

/// Mirrors the Rust desktop app's ThemeTokens exactly (same keys, same
/// hex defaults) — a theme exported from one app should open cleanly in
/// the other. See src/components/ThemeEditor.tsx on the desktop side for
/// the reference this was ported from.
class ThemeTokens {
  final Color bg;
  final Color surface;
  final Color card;
  final Color border;
  final Color text;
  final Color muted;
  final Color accent;
  final Color accent2;
  final Color danger;
  final Color warn;
  final Color ok;
  final Color low;
  final Color mid;
  final Color high;
  final Color gradientStart;
  final Color gradientEnd;
  final double fontSizeBase;

  const ThemeTokens({
    required this.bg,
    required this.surface,
    required this.card,
    required this.border,
    required this.text,
    required this.muted,
    required this.accent,
    required this.accent2,
    required this.danger,
    required this.warn,
    required this.ok,
    required this.low,
    required this.mid,
    required this.high,
    required this.gradientStart,
    required this.gradientEnd,
    this.fontSizeBase = 14,
  });

  static final darkDefaults = ThemeTokens(
    bg: _hex('#0a0a0a'), surface: _hex('#121212'), card: _hex('#1c1c1c'), border: _hex('#2a2a2a'),
    text: _hex('#f5f0e6'), muted: _hex('#9a8c6f'),
    accent: _hex('#d4b26a'), accent2: _hex('#8b6a2f'),
    danger: _hex('#ff4444'), warn: _hex('#ff9900'), ok: _hex('#00c896'),
    low: _hex('#4ade80'), mid: _hex('#facc15'), high: _hex('#f87171'),
    gradientStart: _hex('#8b6a2f'), gradientEnd: _hex('#d4b26a'),
    fontSizeBase: 14,
  );

  static final lightDefaults = ThemeTokens(
    bg: _hex('#f8f9fa'), surface: _hex('#ffffff'), card: _hex('#f1f3f5'), border: _hex('#e9ecef'),
    text: _hex('#212529'), muted: _hex('#6c757d'),
    accent: _hex('#a07830'), accent2: _hex('#7a5820'),
    danger: _hex('#dc3545'), warn: _hex('#e67e00'), ok: _hex('#00a878'),
    low: _hex('#2db86c'), mid: _hex('#d4a800'), high: _hex('#e04040'),
    gradientStart: _hex('#6a0dad'), gradientEnd: _hex('#d1005d'),
    fontSizeBase: 14,
  );

  ThemeTokens copyWith({
    Color? bg, Color? surface, Color? card, Color? border, Color? text, Color? muted,
    Color? accent, Color? accent2, Color? danger, Color? warn, Color? ok,
    Color? low, Color? mid, Color? high, Color? gradientStart, Color? gradientEnd, double? fontSizeBase,
  }) => ThemeTokens(
        bg: bg ?? this.bg, surface: surface ?? this.surface, card: card ?? this.card, border: border ?? this.border,
        text: text ?? this.text, muted: muted ?? this.muted,
        accent: accent ?? this.accent, accent2: accent2 ?? this.accent2,
        danger: danger ?? this.danger, warn: warn ?? this.warn, ok: ok ?? this.ok,
        low: low ?? this.low, mid: mid ?? this.mid, high: high ?? this.high,
        gradientStart: gradientStart ?? this.gradientStart, gradientEnd: gradientEnd ?? this.gradientEnd,
        fontSizeBase: fontSizeBase ?? this.fontSizeBase,
      );

  /// Same key names as the desktop app's CSS variables, so a JSON export
  /// from one app is a valid import for the other.
  Map<String, dynamic> toJson() => {
        '--vault-bg': _toHex(bg),
        '--vault-surface': _toHex(surface),
        '--vault-card': _toHex(card),
        '--vault-border': _toHex(border),
        '--vault-text': _toHex(text),
        '--vault-muted': _toHex(muted),
        '--vault-accent': _toHex(accent),
        '--vault-accent2': _toHex(accent2),
        '--vault-danger': _toHex(danger),
        '--vault-warn': _toHex(warn),
        '--vault-ok': _toHex(ok),
        '--vault-low': _toHex(low),
        '--vault-mid': _toHex(mid),
        '--vault-high': _toHex(high),
        '--gradient-start': _toHex(gradientStart),
        '--gradient-end': _toHex(gradientEnd),
        '--font-size-base': '${fontSizeBase.round()}px',
      };

  /// Falls back to dark defaults for any missing/malformed key — same
  /// forgiving behavior as the desktop importer.
  factory ThemeTokens.fromJson(Map<String, dynamic> json) {
    final d = darkDefaults;
    Color pick(String key, Color fallback) {
      final v = json[key];
      if (v is! String) return fallback;
      return _tryHex(v) ?? fallback;
    }
    double pickFontSize() {
      final v = json['--font-size-base'];
      if (v is! String) return d.fontSizeBase;
      final n = double.tryParse(v.replaceAll('px', ''));
      return n ?? d.fontSizeBase;
    }
    return ThemeTokens(
      bg: pick('--vault-bg', d.bg), surface: pick('--vault-surface', d.surface),
      card: pick('--vault-card', d.card), border: pick('--vault-border', d.border),
      text: pick('--vault-text', d.text), muted: pick('--vault-muted', d.muted),
      accent: pick('--vault-accent', d.accent), accent2: pick('--vault-accent2', d.accent2),
      danger: pick('--vault-danger', d.danger), warn: pick('--vault-warn', d.warn), ok: pick('--vault-ok', d.ok),
      low: pick('--vault-low', d.low), mid: pick('--vault-mid', d.mid), high: pick('--vault-high', d.high),
      gradientStart: pick('--gradient-start', d.gradientStart), gradientEnd: pick('--gradient-end', d.gradientEnd),
      fontSizeBase: pickFontSize(),
    );
  }

  static Color _hex(String hex) => _tryHex(hex) ?? const Color(0xFF000000);

  static Color? _tryHex(String hex) {
    var h = hex.trim();
    if (h.startsWith('#')) h = h.substring(1);
    if (h.length == 6) h = 'FF$h';
    if (h.length != 8) return null;
    final v = int.tryParse(h, radix: 16);
    if (v == null) return null;
    return Color(v);
  }

  static String _toHex(Color c) {
    final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
    return '#$r$g$b';
  }

  /// Public wrappers — used by the theme editor screen's hex text fields.
  static String hexOf(Color c) => _toHex(c);
  static Color? tryParseHex(String hex) => _tryHex(hex);
}

class SavedTheme {
  final String name;
  final ThemeTokens tokens;
  const SavedTheme({required this.name, required this.tokens});

  Map<String, dynamic> toJson() => {'name': name, 'tokens': tokens.toJson()};
  factory SavedTheme.fromJson(Map<String, dynamic> json) => SavedTheme(
        name: json['name'] as String? ?? 'Untitled',
        tokens: ThemeTokens.fromJson((json['tokens'] as Map?)?.cast<String, dynamic>() ?? {}),
      );
}
