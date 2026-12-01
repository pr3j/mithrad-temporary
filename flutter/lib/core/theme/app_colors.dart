import 'package:flutter/material.dart';
import 'theme_tokens.dart';

class AppColors {
  AppColors._();

  // --- Dark palette ---
  // Ported 1:1 from the Rust desktop app's dark theme (src/index.css,
  // --vault-* variables): near-black background, warm paper text, muted
  // tan secondary text, and a single gold accent. The values are the
  // SAME hex codes the desktop app uses — this is the actual parity fix,
  // not a new visual direction. Light mode below is untouched.

  // App main background (desktop --vault-bg)
  static const surfaceDark = Color(0xFF0A0A0A);
  // Dimmed/shaded variant of surface, less prominent areas
  static const surfaceDimDark = Color(0xFF0A0A0A);
  // Brighter variant of surface, elevated cards / popups
  static const surfaceBrightDark = Color(0xFF222222);
  // Deepest background layer (behind everything)
  static const surfaceContainerLowestDark = Color(0xFF0A0A0A);
  // Slightly elevated container (default list tiles, --vault-surface)
  static const surfaceContainerLowDark = Color(0xFF121212);
  // Card / modal bottom sheet background (--vault-card)
  static const surfaceContainerDark = Color(0xFF1C1C1C);
  // Higher elevation container (dialogs, menus)
  static const surfaceContainerHighDark = Color(0xFF222222);
  // Highest elevation container (tooltips, overlays)
  static const surfaceContainerHighestDark = Color(0xFF2A2A2A);
  // Primary text / icons on surface (--vault-text)
  static const onSurfaceDark = Color(0xFFF5F0E6);
  // Secondary text / disabled / hint text (--vault-muted)
  static const onSurfaceVariantDark = Color(0xFF9A8C6F);
  // Icons, chevrons, subtle affordances (desktop paints these muted)
  static const outlineDark = Color(0xFF9A8C6F);
  // Borders, dividers (--vault-border)
  static const outlineVariantDark = Color(0xFF2A2A2A);
  // Primary accent (links, active states) -- desktop --vault-accent
  static const primaryDark = Color(0xFFD4B26A);
  // Text / icons on primary backgrounds
  static const onPrimaryDark = Color(0xFF15120A);
  // Container with primary background (selected chips, badges)
  static const primaryContainerDark = Color(0xFF8B6A2F);
  // Secondary accent (tier indicators, less dominant UI, --vault-accent2)
  static const secondaryDark = Color(0xFF8B6A2F);
  // Text on secondary backgrounds
  static const onSecondaryDark = Color(0xFFF5F0E6);
  // Tertiary accent (warnings, special highlights, --vault-warn)
  static const tertiaryDark = Color(0xFFFF9900);
  // Error / destructive actions (including HIGH tier, --vault-danger)
  static const errorDark = Color(0xFFFF4444);
  // Success states / positive feedback (--vault-ok)
  static const successDark = Color(0xFF00C896);
  // Warning states (expiry warnings, medium severity, --vault-warn)
  static const warningDark = Color(0xFFFF9900);
  // Light mode text-on-primary fallback
  static const offWhite = Color(0xFFF5F0E6);
  // Text displayed on error backgrounds
  static const onErrorDark = Color(0xFF1A0505);
  // Deep background for graphs / charts (--vault-surface)
  static const graphiteDeepDark = Color(0xFF121212);
  // Soft dark surface for secondary cards / inputs (--vault-card)
  static const charcoalSoftDark = Color(0xFF1C1C1C);
  // Security-related elements (passwords, sensitive ops)
  static const copperSecurity = Color(0xFFD4B26A);
  // Near-black for splash / extreme backgrounds
  static const offBlack = Color(0xFF0A0A0A);

  // Strength colors (desktop --vault-low/mid/high/ok)
  // Password strength: very weak / breached
  static const strengthVeryWeak = Color(0xFFF87171);
  // Password strength: weak
  static const strengthWeak = Color(0xFFF87171);
  // Password strength: fair
  static const strengthFair = Color(0xFFFACC15);
  // Password strength: strong
  static const strengthStrong = Color(0xFF4ADE80);
  // Password strength: excellent
  static const strengthExcellent = Color(0xFF00C896);

