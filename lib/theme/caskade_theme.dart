import 'package:material_ui/material_ui.dart';

import 'caskade_tokens.dart';

/// Builds Caskade's Nexus Material 3 dark theme strictly from [CaskadeTokens].
abstract final class CaskadeTheme {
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
      scaffoldBackgroundColor: CaskadeTokens.surfaceBase,
      dividerColor: CaskadeTokens.border,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: CaskadeTokens.fg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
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
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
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
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: CaskadeTokens.surfaceOverlay,
        hintStyle: const TextStyle(color: CaskadeTokens.fgSubtle),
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
        contentTextStyle: const TextStyle(color: CaskadeTokens.fg),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
          side: const BorderSide(color: CaskadeTokens.borderStrong),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: CaskadeTokens.surfaceOverlay,
        surfaceTintColor: Colors.transparent,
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
