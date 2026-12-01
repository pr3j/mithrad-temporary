import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../core/theme/theme_tokens.dart';
import 'config_provider.dart';

class ThemeProvider extends ChangeNotifier {
  String _accentColor = 'Copper';
  double _cardRadius = 24;
  Color _customAccent = AppColors.copperSecurity;
  ThemeMode _mode = ThemeMode.dark;

  /// Full custom theme (17 tokens, matches the desktop app's editor) —
  /// null means "use the built-in Dark/Light themes", same as before this
  /// existed. Kept here as the source of truth and pushed into AppColors
  /// (a static, so every screen's direct AppColors.xxx reads pick it up)
  /// on every change and at startup.
  ThemeTokens? _customTokens;
  List<SavedTheme> _savedThemes = [];

  ThemeTokens? get customTokens => _customTokens;
  List<SavedTheme> get savedThemes => List.unmodifiable(_savedThemes);

  /// Set once from main() so theme changes persist through AppConfig's
  /// existing (already-working) theme_mode storage instead of needing a
  /// second, separate persistence mechanism.
  AppConfig? _config;
  void bindConfig(AppConfig config) {
    _config = config;
    _mode = config.themeMode;
  }

  ThemeMode get mode => _mode;
  bool get isDark => _mode == ThemeMode.dark;
  String get accentColor => _accentColor;
  double get cardRadius => _cardRadius;
  Color get customAccent => _customTokens?.accent ?? _customAccent;

  void setMode(ThemeMode mode) {
    _mode = mode;
    _config?.setThemeMode(mode);
    notifyListeners();
  }

  void toggleMode() => setMode(isDark ? ThemeMode.light : ThemeMode.dark);

  void setAccentColor(String name) {
    _accentColor = name;
    _customAccent = _accentFromName(name);
    notifyListeners();
  }

  void setCardRadius(double radius) {
    _cardRadius = radius;
    notifyListeners();
  }

  // ── Custom theme (full token editor) ────────────────────────────────────

  /// Applies [tokens] as the active custom theme (or clears it if null),
  /// pushes it into AppColors so every screen's direct reads pick it up
  /// immediately, persists it, and re-renders.
  Future<void> setCustomTokens(ThemeTokens? tokens) async {
    _customTokens = tokens;
    AppColors.setCustomTokens(tokens);
    await _persistActiveTokens();
    notifyListeners();
  }

  Future<void> saveNamedTheme(String name, ThemeTokens tokens) async {
    _savedThemes = [
      ..._savedThemes.where((t) => t.name != name),
      SavedTheme(name: name, tokens: tokens),
    ];
    await _persistSavedThemes();
    notifyListeners();
  }

  Future<void> deleteNamedTheme(String name) async {
    _savedThemes = _savedThemes.where((t) => t.name != name).toList();
    await _persistSavedThemes();
    notifyListeners();
  }

