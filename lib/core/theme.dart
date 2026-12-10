// MIXVY Neon Noir design system
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/font_fallbacks.dart';

// ── MIXVY Brand Design Tokens ────────────────────────────────────────────────
// Electric Cyan · Neon Violet · Vibrant Magenta · Deep Obsidian
class VelvetNoir {
  static const Color surface = Color(0xFF0B0D14);
  static const Color surfaceLow = Color(0xFF10131D);
  static const Color surfaceContainer = Color(0xFF131622);
  static const Color surfaceHigh = Color(0xFF141826);
  static const Color surfaceBright = Color(0xFF1A1F30);
  static const Color surfaceHighest = Color(0xFF20263A);

  static const Color primary = Color(0xFF00E5FF);
  static const Color neonViolet = Color(0xFF7B61FF);
  static const Color primaryDim = neonViolet;
  static const Color secondary = Color(0xFFFF2E93);
  static const Color secondaryBright = Color(0xFFFF2E93);
  static const Color gold = primary;

  static const Color onSurface = Color(0xFFF8FAFC);
  static const Color onSurfaceVariant = Color(0xB3F8FAFC);
  static const Color outlineVariant = Color(0xFF232942);
  static const Color ink = Color(0xFF090B10);

  // Status
  static const Color error = Color(0xFFB3261E);
  static const Color success = Color(0xFF22C55E);
  static const Color liveGlow = success;

  // Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, neonViolet, secondary],
  );
  static const LinearGradient neonGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, neonViolet, secondary],
  );

  // Glassmorphism utility
  static BoxDecoration glass({
    double opacity = 0.10,
    double blur = 20.0,
    BorderRadius? borderRadius,
  }) =>
      BoxDecoration(
        color: Colors.white.withValues(alpha: opacity),
        borderRadius: borderRadius ?? BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      );
}

TextStyle _playfair(TextStyle style) => withMixvyFontFallback(style);
TextStyle _raleway(TextStyle style) => withMixvyFontFallback(style);

