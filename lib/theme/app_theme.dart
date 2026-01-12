import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scanner_champ/theme/theme_controller.dart';

class AppThemeExtras extends ThemeExtension<AppThemeExtras> {
  final Gradient headerGradient;
  final Gradient panelGradient;
  final Color outlineColor;
  final Color glowColor;

  const AppThemeExtras({
    required this.headerGradient,
    required this.panelGradient,
    required this.outlineColor,
    required this.glowColor,
  });

  @override
  AppThemeExtras copyWith({
    Gradient? headerGradient,
    Gradient? panelGradient,
    Color? outlineColor,
    Color? glowColor,
  }) {
    return AppThemeExtras(
      headerGradient: headerGradient ?? this.headerGradient,
      panelGradient: panelGradient ?? this.panelGradient,
      outlineColor: outlineColor ?? this.outlineColor,
      glowColor: glowColor ?? this.glowColor,
    );
  }

  @override
  ThemeExtension<AppThemeExtras> lerp(
    ThemeExtension<AppThemeExtras>? other,
    double t,
  ) {
    if (other is! AppThemeExtras) return this;
    return AppThemeExtras(
      headerGradient: Gradient.lerp(headerGradient, other.headerGradient, t) ??
          headerGradient,
      panelGradient: Gradient.lerp(panelGradient, other.panelGradient, t) ??
          panelGradient,
      outlineColor: Color.lerp(outlineColor, other.outlineColor, t) ??
          outlineColor,
      glowColor: Color.lerp(glowColor, other.glowColor, t) ?? glowColor,
    );
  }
}

