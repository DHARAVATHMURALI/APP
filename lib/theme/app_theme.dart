import 'package:flutter/material.dart';

class AppColors {
  // Backgrounds
  static const darkBackground = Color(0xFF0D0D0D);
  static const darkSurface = Color(0xFF1A1A2E);
  static const darkSurfaceVariant = Color(0xFF252540);

  // Brand
  static const railBlue = Color(0xFF1E88E5);
  static const railBlueDark = Color(0xFF1565C0);
  static const railBlueLight = Color(0xFF64B5F6);

  // Priority colours (high contrast for busy platform environments)
  static const priorityHigh = Color(0xFFFF3D3D);
  static const priorityHighContainer = Color(0xFF4A0000);
  static const priorityMedium = Color(0xFFFF8C00);
  static const priorityMediumContainer = Color(0xFF3D2000);
  static const priorityLow = Color(0xFF4CAF50);
  static const priorityLowContainer = Color(0xFF003300);

  // Announcement type colours
  static const delayColor = Color(0xFFFF3D3D);
  static const arrivalColor = Color(0xFF00C853);
  static const departureColor = Color(0xFF2979FF);
  static const platformChangeColor = Color(0xFFFF6D00);
  static const generalColor = Color(0xFF78909C);

  // Text
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFFB0BEC5);
  static const textTertiary = Color(0xFF78909C);

  // Buttons
  static const playGreen = Color(0xFF00C853);
  static const repeatBlue = Color(0xFF2979FF);
  static const doneGrey = Color(0xFF757575);

  // Misc
  static const divider = Color(0xFF333355);

  // Aliases for login / OTP screens
  static const alertRed     = priorityHigh;
  static const cardBackground = darkSurface;
}

class AppTheme {
  static ThemeData get dark => ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.darkBackground,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.railBlue,
          onPrimary: Colors.white,
          secondary: AppColors.railBlueLight,
          surface: AppColors.darkSurface,
          onSurface: AppColors.textPrimary,
          error: AppColors.priorityHigh,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.darkBackground,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        cardTheme: CardThemeData(
          color: AppColors.darkSurface,
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: EdgeInsets.zero,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(80, 52),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.darkSurfaceVariant,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: AppColors.divider),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: AppColors.railBlue, width: 2),
          ),
          labelStyle: const TextStyle(color: AppColors.textSecondary),
          hintStyle: const TextStyle(color: AppColors.textTertiary),
        ),
        dividerTheme: const DividerThemeData(
          color: AppColors.divider,
          thickness: 0.5,
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: AppColors.darkSurfaceVariant,
          contentTextStyle: const TextStyle(color: AppColors.textPrimary),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          behavior: SnackBarBehavior.floating,
        ),
      );
}
