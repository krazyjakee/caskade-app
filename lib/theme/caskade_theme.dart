import 'package:material_ui/material_ui.dart';

import 'caskade_tokens.dart';

/// Builds Caskade's Nexus Material 3 dark theme strictly from [CaskadeTokens].
abstract final class CaskadeTheme {
  /// HUD uppercase micro-label style (Oxanium).
  static const TextStyle hudLabelStyle = TextStyle(
    fontFamily: CaskadeTokens.fontDisplay,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.2,
  );

  /// 6-digit pairing commitment code style (Oxanium with tabular numerals).
  static const TextStyle pairingCodeStyle = TextStyle(
    fontFamily: CaskadeTokens.fontDisplay,
    color: CaskadeTokens.accentAlt,
    fontSize: 34,
    fontWeight: FontWeight.w700,
    letterSpacing: 6,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Technical status / link badge label style (JetBrains Mono).
  static const TextStyle monoBadgeStyle = TextStyle(
    fontFamily: CaskadeTokens.fontMono,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
  );

  /// Monospace style for routes, URIs, and technical data (JetBrains Mono).
  static const TextStyle monoStyle = TextStyle(
    fontFamily: CaskadeTokens.fontMono,
  );

  static ThemeData nexus() {
    const colorScheme = ColorScheme.dark(
      primary: CaskadeTokens.accent,
      onPrimary: CaskadeTokens.accentFg,
      secondary: CaskadeTokens.accentAlt,
      onSecondary: CaskadeTokens.surfaceBase,
      tertiary: CaskadeTokens.accentStrong,
      onTertiary: CaskadeTokens.accentFg,
      error: CaskadeTokens.danger,
      onError: CaskadeTokens.white,
      surface: CaskadeTokens.surfaceBase,
      onSurface: CaskadeTokens.fg,
      onSurfaceVariant: CaskadeTokens.fgMuted,
      outline: CaskadeTokens.borderStrong,
      outlineVariant: CaskadeTokens.border,
      surfaceContainerLowest: CaskadeTokens.surfaceBase,
      surfaceContainerLow: CaskadeTokens.surfaceRaisedSolid,
      surfaceContainer: CaskadeTokens.surfaceOverlay,
      surfaceContainerHigh: CaskadeTokens.surfaceHover,
      surfaceContainerHighest: CaskadeTokens.surfaceHover,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      fontFamily: CaskadeTokens.fontSans,
      scaffoldBackgroundColor: CaskadeTokens.surfaceBase,
      dividerColor: CaskadeTokens.border,
    );

    TextTheme applyCaskadeTypography(TextTheme source) {
      return source.copyWith(
        displayLarge: source.displayLarge?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
        ),
        displayMedium: source.displayMedium?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
        ),
        displaySmall: source.displaySmall?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
        ),
        headlineLarge: source.headlineLarge?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
        ),
        headlineMedium: source.headlineMedium?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
        ),
        headlineSmall: source.headlineSmall?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
        ),
        titleLarge: source.titleLarge?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
        ),
      );
    }

    return base.copyWith(
      textTheme: applyCaskadeTypography(base.textTheme),
      primaryTextTheme: applyCaskadeTypography(base.primaryTextTheme),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: CaskadeTokens.fg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: CaskadeTokens.fontDisplay,
          color: CaskadeTokens.fg,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: CaskadeTokens.surfaceRaised,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CaskadeTokens.radiusPanel),
          side: const BorderSide(color: CaskadeTokens.border),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: CaskadeTokens.surfaceRaisedSolid,
        indicatorColor: CaskadeTokens.accent.withValues(alpha: 0.22),
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: CaskadeTokens.fontSans,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? CaskadeTokens.fg : CaskadeTokens.fgMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? CaskadeTokens.accentAlt : CaskadeTokens.fgMuted,
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: CaskadeTokens.accent,
          foregroundColor: CaskadeTokens.accentFg,
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
          ),
          textStyle: const TextStyle(
            fontFamily: CaskadeTokens.fontSans,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: CaskadeTokens.fg,
          side: const BorderSide(color: CaskadeTokens.borderStrong),
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
          ),
          textStyle: const TextStyle(
            fontFamily: CaskadeTokens.fontSans,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: const TextStyle(
            fontFamily: CaskadeTokens.fontSans,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: CaskadeTokens.surfaceOverlay,
        hintStyle: const TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          color: CaskadeTokens.fgSubtle,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
          borderSide: const BorderSide(color: CaskadeTokens.borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
          borderSide: const BorderSide(color: CaskadeTokens.borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
          borderSide: const BorderSide(
            color: CaskadeTokens.accentAlt,
            width: 1.5,
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: CaskadeTokens.surfaceOverlay,
        selectedColor: CaskadeTokens.accent.withValues(alpha: 0.25),
        side: const BorderSide(color: CaskadeTokens.borderStrong),
        labelStyle: const TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          color: CaskadeTokens.fg,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: CaskadeTokens.surfaceOverlay,
        contentTextStyle: const TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          color: CaskadeTokens.fg,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
          side: const BorderSide(color: CaskadeTokens.borderStrong),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: CaskadeTokens.surfaceOverlay,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          fontFamily: CaskadeTokens.fontDisplay,
          color: CaskadeTokens.fg,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
        contentTextStyle: const TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          color: CaskadeTokens.fgMuted,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CaskadeTokens.radiusPanel),
          side: const BorderSide(color: CaskadeTokens.borderStrong),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: CaskadeTokens.surfaceOverlay,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: CaskadeTokens.fgSubtle,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(CaskadeTokens.radiusPanel),
          ),
        ),
      ),
    );
  }
}