class AppTheme {
  static ThemeData buildTheme(AppThemeStyle style, Brightness brightness) {
    final tokens = _tokensFor(style, brightness);
    final colorScheme = tokens.colorScheme;

    final baseTextTheme = GoogleFonts.spaceGroteskTextTheme(
      brightness == Brightness.dark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
    ).copyWith(
      displayLarge: GoogleFonts.spaceGrotesk(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
      displayMedium: GoogleFonts.spaceGrotesk(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      titleLarge: GoogleFonts.spaceGrotesk(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      titleMedium: GoogleFonts.spaceGrotesk(
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: GoogleFonts.spaceGrotesk(
        fontWeight: FontWeight.w500,
      ),
      bodyMedium: GoogleFonts.spaceGrotesk(),
      labelLarge: GoogleFonts.spaceGrotesk(
        fontWeight: FontWeight.w600,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.background,
      textTheme: baseTextTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        titleTextStyle: baseTextTheme.titleLarge?.copyWith(
          color: colorScheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surface,
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: tokens.outlineColor),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colorScheme.surfaceVariant,
        selectedColor: colorScheme.primaryContainer,
        disabledColor: colorScheme.surfaceVariant,
        labelStyle: baseTextTheme.labelMedium?.copyWith(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tokens.outlineColor),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surface,
        indicatorColor: colorScheme.primaryContainer,
        labelTextStyle: MaterialStatePropertyAll(
          baseTextTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        iconTheme: MaterialStateProperty.resolveWith(
          (states) {
            if (states.contains(MaterialState.selected)) {
              return IconThemeData(color: colorScheme.primary);
            }
            return IconThemeData(color: colorScheme.onSurfaceVariant);
          },
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: tokens.outlineColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: tokens.outlineColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colorScheme.inverseSurface,
        contentTextStyle: baseTextTheme.bodyMedium?.copyWith(
          color: colorScheme.onInverseSurface,
        ),
      ),
      extensions: [
        AppThemeExtras(
          headerGradient: tokens.headerGradient,
          panelGradient: tokens.panelGradient,
          outlineColor: tokens.outlineColor,
          glowColor: tokens.glowColor,
        ),
      ],
    );
  }

  static _ThemeTokens _tokensFor(AppThemeStyle style, Brightness brightness) {
    switch (style) {
      case AppThemeStyle.dune:
        return _ThemeTokens.dune(brightness);
      case AppThemeStyle.tide:
        return _ThemeTokens.tide(brightness);
      case AppThemeStyle.aurora:
        return _ThemeTokens.aurora(brightness);
      case AppThemeStyle.forge:
      default:
        return _ThemeTokens.forge(brightness);
    }
  }
}

class _ThemeTokens {
  final ColorScheme colorScheme;
  final Gradient headerGradient;
  final Gradient panelGradient;
  final Color outlineColor;
  final Color glowColor;

  const _ThemeTokens({
    required this.colorScheme,
    required this.headerGradient,
    required this.panelGradient,
    required this.outlineColor,
    required this.glowColor,
  });

  factory _ThemeTokens.forge(Brightness brightness) {
    if (brightness == Brightness.dark) {
      const primary = Color(0xFFF1A27A);
      const secondary = Color(0xFF63C8B4);
      const background = Color(0xFF15110C);
      const surface = Color(0xFF1E1811);
      final scheme = ColorScheme.dark(
        primary: primary,
        secondary: secondary,
        tertiary: const Color(0xFFB28C55),
        background: background,
        surface: surface,
        onSurface: const Color(0xFFF4EBDD),
        onBackground: const Color(0xFFF4EBDD),
        primaryContainer: const Color(0xFF3B2415),
        secondaryContainer: const Color(0xFF113731),
        tertiaryContainer: const Color(0xFF2C2013),
        surfaceVariant: const Color(0xFF2A2119),
        outlineVariant: const Color(0xFF3E3124),
      );
      return _ThemeTokens(
        colorScheme: scheme,
        headerGradient: const LinearGradient(
          colors: [Color(0xFF3B2415), Color(0xFF1E1811)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        panelGradient: const LinearGradient(
          colors: [Color(0xFF2A2119), Color(0xFF1E1811)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        outlineColor: const Color(0xFF3E3124),
        glowColor: primary,
      );
    }

    const primary = Color(0xFFC3582E);
    const secondary = Color(0xFF1E6A59);
    const background = Color(0xFFF5EEE2);
    const surface = Color(0xFFFCF8F1);
    final scheme = ColorScheme.light(
      primary: primary,
      secondary: secondary,
      tertiary: const Color(0xFF8B6A3E),
      background: background,
      surface: surface,
      onSurface: const Color(0xFF1F1A17),
      onBackground: const Color(0xFF1F1A17),
      primaryContainer: const Color(0xFFF1D7C9),
      secondaryContainer: const Color(0xFFD3EEE7),
      tertiaryContainer: const Color(0xFFF3E2CC),
      surfaceVariant: const Color(0xFFF3E8DA),
      outlineVariant: const Color(0xFFE4D6C4),
    );
    return _ThemeTokens(
      colorScheme: scheme,
      headerGradient: const LinearGradient(
        colors: [Color(0xFFF2DCCB), Color(0xFFFCF8F1)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      panelGradient: const LinearGradient(
        colors: [Color(0xFFFDF9F3), Color(0xFFF3E8DA)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ),
      outlineColor: const Color(0xFFE4D6C4),
      glowColor: primary,
    );
  }

  factory _ThemeTokens.dune(Brightness brightness) {
    if (brightness == Brightness.dark) {
      const primary = Color(0xFFE1B857);
      const secondary = Color(0xFF48B09C);
      const background = Color(0xFF101417);
      const surface = Color(0xFF1A1F22);
      final scheme = ColorScheme.dark(
        primary: primary,
        secondary: secondary,
        tertiary: const Color(0xFF9F8A5D),
        background: background,
        surface: surface,
        onSurface: const Color(0xFFF1EFE7),
        onBackground: const Color(0xFFF1EFE7),
        primaryContainer: const Color(0xFF3F2E12),
        secondaryContainer: const Color(0xFF0E2E29),
        tertiaryContainer: const Color(0xFF2B2417),
        surfaceVariant: const Color(0xFF262C31),
        outlineVariant: const Color(0xFF323941),
      );
      return _ThemeTokens(
        colorScheme: scheme,
        headerGradient: const LinearGradient(
          colors: [Color(0xFF2D2416), Color(0xFF1A1F22)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        panelGradient: const LinearGradient(
          colors: [Color(0xFF22282D), Color(0xFF1A1F22)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        outlineColor: const Color(0xFF323941),
        glowColor: primary,
      );
    }

    const primary = Color(0xFFD8A437);
    const secondary = Color(0xFF108B70);
    const background = Color(0xFFF8F3E7);
    const surface = Color(0xFFFEFBF4);
    final scheme = ColorScheme.light(
      primary: primary,
      secondary: secondary,
      tertiary: const Color(0xFF7C6A3D),
      background: background,
      surface: surface,
      onSurface: const Color(0xFF1F1C17),
      onBackground: const Color(0xFF1F1C17),
      primaryContainer: const Color(0xFFF4E2BD),
      secondaryContainer: const Color(0xFFCDEEE4),
      tertiaryContainer: const Color(0xFFF1E2C5),
      surfaceVariant: const Color(0xFFF0E6D2),
      outlineVariant: const Color(0xFFE3D8C1),
    );
    return _ThemeTokens(
      colorScheme: scheme,
      headerGradient: const LinearGradient(
        colors: [Color(0xFFF4E2BD), Color(0xFFFEFBF4)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      panelGradient: const LinearGradient(
        colors: [Color(0xFFFEFBF4), Color(0xFFF0E6D2)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ),
      outlineColor: const Color(0xFFE3D8C1),
      glowColor: primary,
    );
  }

  factory _ThemeTokens.tide(Brightness brightness) {
    if (brightness == Brightness.dark) {
      const primary = Color(0xFF5BC0EB);
      const secondary = Color(0xFF20C997);
      const background = Color(0xFF0C1218);
      const surface = Color(0xFF141B22);
      final scheme = ColorScheme.dark(
        primary: primary,
        secondary: secondary,
        tertiary: const Color(0xFF4EBCEB),
        background: background,
        surface: surface,
        onSurface: const Color(0xFFE9F1F6),
        onBackground: const Color(0xFFE9F1F6),
        primaryContainer: const Color(0xFF123447),
        secondaryContainer: const Color(0xFF0E2D25),
        tertiaryContainer: const Color(0xFF0E2E3C),
        surfaceVariant: const Color(0xFF1D2730),
        outlineVariant: const Color(0xFF2A3540),
      );
      return _ThemeTokens(
        colorScheme: scheme,
        headerGradient: const LinearGradient(
          colors: [Color(0xFF102A3A), Color(0xFF141B22)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        panelGradient: const LinearGradient(
          colors: [Color(0xFF1B2630), Color(0xFF141B22)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        outlineColor: const Color(0xFF2A3540),
        glowColor: primary,
      );
    }

    const primary = Color(0xFF1B89B5);
    const secondary = Color(0xFF109E7A);
    const background = Color(0xFFE8F2F5);
    const surface = Color(0xFFF6FBFC);
    final scheme = ColorScheme.light(
      primary: primary,
      secondary: secondary,
      tertiary: const Color(0xFF0F7FA8),
      background: background,
      surface: surface,
      onSurface: const Color(0xFF142027),
      onBackground: const Color(0xFF142027),
      primaryContainer: const Color(0xFFD0EBF5),
      secondaryContainer: const Color(0xFFCDEFE6),
      tertiaryContainer: const Color(0xFFCBE3EE),
      surfaceVariant: const Color(0xFFE0EEF2),
      outlineVariant: const Color(0xFFD3E0E5),
    );
    return _ThemeTokens(
      colorScheme: scheme,
      headerGradient: const LinearGradient(
        colors: [Color(0xFFD0EBF5), Color(0xFFF6FBFC)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      panelGradient: const LinearGradient(
        colors: [Color(0xFFF6FBFC), Color(0xFFE0EEF2)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ),
      outlineColor: const Color(0xFFD3E0E5),
      glowColor: primary,
    );
  }

  factory _ThemeTokens.aurora(Brightness brightness) {
    if (brightness == Brightness.dark) {
      const primary = Color(0xFFB47AF9);
      const secondary = Color(0xFF44D9B6);
      const background = Color(0xFF0E1016);
      const surface = Color(0xFF181B22);
      final scheme = ColorScheme.dark(
        primary: primary,
        secondary: secondary,
        tertiary: const Color(0xFF6ED6FF),
        background: background,
        surface: surface,
        onSurface: const Color(0xFFEDE9F7),
        onBackground: const Color(0xFFEDE9F7),
        primaryContainer: const Color(0xFF2D1A4A),
        secondaryContainer: const Color(0xFF0E2C27),
        tertiaryContainer: const Color(0xFF133141),
        surfaceVariant: const Color(0xFF232834),
        outlineVariant: const Color(0xFF313949),
      );
      return _ThemeTokens(
        colorScheme: scheme,
        headerGradient: const LinearGradient(
          colors: [Color(0xFF2B1B3B), Color(0xFF181B22)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        panelGradient: const LinearGradient(
          colors: [Color(0xFF232834), Color(0xFF181B22)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        outlineColor: const Color(0xFF313949),
        glowColor: primary,
      );
    }

    const primary = Color(0xFF7A4CE0);
    const secondary = Color(0xFF1E9E88);
    const background = Color(0xFFF3F0FA);
    const surface = Color(0xFFFBFAFE);
    final scheme = ColorScheme.light(
      primary: primary,
      secondary: secondary,
      tertiary: const Color(0xFF4B9CD3),
      background: background,
      surface: surface,
      onSurface: const Color(0xFF1A1623),
      onBackground: const Color(0xFF1A1623),
      primaryContainer: const Color(0xFFE3D6FF),
      secondaryContainer: const Color(0xFFD1F1EA),
      tertiaryContainer: const Color(0xFFD6E9F7),
      surfaceVariant: const Color(0xFFE9E3F4),
      outlineVariant: const Color(0xFFDAD2EA),
    );
    return _ThemeTokens(
      colorScheme: scheme,
      headerGradient: const LinearGradient(
        colors: [Color(0xFFE5DBFF), Color(0xFFFBFAFE)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      panelGradient: const LinearGradient(
        colors: [Color(0xFFFBFAFE), Color(0xFFE9E3F4)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ),
      outlineColor: const Color(0xFFDAD2EA),
      glowColor: primary,
    );
  }
}
