import 'package:flutter/material.dart';

class TikFlowColors {
  TikFlowColors._();

  static const Color background = Color(0xFF070B14);
  static const Color surface = Color(0xFF111827);
  static const Color surfaceAlt = Color(0xFF172033);
  static const Color primary = Color(0xFF3DDC97);
  static const Color primaryDark = Color(0xFF11B981);
  static const Color accent = Color(0xFF5B8CFF);
  static const Color danger = Color(0xFFFF5C7A);
  static const Color warning = Color(0xFFFFB547);
  static const Color textPrimary = Color(0xFFF3F6FC);
  static const Color textSecondary = Color(0xFF9AA7BD);
  static const Color outline = Color(0xFF243049);
}

class TikFlowTheme {
  TikFlowTheme._();

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: TikFlowColors.primary,
      onPrimary: Color(0xFF04140D),
      secondary: TikFlowColors.accent,
      onSecondary: Colors.white,
      error: TikFlowColors.danger,
      onError: Colors.white,
      surface: TikFlowColors.surface,
      onSurface: TikFlowColors.textPrimary,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: TikFlowColors.background,
      fontFamily: '.SF Pro Display',
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: TikFlowColors.textPrimary,
        displayColor: TikFlowColors.textPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        foregroundColor: TikFlowColors.textPrimary,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: TikFlowColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: TikFlowColors.outline),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: TikFlowColors.surfaceAlt,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        hintStyle: const TextStyle(color: TikFlowColors.textSecondary),
        labelStyle: const TextStyle(color: TikFlowColors.textSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: TikFlowColors.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: TikFlowColors.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: TikFlowColors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: TikFlowColors.danger),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TikFlowColors.primary,
          foregroundColor: const Color(0xFF04140D),
          minimumSize: const Size.fromHeight(54),
          textStyle:
              const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: TikFlowColors.textPrimary,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: TikFlowColors.outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: TikFlowColors.surfaceAlt,
        contentTextStyle: const TextStyle(color: TikFlowColors.textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: TikFlowColors.outline,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
