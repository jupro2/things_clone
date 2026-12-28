import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Authentic Things 3 color tokens and refined typography styling.
class ThingsColors {
  // Brand & Smart List Icon Colors (refined iOS Things 3 saturation)
  static const Color primaryBlue = Color(0xFF2B7BF6);
  static const Color inboxBlue = Color(0xFF3193F8);
  static const Color todayYellow = Color(0xFFF6C136);
  static const Color eveningIndigo = Color(0xFF5D6E96);
  static const Color upcomingRed = Color(0xFFE84A6E);
  static const Color anytimeTeal = Color(0xFF39A79B);
  static const Color somedayTan = Color(0xFFC2A370);
  static const Color logbookGreen = Color(0xFF40B672);
  static const Color trashGray = Color(0xFF8B93A0);
  static const Color projectBlue = Color(0xFF318BF5);
  static const Color areaGray = Color(0xFF798292);
  static const Color deadlineRed = Color(0xFFDF4755);
  static const Color repeatBlue = Color(0xFF5A99EB);

  // Light Mode Surfaces (softer Things 3 paper-clean contrast)
  static const Color lightHomeBg = Color(0xFFF4F5F8);
  static const Color lightListBg = Color(0xFFFFFFFF);
  static const Color lightCardBg = Color(0xFFFFFFFF);
  static const Color lightSearchBg = Color(0xFFE8EBF0);
  static const Color lightDivider = Color(0xFFECEDF1);
  static const Color lightTextPrimary = Color(0xFF1D222B);
  static const Color lightTextSecondary = Color(0xFF78808E);
  static const Color lightTextMuted = Color(0xFFA5ADBA);
  static const Color lightCheckboxBorder = Color(0xFFB7C0CD);
  static const Color lightPillBg = Color(0xFFF0F2F6);
  static const Color lightHeadingBlue = Color(0xFF2B6DD8);

  // Dark Mode Surfaces (authentic Things 3 iOS slate-blue dark palette)
  static const Color darkHomeBg = Color(0xFF15181E);
  static const Color darkListBg = Color(0xFF1B1F26);
  static const Color darkCardBg = Color(0xFF232831);
  static const Color darkSearchBg = Color(0xFF262C36);
  static const Color darkDivider = Color(0xFF2C323E);
  static const Color darkTextPrimary = Color(0xFFEDF0F5);
  static const Color darkTextSecondary = Color(0xFF919BA9);
  static const Color darkTextMuted = Color(0xFF636C7B);
  static const Color darkCheckboxBorder = Color(0xFF576070);
  static const Color darkPillBg = Color(0xFF2A303C);
  static const Color darkHeadingBlue = Color(0xFF5C9DFF);
}

/// Reusable Things 3 typography tokens (Inter for Latin/numerals + HarmonyOS Sans SC for Chinese).
class ThingsTypography {
  static const String fontFamily = 'Inter';
  static const List<String> fallback = ['HarmonyOSSansSC'];

  static TextStyle largeTitle(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
        fontSize: 27,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.25,
        color: color,
      );

  static TextStyle compactTitle(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.25,
        color: color,
      );

  static TextStyle sectionHeading(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        height: 1.3,
        color: color,
      );

  static TextStyle todoTitle(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
        fontSize: 15.5,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.05,
        height: 1.38,
        color: color,
      );

  static TextStyle notes(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.0,
        height: 1.48,
        color: color,
      );

  static TextStyle caption(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.0,
        height: 1.3,
        color: color,
      );

  static TextStyle numericBadge(Color color, {double size = 14}) => TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
        fontSize: size,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color,
      );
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

  /// Soft borderless Things 3 grouped card shadow (replaces harsh borders on Home screen).
  List<BoxShadow> get homeGroupShadow => isDark
      ? [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ]
      : [
          BoxShadow(
            color: const Color(0xFF1A2233).withValues(alpha: 0.045),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
          BoxShadow(
            color: const Color(0xFF1A2233).withValues(alpha: 0.025),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ];

  List<BoxShadow> get expandedCardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.46 : 0.09),
          blurRadius: 24,
          spreadRadius: 0.5,
          offset: const Offset(0, 8),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.035),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
      ];
}

