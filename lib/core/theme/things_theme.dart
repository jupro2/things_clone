import 'package:flutter/material.dart';

/// Authentic Things 3 color tokens and visual styling.
class ThingsColors {
  // Brand & Smart List Icon Colors
  static const Color primaryBlue = Color(0xFF2E7CF6);
  static const Color inboxBlue = Color(0xFF3395FF);
  static const Color todayYellow = Color(0xFFF7C238);
  static const Color eveningIndigo = Color(0xFF607098);
  static const Color upcomingRed = Color(0xFFEA4C70);
  static const Color anytimeTeal = Color(0xFF3BA89C);
  static const Color somedayTan = Color(0xFFC5A875);
  static const Color logbookGreen = Color(0xFF42B874);
  static const Color trashGray = Color(0xFF8C94A0);
  static const Color projectBlue = Color(0xFF338DF6);
  static const Color areaGray = Color(0xFF7B8494);
  static const Color deadlineRed = Color(0xFFE04856);
  static const Color repeatBlue = Color(0xFF5D9CEC);

  // Light Mode Surfaces
  static const Color lightHomeBg = Color(0xFFF3F4F7);
  static const Color lightListBg = Color(0xFFFFFFFF);
  static const Color lightCardBg = Color(0xFFFFFFFF);
  static const Color lightSearchBg = Color(0xFFE6E8EE);
  static const Color lightDivider = Color(0xFFEAECEF);
  static const Color lightTextPrimary = Color(0xFF1F242D);
  static const Color lightTextSecondary = Color(0xFF7D8593);
  static const Color lightTextMuted = Color(0xFFA7AFBC);
  static const Color lightCheckboxBorder = Color(0xFFB8C0CC);
  static const Color lightPillBg = Color(0xFFEEF1F5);
  static const Color lightHeadingBlue = Color(0xFF2E6FD9);

  // Dark Mode Surfaces (Things 3 iOS Dark Mode palette)
  static const Color darkHomeBg = Color(0xFF181B20);
  static const Color darkListBg = Color(0xFF1D2127);
  static const Color darkCardBg = Color(0xFF262B33);
  static const Color darkSearchBg = Color(0xFF282D36);
  static const Color darkDivider = Color(0xFF2D333D);
  static const Color darkTextPrimary = Color(0xFFECEFF4);
  static const Color darkTextSecondary = Color(0xFF9099A8);
  static const Color darkTextMuted = Color(0xFF666E7C);
  static const Color darkCheckboxBorder = Color(0xFF5A6373);
  static const Color darkPillBg = Color(0xFF2E3440);
  static const Color darkHeadingBlue = Color(0xFF5A9BFF);
}

class ThingsPalette {
  final bool isDark;

  const ThingsPalette({required this.isDark});

  factory ThingsPalette.of(BuildContext context) {
    return ThingsPalette(
      isDark: Theme.of(context).brightness == Brightness.dark,
    );
  }

  Color get homeBg =>
      isDark ? ThingsColors.darkHomeBg : ThingsColors.lightHomeBg;
  Color get listBg =>
      isDark ? ThingsColors.darkListBg : ThingsColors.lightListBg;
  Color get cardBg =>
      isDark ? ThingsColors.darkCardBg : ThingsColors.lightCardBg;
  Color get searchBg =>
      isDark ? ThingsColors.darkSearchBg : ThingsColors.lightSearchBg;
  Color get divider =>
      isDark ? ThingsColors.darkDivider : ThingsColors.lightDivider;
  Color get textPrimary =>
      isDark ? ThingsColors.darkTextPrimary : ThingsColors.lightTextPrimary;
  Color get textSecondary =>
      isDark ? ThingsColors.darkTextSecondary : ThingsColors.lightTextSecondary;
  Color get textMuted =>
      isDark ? ThingsColors.darkTextMuted : ThingsColors.lightTextMuted;
  Color get checkboxBorder => isDark
      ? ThingsColors.darkCheckboxBorder
      : ThingsColors.lightCheckboxBorder;
  Color get pillBg =>
      isDark ? ThingsColors.darkPillBg : ThingsColors.lightPillBg;
  Color get headingBlue =>
      isDark ? ThingsColors.darkHeadingBlue : ThingsColors.lightHeadingBlue;

  List<BoxShadow> get expandedCardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.10),
          blurRadius: 22,
          spreadRadius: 1,
          offset: const Offset(0, 6),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
      ];
}

class ThingsTheme {
  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: ThingsColors.lightListBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: ThingsColors.primaryBlue,
        brightness: Brightness.light,
        surface: ThingsColors.lightListBg,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: ThingsColors.lightListBg,
        foregroundColor: ThingsColors.lightTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: ThingsColors.lightTextPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: ThingsColors.lightDivider,
        thickness: 0.7,
        space: 0.7,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: ThingsColors.lightCardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: ThingsColors.lightCardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      splashFactory: InkSparkle.splashFactory,
    );
  }

  static ThemeData dark() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ThingsColors.darkListBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: ThingsColors.primaryBlue,
        brightness: Brightness.dark,
        surface: ThingsColors.darkListBg,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: ThingsColors.darkListBg,
        foregroundColor: ThingsColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: ThingsColors.darkTextPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: ThingsColors.darkDivider,
        thickness: 0.7,
        space: 0.7,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: ThingsColors.darkCardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: ThingsColors.darkCardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      splashFactory: InkSparkle.splashFactory,
    );
  }
}
