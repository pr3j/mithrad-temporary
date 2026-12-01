import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTypography {
  AppTypography._();

  static TextTheme get textTheme {
    final literata = GoogleFonts.literata();
    final oswald = GoogleFonts.oswald();
    final jetbrainsMono = GoogleFonts.jetBrainsMono();

    return TextTheme(
      displayLarge: oswald.copyWith(
        fontSize: 48,
        fontWeight: FontWeight.w700,
        height: 56 / 48,
        letterSpacing: -0.02,
      ),
      displayMedium: oswald.copyWith(
        fontSize: 32,
        fontWeight: FontWeight.w600,
        height: 40 / 32,
        letterSpacing: -0.01,
      ),
      displaySmall: oswald.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w500,
        height: 32 / 24,
      ),
      bodyLarge: literata.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w400,
        height: 28 / 18,
      ),
      bodyMedium: literata.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 24 / 16,
      ),
      bodySmall: literata.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 20 / 14,
      ),
      labelLarge: jetbrainsMono.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 16 / 14,
        letterSpacing: 0.05,
      ),
      labelSmall: jetbrainsMono.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 14 / 12,
        letterSpacing: 0.05,
      ),
      headlineLarge: oswald.copyWith(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 40 / 32,
      ),
    );
  }
}