final ThemeData midnightCreativeTheme = ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  scaffoldBackgroundColor: VelvetNoir.surface,
  colorScheme: const ColorScheme.dark(
    primary: VelvetNoir.primary,
    secondary: VelvetNoir.secondary,
    surface: VelvetNoir.surface,
    error: VelvetNoir.error,
    onPrimary: VelvetNoir.ink,
    onSecondary: VelvetNoir.onSurface,
    onSurface: VelvetNoir.onSurface,
    onError: VelvetNoir.surface,
    surfaceContainerLow: VelvetNoir.surfaceLow,
    surfaceContainer: VelvetNoir.surfaceContainer,
    surfaceContainerHigh: VelvetNoir.surfaceHigh,
    surfaceContainerHighest: VelvetNoir.surfaceHighest,
    outline: VelvetNoir.outlineVariant,
  ),
  textTheme: TextTheme(
    // Display & Headline — Montserrat (elegant bold)
    displayLarge: _playfair(
      GoogleFonts.playfairDisplay(
        fontWeight: FontWeight.w700,
        fontSize: 32,
        letterSpacing: -0.5,
        color: VelvetNoir.onSurface,
      ),
    ),
    displayMedium: _playfair(
      GoogleFonts.playfairDisplay(
        fontWeight: FontWeight.w700,
        fontSize: 28,
        letterSpacing: -0.3,
        color: VelvetNoir.onSurface,
      ),
    ),
    headlineLarge: _playfair(
      GoogleFonts.playfairDisplay(
        fontWeight: FontWeight.w700,
        fontSize: 26,
        color: VelvetNoir.onSurface,
      ),
    ),
    headlineMedium: _playfair(
      GoogleFonts.playfairDisplay(
        fontWeight: FontWeight.w600,
        fontSize: 20,
        color: VelvetNoir.onSurface,
      ),
    ),
    headlineSmall: _playfair(
      GoogleFonts.playfairDisplay(
        fontWeight: FontWeight.w600,
        fontSize: 18,
        color: VelvetNoir.onSurface,
      ),
    ),
    titleLarge: _playfair(
      GoogleFonts.playfairDisplay(
        fontWeight: FontWeight.w600,
        fontSize: 20,
        color: VelvetNoir.onSurface,
      ),
    ),
    // Body & Labels — System Sans-Serif
    titleMedium: _raleway(
      const TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 16,
        color: VelvetNoir.onSurface,
      ),
    ),
    titleSmall: _raleway(
      const TextStyle(
        fontWeight: FontWeight.w500,
        fontSize: 14,
        color: VelvetNoir.onSurface,
      ),
    ),
    bodyLarge: _raleway(
      const TextStyle(fontSize: 16, color: VelvetNoir.onSurface),
    ),
    bodyMedium: _raleway(
      const TextStyle(fontSize: 14, color: VelvetNoir.onSurfaceVariant),
    ),
    bodySmall: _raleway(
      const TextStyle(fontSize: 12, color: VelvetNoir.onSurfaceVariant),
    ),
    labelLarge: _raleway(
      const TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 14,
        letterSpacing: 0.8,
        color: VelvetNoir.onSurface,
      ),
    ),
    labelMedium: _raleway(
      const TextStyle(
        fontWeight: FontWeight.w500,
        fontSize: 12,
        letterSpacing: 0.6,
        color: VelvetNoir.onSurface,
      ),
    ),
    labelSmall: _raleway(
      const TextStyle(
        fontWeight: FontWeight.w500,
        fontSize: 11,
        letterSpacing: 1.0,
        color: VelvetNoir.onSurfaceVariant,
      ),
    ),
  ),
  appBarTheme: AppBarTheme(
    backgroundColor: VelvetNoir.surface,
    elevation: 0,
    scrolledUnderElevation: 0,
    surfaceTintColor: Colors.transparent,
    foregroundColor: VelvetNoir.onSurface,
    centerTitle: true,
    titleTextStyle: _playfair(
      GoogleFonts.playfairDisplay(
        color: VelvetNoir.onSurface,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
    ),
  ),
  tabBarTheme: TabBarThemeData(
    labelColor: VelvetNoir.primary,
    unselectedLabelColor: VelvetNoir.onSurfaceVariant,
    indicatorColor: VelvetNoir.primary,
    dividerColor: const Color(0x1AFFFFFF),
    labelStyle: const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.4,
    ),
  ),
  cardTheme: CardThemeData(
    elevation: 0,
    color: VelvetNoir.surfaceBright,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: VelvetNoir.outlineVariant),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: VelvetNoir.surfaceBright,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: VelvetNoir.primary, width: 1.5),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: VelvetNoir.primary,
      foregroundColor: VelvetNoir.ink,
      minimumSize: const Size(88, 52),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      textStyle: const TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 16,
        letterSpacing: 0.6,
      ),
      elevation: 0,
    ),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: VelvetNoir.primary,
      foregroundColor: VelvetNoir.ink,
      minimumSize: const Size(88, 52),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      foregroundColor: VelvetNoir.primary,
      side: const BorderSide(color: VelvetNoir.primary, width: 1.5),
      minimumSize: const Size(88, 52),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(foregroundColor: VelvetNoir.primary),
  ),
  listTileTheme: ListTileThemeData(
    iconColor: VelvetNoir.onSurfaceVariant,
    textColor: VelvetNoir.onSurface,
    tileColor: Colors.transparent,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
  ),
  drawerTheme: const DrawerThemeData(
    backgroundColor: VelvetNoir.surfaceLow,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: VelvetNoir.surfaceLow,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
  ),
  dialogTheme: DialogThemeData(
    backgroundColor: VelvetNoir.surfaceHigh,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    titleTextStyle: _playfair(
      GoogleFonts.playfairDisplay(
        color: VelvetNoir.onSurface,
        fontWeight: FontWeight.w700,
        fontSize: 22,
      ),
    ),
    contentTextStyle: _raleway(
      GoogleFonts.raleway(
        color: VelvetNoir.onSurfaceVariant,
        fontSize: 14,
        height: 1.45,
      ),
    ),
  ),
  iconTheme: const IconThemeData(color: VelvetNoir.onSurfaceVariant),
  dividerTheme: const DividerThemeData(
    color: Color(0x1A73757D),
    thickness: 1,
    space: 24,
  ),
  snackBarTheme: SnackBarThemeData(
    backgroundColor: VelvetNoir.surfaceHigh,
    contentTextStyle: _raleway(
      GoogleFonts.raleway(
        color: VelvetNoir.onSurface,
        fontSize: 14,
        height: 1.4,
      ),
    ),
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  ),
  bottomNavigationBarTheme: const BottomNavigationBarThemeData(
    backgroundColor: VelvetNoir.surfaceLow,
    selectedItemColor: VelvetNoir.primary,
    unselectedItemColor: VelvetNoir.onSurfaceVariant,
    type: BottomNavigationBarType.fixed,
    elevation: 0,
  ),
);
