import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Colors from the MAMS Modern design spec (mams-design-spec.md, section 1).
class MamsColors {
  MamsColors._();

  static const background = Color(0xFFFCFAF6);
  static const foreground = Color(0xFF15110D);
  static const card = Color(0xFFFFFFFF);
  static const gold = Color(0xFFD29922);
  static const onGold = Color(0xFF120F0B);
  static const ink = Color(0xFF1A1510);
  static const onInk = Color(0xFFF8F5EE);
  static const muted = Color(0xFFF3F0E9);
  static const mutedText = Color(0xFF69625A);
  static const accent = Color(0xFFF8EACA);
  static const onAccent = Color(0xFF442E09);
  static const border = Color(0xFFE5E1D9);

  static const success = Color(0xFF269E5F);
  static const warning = Color(0xFFE78B30);
  static const danger = Color(0xFFDE3C37);

  static const sidebar = Color(0xFF120F0B);
  static const sidebarText = Color(0xFFE8E4DD);
  static const sidebarGold = Color(0xFFDDA734);
  static const sidebarRaised = Color(0xFF231E19);
  static const sidebarStrong = Color(0xFFFBF8F1);
  static const sidebarBorder = Color(0xFF2D2823);

  static const chart = [
    Color(0xFFD29922),
    Color(0xFF269E5F),
    Color(0xFFE78B30),
    Color(0xFFDE3C37),
    Color(0xFF3A342D),
  ];

  static const goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE1B850), Color(0xFFC68206)],
  );

  static const inkGradient = RadialGradient(
    center: Alignment.topLeft,
    radius: 1.2,
    stops: [0, 0.6],
    colors: [Color(0xFF2C251C), Color(0xFF0E0A07)],
  );
}

/// Corner radii, matching the Lovable source (Tailwind radius 0.875rem):
/// rounded-md 12, rounded-lg 14, rounded-xl 18, rounded-2xl 22, rounded-3xl 26.
class MamsRadius {
  MamsRadius._();

  /// Text inputs (rounded-md).
  static const double input = 12;

  /// Icon tiles and small chips (rounded-lg).
  static const double chip = 14;

  /// Buttons, nav items, inner boxes (rounded-xl).
  static const double control = 18;

  /// Cards and panels (rounded-2xl).
  static const double card = 22;

  /// Hero card, profile card, face scan card (rounded-3xl).
  static const double hero = 26;
}

/// Spacing on a 4px grid, plus layout constants (spec sections 3 and 4).
class MamsSpace {
  MamsSpace._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  static const double desktopBreakpoint = 1024;
  static const double sidebarWidth = 260;
  static const double contentMaxWidth = 1152;

  /// Bottom padding so content isn't hidden behind the floating mobile nav.
  static const double mobileNavClearance = 96;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= desktopBreakpoint;

  static double pagePadding(BuildContext context) =>
      isDesktop(context) ? xxxl : lg;
}

class MamsShadows {
  MamsShadows._();

  static final soft = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.06),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.14),
      blurRadius: 24,
      spreadRadius: -12,
      offset: const Offset(0, 8),
    ),
  ];

  static final gold = [
    BoxShadow(
      color: MamsColors.gold.withValues(alpha: 0.6),
      blurRadius: 40,
      spreadRadius: -14,
      offset: const Offset(0, 14),
    ),
  ];
}

/// Text styles (spec section 2). Space Grotesk for display, Manrope for body.
class MamsText {
  MamsText._();

  static TextStyle display({
    double size = 24,
    FontWeight weight = FontWeight.w700,
    Color color = MamsColors.foreground,
    double? height,
  }) =>
      GoogleFonts.spaceGrotesk(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
      );

  static TextStyle body({
    double size = 14,
    FontWeight weight = FontWeight.w500,
    Color color = MamsColors.foreground,
  }) =>
      GoogleFonts.manrope(fontSize: size, fontWeight: weight, color: color);

  /// Uppercase overline label, e.g. "STAFF PORTAL". Pass text already uppercased.
  static TextStyle overline({Color color = MamsColors.sidebarGold}) =>
      GoogleFonts.manrope(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 2.6,
        color: color,
      );

  /// Live clock and other numbers that shouldn't jiggle as digits change.
  static TextStyle clock({double size = 48, Color color = MamsColors.sidebarStrong}) =>
      GoogleFonts.spaceGrotesk(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

ThemeData mamsTheme() {
  final body = GoogleFonts.manropeTextTheme();
  final display = GoogleFonts.spaceGrotesk(
    fontWeight: FontWeight.w700,
    color: MamsColors.foreground,
  );

  OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(MamsRadius.input),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: MamsColors.background,
    colorScheme: const ColorScheme.light(
      primary: MamsColors.gold,
      onPrimary: MamsColors.onGold,
      secondary: MamsColors.ink,
      onSecondary: MamsColors.onInk,
      surface: MamsColors.card,
      onSurface: MamsColors.foreground,
      error: MamsColors.danger,
      outline: MamsColors.border,
    ),
    dividerColor: MamsColors.border,
    appBarTheme: AppBarTheme(
      backgroundColor: MamsColors.background,
      foregroundColor: MamsColors.foreground,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.spaceGrotesk(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: MamsColors.foreground,
      ),
      shape: const Border(bottom: BorderSide(color: MamsColors.border)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: MamsColors.gold,
      linearTrackColor: MamsColors.muted,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: MamsColors.card,
      headerBackgroundColor: MamsColors.ink,
      headerForegroundColor: MamsColors.sidebarStrong,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MamsRadius.card)),
    ),
    textTheme: body
        .copyWith(
          displayLarge: display.copyWith(fontSize: 48, height: 1.05),
          headlineMedium: display.copyWith(fontSize: 30),
          titleLarge: display.copyWith(fontSize: 22),
          titleMedium: display.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
        )
        .apply(
          bodyColor: MamsColors.foreground,
          displayColor: MamsColors.foreground,
        ),
    cardTheme: CardThemeData(
      color: MamsColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MamsRadius.card),
        side: const BorderSide(color: MamsColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MamsColors.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      hintStyle: GoogleFonts.manrope(color: MamsColors.mutedText, fontSize: 14),
      border: inputBorder(MamsColors.border),
      enabledBorder: inputBorder(MamsColors.border),
      focusedBorder: inputBorder(MamsColors.gold, 2),
      errorBorder: inputBorder(MamsColors.danger),
      focusedErrorBorder: inputBorder(MamsColors.danger, 2),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: MamsColors.foreground,
        side: const BorderSide(color: MamsColors.border),
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MamsRadius.control),
        ),
        textStyle: GoogleFonts.manrope(fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: MamsColors.onAccent,
        textStyle: GoogleFonts.manrope(fontWeight: FontWeight.w600),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: MamsColors.ink,
      contentTextStyle: GoogleFonts.manrope(color: MamsColors.onInk),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MamsRadius.control),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: MamsColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MamsRadius.card),
      ),
    ),
  );
}
