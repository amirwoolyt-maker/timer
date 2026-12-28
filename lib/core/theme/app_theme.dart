import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_scenes.dart';

abstract final class AppColors {
  static const background = Color(0xFF0A0A0C);
  static const surface = Color(0xFF131825);
  static const surfaceRaised = Color(0xFF191F2E);
  static const emerald = Color(0xFF10B981);
  static const emeraldDark = Color(0xFF059669);
  static const text = Color(0xFFF3F4F6);
  static const muted = Color(0xFF969AA6);
  static const border = Color(0x17FFFFFF);
  static const amber = Color(0xFFF5B942);
  static const red = Color(0xFFFB7185);
  static const blue = Color(0xFF60A5FA);
  static const purple = Color(0xFFA78BFA);

  static Color mutedOf(BuildContext context) =>
      Theme.of(context).colorScheme.onSurfaceVariant;

  static Color amberOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? amber
      : const Color(0xFFB45309);

  static Color blueOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? blue
      : const Color(0xFF1D4ED8);

  static Color purpleOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? purple
      : const Color(0xFF6D28D9);

  static Color redOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? red
      : const Color(0xFFBE123C);

  /// High-contrast foreground color (white or dark ink) chosen by exact WCAG contrast ratio.
  static Color onColor(Color background) {
    const ink = Color(0xFF121018);
    final bgLum = background.computeLuminance();
    final whiteRatio = (1.0 + 0.05) / (bgLum + 0.05);
    final inkLum = ink.computeLuminance();
    final inkRatio =
        (math.max(bgLum, inkLum) + 0.05) / (math.min(bgLum, inkLum) + 0.05);
    return inkRatio >= whiteRatio ? ink : Colors.white;
  }

  /// Subtle translucent scrim backing for uncarded text sitting directly over bright scene artwork.
  static Color textScrimOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF090B14).withValues(alpha: .54)
      : Colors.white.withValues(alpha: .72);
}

SystemUiOverlayStyle buildSystemOverlayStyle({
  required bool dark,
  AppScene scene = AppScene.cosmic,
}) {
  final iconBrightness = dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: iconBrightness,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: iconBrightness,
    systemNavigationBarContrastEnforced: false,
    systemStatusBarContrastEnforced: false,
  );
}

ThemeData buildAppTheme({
  required bool dark,
  AppScene scene = AppScene.cosmic,
}) {
  final accent = dark ? scene.accent : scene.lightAccent;
  final background = scene.background(dark);
  final glassSurface = scene.surface(dark);
  final solidSurface = scene.solidSurface(dark);
  final border = scene.borderColor(dark);
  final raised = Color.alphaBlend(
    (dark ? Colors.white : accent).withValues(alpha: dark ? .06 : .04),
    solidSurface,
  ).withValues(alpha: dark ? .92 : .95);
  final onSurface = dark ? AppColors.text : const Color(0xFF151E1B);
  final onSurfaceVariant = dark
      ? const Color(0xFFC2C8D6)
      : const Color(0xFF475551);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: accent,
        brightness: dark ? Brightness.dark : Brightness.light,
        surface: glassSurface,
        primary: accent,
        onPrimary: dark ? const Color(0xFF121018) : Colors.white,
      ).copyWith(
        onSurface: onSurface,
        onSurfaceVariant: onSurfaceVariant,
      );
  final overlay = buildSystemOverlayStyle(dark: dark, scene: scene);

  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Vazirmatn',
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: onSurface,
      systemOverlayStyle: overlay,
      titleTextStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 18,
        fontWeight: FontWeight.w800,
        color: onSurface,
      ),
    ),
    textTheme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light)
        .textTheme
        .apply(
          fontFamily: 'Vazirmatn',
          bodyColor: onSurface,
          displayColor: onSurface,
        ),
    dividerColor: border,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        foregroundColor: accent,
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        shape: const StadiumBorder(),
        side: BorderSide(color: accent.withValues(alpha: .48)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        shape: const StadiumBorder(),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: glassSurface,
      selectedColor: accent.withValues(alpha: dark ? .24 : .16),
      checkmarkColor: accent,
      labelStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: onSurface,
      ),
      secondaryLabelStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: accent,
      ),
      shape: const StadiumBorder(),
      side: BorderSide(color: border),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Vazirmatn',
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        side: WidgetStatePropertyAll(BorderSide(color: border)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: scheme.onPrimary,
      elevation: 4,
      shape: const StadiumBorder(),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: solidSurface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: border),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: solidSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: border),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: solidSurface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
    ),
    cardTheme: CardThemeData(
      color: glassSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: raised,
      hintStyle: TextStyle(color: onSurfaceVariant, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? solidSurface : const Color(0xFF1F2937),
      contentTextStyle: const TextStyle(
        fontFamily: 'Vazirmatn',
        color: Colors.white,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