  // --- Light palette (Ice Blue) ---
  // Warm cream base for light mode background
  static const creamParchment = Color(0xFFF4F8FC);
  // Light mode: main app background
  static const surfaceLight = Color(0xFFF4F8FC);
  // Light mode: deepest background layer
  static const surfaceContainerLowestLight = Color(0xFFFFFFFF);
  // Light mode: slightly elevated container
  static const surfaceContainerLowLight = Color(0xFFF0F5FA);
  // Light mode: card / modal bottom sheet background
  static const surfaceContainerLight = Color(0xFFE8EEF5);
  // Light mode: higher elevation container
  static const surfaceContainerHighLight = Color(0xFFDDE6EF);
  // Light mode: highest elevation container
  static const surfaceContainerHighestLight = Color(0xFFD2DCE8);
  // Light mode: primary text / icons
  static const onSurfaceLight = Color(0xFF18202B);
  // Light mode: secondary text / hints
  static const onSurfaceVariantLight = Color(0xFF5C6675);
  // Light mode: borders, dividers
  static const outlineLight = Color(0xFFC3CEDA);
  // Light mode: subtle borders
  static const outlineVariantLight = Color(0xFFD9E2EC);
  // Light mode: soft card surface
  static const charcoalSoftLight = Color(0xFFE8EEF5);
  // Light mode: graphite for charts
  static const graphiteLight = Color(0xFFD2DCE8);
  // Light mode: sidebar / secondary panel
  static const sidebarLight = Color(0xFFEEF4FA);
  // Light mode: primary accent (links, active)
  static const primaryLight = Color(0xFF2E8BCF);
  // Light mode: text on primary
  static const onPrimaryLight = Color(0xFFFFFFFF);
  // Light mode: secondary accent
  static const secondaryLight = Color(0xFF5D7FA3);
  // Light mode: tertiary accent
  static const tertiaryLight = Color(0xFF7E8FA3);
  // Light mode: success states
  static const successLight = Color(0xFF3E9C71);
  // Light mode: warning states
  static const warningLight = Color(0xFFD59B38);
  // Light mode: error / destructive
  static const errorLight = Color(0xFFD55C6B);
  // Light mode: error container background
  static const errorContainerLight = Color(0xFFFDECEE);
  // Light mode: surface variant (alternative bg)
  static const surfaceVariantLight = Color(0xFFDDE6EF);
  // Light mode: container tint of the primary accent
  static const primaryContainerLight = Color(0xFF5DA3D9);
  // Light mode: text on secondary backgrounds
  static const onSecondaryLight = Color(0xFFFFFFFF);
  // Light mode: text displayed on error backgrounds
  static const onErrorLight = Color(0xFFFFFFFF);

  // --- Brightness-aware helpers (use everywhere instead of hardcoded `*Dark`/`*Light`) ---
  static Brightness _brightness = Brightness.dark;
  static void setBrightness(Brightness b) => _brightness = b;
  static bool get _isLight => _brightness == Brightness.light;

  /// When set, every getter below reads from these user-picked tokens
  /// instead of the built-in Dark/Light constants — this is what makes a
  /// custom theme actually reach every screen, not just the Material
  /// widgets that read Theme.of(context).colorScheme (most screens read
  /// these getters directly, a pattern already established before custom
  /// theming existed). Null means "use the built-in defaults", unchanged
  /// from before this existed. Set via ThemeProvider.setCustomTokens, not
  /// directly — see that class for persistence.
  static ThemeTokens? _customTokens;
  static void setCustomTokens(ThemeTokens? tokens) => _customTokens = tokens;
  static ThemeTokens? get customTokens => _customTokens;

