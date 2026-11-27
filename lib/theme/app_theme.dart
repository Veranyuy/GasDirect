import 'package:flutter/material.dart';

/// GazDirect brand palette.
class AppColors {
  const AppColors._();

  /// Primary brand flame orange.
  static const flame = Color(0xFFFF5A1F);
  static const flameSoft = Color(0xFFFFEDE5);

  /// Dark charcoal used for headings and the "Running low?" card.
  static const ink = Color(0xFF121417);
  static const inkMuted = Color(0xFF6B7280);
  static const inkFaint = Color(0xFF9AA1AB);

  static const canvas = Color(0xFFF8F9FA);
  static const white = Colors.white;
  static const line = Color(0xFFE9ECEF);

  /// Payment brand tints.
  static const mtnYellow = Color(0xFFFFCB05);
  static const mtnYellowDeep = Color(0xFFF2B705);
  static const orangeMoney = Color(0xFFFF7900);
  static const cashGreen = Color(0xFFEAF7EF);
  static const cashGreenDeep = Color(0xFF12A150);

  /// Map surface tones.
  static const mapBase = Color(0xFFEDF1EA);
  static const mapBlock = Color(0xFFE3E9E0);
  static const mapPark = Color(0xFFDDEBD5);
  static const mapRoad = Color(0xFFFDFDFC);
  static const mapAvenue = Color(0xFFFBF0E3);

  /// Cylinder accents.
  static const tradexBlue = Color(0xFF1C6DD0);
  static const totalRed = Color(0xFFE23A2E);
  static const sctmBordeaux = Color(0xFFB0202F);
}

class AppTheme {
  const AppTheme._();

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.flame,
        primary: AppColors.flame,
        surface: AppColors.white,
      ),
    );

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.canvas,
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.ink,
        displayColor: AppColors.ink,
      ),
      dividerColor: AppColors.line,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.flame,
          foregroundColor: AppColors.white,
          minimumSize: const Size(0, 52),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.ink,
        contentTextStyle: TextStyle(color: AppColors.white),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Shared typography shortcuts that keep the prototype's tight hierarchy.
class AppText {
  const AppText._();

  static const screenTitle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
    color: AppColors.ink,
  );

  static const sectionTitle = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    color: AppColors.ink,
  );

  static const label = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.inkMuted,
  );

  static const cardTitle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );

  static const price = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w800,
    color: AppColors.ink,
    letterSpacing: -0.2,
  );
}

/// Soft card elevation used across the app.
const List<BoxShadow> softShadow = [
  BoxShadow(
    color: Color(0x0F121417),
    blurRadius: 18,
    offset: Offset(0, 6),
  ),
];

const List<BoxShadow> floatingShadow = [
  BoxShadow(
    color: Color(0x24121417),
    blurRadius: 12,
    offset: Offset(0, 4),
  ),
];