class ThingsTheme {
  static TextTheme _buildTextTheme(Color primary, Color secondary) {
    const base = TextStyle(
      fontFamily: ThingsTypography.fontFamily,
      fontFamilyFallback: ThingsTypography.fallback,
      letterSpacing: 0.0,
    );
    return TextTheme(
      headlineLarge: base.copyWith(
        fontSize: 27,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.25,
        color: primary,
      ),
      headlineMedium: base.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        height: 1.28,
        color: primary,
      ),
      titleLarge: base.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.3,
        color: primary,
      ),
      titleMedium: base.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.1,
        height: 1.35,
        color: primary,
      ),
      titleSmall: base.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.0,
        height: 1.35,
        color: primary,
      ),
      bodyLarge: base.copyWith(
        fontSize: 15.5,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.05,
        height: 1.38,
        color: primary,
      ),
      bodyMedium: base.copyWith(
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.0,
        height: 1.42,
        color: primary,
      ),
      bodySmall: base.copyWith(
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.0,
        height: 1.35,
        color: secondary,
      ),
      labelLarge: base.copyWith(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.0,
        color: primary,
      ),
      labelMedium: base.copyWith(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.0,
        color: secondary,
      ),
      labelSmall: base.copyWith(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.0,
        color: secondary,
      ),
    );
  }

  static ThemeData light() {
    final textTheme = _buildTextTheme(
      ThingsColors.lightTextPrimary,
      ThingsColors.lightTextSecondary,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: ThingsTypography.fontFamily,
      fontFamilyFallback: ThingsTypography.fallback,
      textTheme: textTheme,
      scaffoldBackgroundColor: ThingsColors.lightListBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: ThingsColors.primaryBlue,
        brightness: Brightness.light,
        surface: ThingsColors.lightListBg,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: ThingsColors.lightListBg,
        foregroundColor: ThingsColors.lightTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        ),
        titleTextStyle: ThingsTypography.compactTitle(
          ThingsColors.lightTextPrimary,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: ThingsColors.lightDivider,
        thickness: 0.65,
        space: 0.65,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: ThingsColors.lightCardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: ThingsColors.lightCardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ThingsColors.primaryBlue,
          textStyle: const TextStyle(
            fontFamily: ThingsTypography.fontFamily,
            fontFamilyFallback: ThingsTypography.fallback,
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.0,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          textStyle: const TextStyle(
            fontFamily: ThingsTypography.fontFamily,
            fontFamilyFallback: ThingsTypography.fallback,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.0,
          ),
        ),
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: const Color(0xFF1D222B).withValues(alpha: 0.045),
    );
  }

  static ThemeData dark() {
    final textTheme = _buildTextTheme(
      ThingsColors.darkTextPrimary,
      ThingsColors.darkTextSecondary,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: ThingsTypography.fontFamily,
      fontFamilyFallback: ThingsTypography.fallback,
      textTheme: textTheme,
      scaffoldBackgroundColor: ThingsColors.darkListBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: ThingsColors.primaryBlue,
        brightness: Brightness.dark,
        surface: ThingsColors.darkListBg,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: ThingsColors.darkListBg,
        foregroundColor: ThingsColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.light,
          systemNavigationBarContrastEnforced: false,
        ),
        titleTextStyle: ThingsTypography.compactTitle(
          ThingsColors.darkTextPrimary,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: ThingsColors.darkDivider,
        thickness: 0.65,
        space: 0.65,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: ThingsColors.darkCardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: ThingsColors.darkCardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ThingsColors.darkHeadingBlue,
          textStyle: const TextStyle(
            fontFamily: ThingsTypography.fontFamily,
            fontFamilyFallback: ThingsTypography.fallback,
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.0,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          textStyle: const TextStyle(
            fontFamily: ThingsTypography.fontFamily,
            fontFamilyFallback: ThingsTypography.fallback,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.0,
          ),
        ),
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.white.withValues(alpha: 0.06),
    );
  }
}