  static Color get surface => _customTokens?.bg ?? (_isLight ? surfaceLight : surfaceDark);
  static Color get surfaceDim => _customTokens?.bg ?? (_isLight ? surfaceContainerHighestLight : surfaceDimDark);
  static Color get surfaceBright => _customTokens?.bg ?? (_isLight ? surfaceLight : surfaceBrightDark);
  static Color get surfaceContainerLowest =>
      _customTokens != null ? _shade(_customTokens!.surface, -0.06) : (_isLight ? surfaceContainerLowestLight : surfaceContainerLowestDark);
  static Color get surfaceContainerLow =>
      _customTokens != null ? _shade(_customTokens!.surface, -0.03) : (_isLight ? surfaceContainerLowLight : surfaceContainerLowDark);
  static Color get surfaceContainer => _customTokens?.surface ?? (_isLight ? surfaceContainerLight : surfaceContainerDark);
  static Color get surfaceContainerHigh =>
      _customTokens != null ? _shade(_customTokens!.surface, 0.04) : (_isLight ? surfaceContainerHighLight : surfaceContainerHighDark);
  static Color get surfaceContainerHighest =>
      _customTokens != null ? _shade(_customTokens!.surface, 0.08) : (_isLight ? surfaceContainerHighestLight : surfaceContainerHighestDark);
  static Color get onSurface => _customTokens?.text ?? (_isLight ? onSurfaceLight : onSurfaceDark);
  static Color get onSurfaceVariant => _customTokens?.muted ?? (_isLight ? onSurfaceVariantLight : onSurfaceVariantDark);
  static Color get outline => _customTokens?.border ?? (_isLight ? outlineLight : outlineDark);
  static Color get outlineVariant => _customTokens?.border ?? (_isLight ? outlineVariantLight : outlineVariantDark);
  static Color get charcoalSoft => _customTokens?.card ?? (_isLight ? charcoalSoftLight : charcoalSoftDark);
  static Color get graphiteDeep => _customTokens?.surface ?? (_isLight ? surfaceContainerHighLight : graphiteDeepDark);
  static Color get primary => _customTokens?.accent ?? (_isLight ? primaryLight : primaryDark);
  static Color get onPrimary => _customTokens != null ? _contrastOf(_customTokens!.accent) : (_isLight ? onPrimaryLight : onPrimaryDark);
  static Color get secondary => _customTokens?.accent2 ?? (_isLight ? secondaryLight : secondaryDark);
  static Color get tertiary => _customTokens?.mid ?? (_isLight ? tertiaryLight : tertiaryDark);
  static Color get success => _customTokens?.ok ?? (_isLight ? successLight : successDark);
  static Color get warning => _customTokens?.warn ?? (_isLight ? warningLight : warningDark);
  static Color get error => _customTokens?.danger ?? (_isLight ? errorLight : errorDark);
  static Color get onError => _customTokens != null ? _contrastOf(_customTokens!.danger) : (_isLight ? onErrorLight : onErrorDark);
  static Color get onSecondary => _customTokens != null ? _contrastOf(_customTokens!.accent2) : (_isLight ? onSecondaryLight : onSecondaryDark);
  static Color get primaryContainer => _customTokens?.accent2 ?? (_isLight ? primaryContainerLight : primaryContainerDark);

  /// Black or white, whichever contrasts better against [c] — used for
  /// "text/icon on top of a custom accent" where the built-in themes had
  /// a fixed onPrimary/onError constant but a user-picked accent could be
  /// anything from near-white to near-black.
  static Color _contrastOf(Color c) => c.computeLuminance() > 0.5 ? const Color(0xFF0A0A0A) : const Color(0xFFFFFFFF);

  /// Blends [c] toward white (positive [amount]) or black (negative) —
  /// used to derive the surface-container depth tiers from a single
  /// user-picked "surface" token, since the 17-token custom theme
  /// (matching the desktop app) doesn't ask for five separate shades the
  /// built-in themes hand-tune.
  static Color _shade(Color c, double amount) {
    final target = amount >= 0 ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    return Color.lerp(c, target, amount.abs().clamp(0.0, 1.0))!;
  }
}
