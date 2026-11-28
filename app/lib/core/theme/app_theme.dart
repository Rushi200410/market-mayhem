import 'package:flutter/material.dart';

import 'app_colors.dart';

/// App-wide theme. The game is dark-only by design.
class AppTheme {
  AppTheme._();

  static ThemeData dark() {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: AppColors.gold,
      brightness: Brightness.dark,
    ).copyWith(
      primary: AppColors.gold,
      onPrimary: AppColors.navy900,
      surface: AppColors.navy800,
      onSurface: AppColors.textPrimary,
      error: AppColors.bear,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.navy900,
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.navy700,
        contentTextStyle: TextStyle(color: AppColors.textPrimary),
      ),
    );
  }
}