  /// Called once from main() at startup to restore whatever custom theme
  /// (and saved library) was active last session.
  Future<void> loadPersistedTheme() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final activeFile = File('${dir.path}/theme_custom_active.json');
      if (await activeFile.exists()) {
        final json = jsonDecode(await activeFile.readAsString()) as Map<String, dynamic>;
        _customTokens = ThemeTokens.fromJson(json);
        AppColors.setCustomTokens(_customTokens);
      }
      final libraryFile = File('${dir.path}/theme_saved_library.json');
      if (await libraryFile.exists()) {
        final list = jsonDecode(await libraryFile.readAsString()) as List<dynamic>;
        _savedThemes = list.map((e) => SavedTheme.fromJson(e as Map<String, dynamic>)).toList();
      }
    } catch (_) {}
  }

  Future<void> _persistActiveTokens() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/theme_custom_active.json');
    if (_customTokens == null) {
      if (await file.exists()) await file.delete();
    } else {
      await file.writeAsString(jsonEncode(_customTokens!.toJson()));
    }
  }

  Future<void> _persistSavedThemes() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/theme_saved_library.json');
    await file.writeAsString(jsonEncode(_savedThemes.map((t) => t.toJson()).toList()));
  }

  Color _accentFromName(String name) => switch (name) {
        'Gold' => const Color(0xFFD4A844),
        'Teal' => const Color(0xFF00C896),
        'Ruby' => const Color(0xFFE74C3C),
        'Amethyst' => const Color(0xFF9B59B6),
        _ => AppColors.copperSecurity,
      };

  /// Builds a full ThemeData for either brightness. Both branches read
  /// through AppColors' brightness-aware getters (AppColors.surface,
  /// AppColors.onSurface, etc.) rather than hardcoded *Dark fields, so
  /// light and dark share one code path and can't drift out of sync with
  /// each other the way the old dark-only implementation did. Those same
  /// getters also transparently pick up a custom theme when one's active
  /// (see AppColors.setCustomTokens) — buildTheme doesn't need its own
  /// branch for that.
  ThemeData buildTheme(bool dark) {
    AppColors.setBrightness(dark ? Brightness.dark : Brightness.light);
    AppColors.setCustomTokens(_customTokens);
    final accent = customAccent;
    final scheme = dark
        ? ColorScheme.dark(
            surface: AppColors.surface,
            onSurface: AppColors.onSurface,
            surfaceContainerLowest: AppColors.surfaceContainerLowest,
            surfaceContainerLow: AppColors.surfaceContainerLow,
            surfaceContainer: AppColors.surfaceContainer,
            surfaceContainerHigh: AppColors.surfaceContainerHigh,
            surfaceContainerHighest: AppColors.surfaceContainerHighest,
            primary: AppColors.primary,
            onPrimary: AppColors.onPrimary,
            primaryContainer: AppColors.primaryContainer,
            secondary: AppColors.secondary,
            onSecondary: AppColors.onSecondary,
            tertiary: AppColors.tertiary,
            error: AppColors.error,
            onError: AppColors.onError,
            outline: AppColors.outline,
            outlineVariant: AppColors.outlineVariant,
          )
        : ColorScheme.light(
            surface: AppColors.surface,
            onSurface: AppColors.onSurface,
            surfaceContainerLowest: AppColors.surfaceContainerLowest,
            surfaceContainerLow: AppColors.surfaceContainerLow,
            surfaceContainer: AppColors.surfaceContainer,
            surfaceContainerHigh: AppColors.surfaceContainerHigh,
            surfaceContainerHighest: AppColors.surfaceContainerHighest,
            primary: AppColors.primary,
            onPrimary: AppColors.onPrimary,
            primaryContainer: AppColors.primaryContainer,
            secondary: AppColors.secondary,
            onSecondary: AppColors.onSecondary,
            tertiary: AppColors.tertiary,
            error: AppColors.error,
            onError: AppColors.onError,
            outline: AppColors.outline,
            outlineVariant: AppColors.outlineVariant,
          );

    return ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: AppColors.surface,
      colorScheme: scheme,
      textTheme: AppTypography.textTheme.apply(
        bodyColor: AppColors.onSurface,
        displayColor: AppColors.onSurface,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.graphiteDeep,
        indicatorColor: accent.withValues(alpha: 0.2),
        labelTextStyle: WidgetStatePropertyAll(
          AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: accent);
          }
          return IconThemeData(color: AppColors.onSurfaceVariant);
        }),
      ),
      cardTheme: CardThemeData(
        color: AppColors.charcoalSoft,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(_cardRadius)),
          side: BorderSide(color: AppColors.outlineVariant, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.primary, width: 2),
        ),
        labelStyle: AppTypography.textTheme.labelLarge,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: dark ? AppColors.offBlack : AppColors.onPrimaryLight,
          padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: AppTypography.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: AppColors.outlineVariant,
        thickness: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    );
  }
}
