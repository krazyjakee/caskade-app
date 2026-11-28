import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'caskade_tokens.dart';

/// Builds Caskade Material 3 themes (Nexus, Cobalt, Emerald, Engage) strictly
/// from [CaskadeTokens] and [CaskadePalette].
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

  /// Builds a theme for the given [preset], optional [customAccent] (checked
  /// for >= 3:1 contrast against surfaces, or >= 4.5:1 when [highContrast] is
  /// enabled), [density], [reduceEffects], and [highContrast].
  static ThemeData build({
    CaskadeThemePreset preset = CaskadeThemePreset.nexus,
    Color? customAccent,
    CaskadeDensity density = CaskadeDensity.comfortable,
    bool reduceEffects = false,
    bool highContrast = false,
  }) {
    final palette = CaskadePalette.resolve(
      preset: preset,
      customAccent: customAccent,
      density: density,
      reduceEffects: reduceEffects,
      highContrast: highContrast,
    );
    return fromPalette(palette);
  }

  /// Convenience wrapper returning the default Nexus dark theme.
  static ThemeData nexus() => build();

  /// Builds a full Material 3 [ThemeData] directly from a resolved [palette].
  static ThemeData fromPalette(CaskadePalette palette) {
    final onSecondary = accessibleForegroundFor(palette.accentAlt);
    final onError = accessibleForegroundFor(palette.danger);

    final colorScheme = palette.isDark
        ? ColorScheme.dark(
            primary: palette.accent,
            onPrimary: palette.accentFg,
            secondary: palette.accentAlt,
            onSecondary: onSecondary,
            tertiary: palette.accentStrong,
            onTertiary: accessibleForegroundFor(palette.accentStrong),
            error: palette.danger,
            onError: onError,
            surface: palette.surfaceBase,
            onSurface: palette.fg,
            onSurfaceVariant: palette.fgMuted,
            outline: palette.borderStrong,
            outlineVariant: palette.border,
            surfaceContainerLowest: palette.surfaceBase,
            surfaceContainerLow: palette.surfaceRaisedSolid,
            surfaceContainer: palette.surfaceOverlay,
            surfaceContainerHigh: palette.surfaceHover,
            surfaceContainerHighest: palette.surfaceHover,
          )
        : ColorScheme.light(
            primary: palette.accent,
            onPrimary: palette.accentFg,
            secondary: palette.accentAlt,
            onSecondary: onSecondary,
            tertiary: palette.accentStrong,
            onTertiary: accessibleForegroundFor(palette.accentStrong),
            error: palette.danger,
            onError: onError,
            surface: palette.surfaceBase,
            onSurface: palette.fg,
            onSurfaceVariant: palette.fgMuted,
            outline: palette.borderStrong,
            outlineVariant: palette.border,
            surfaceContainerLowest: palette.surfaceBase,
            surfaceContainerLow: palette.surfaceRaisedSolid,
            surfaceContainer: palette.surfaceOverlay,
            surfaceContainerHigh: palette.surfaceHover,
            surfaceContainerHighest: palette.surfaceHover,
          );

    final base = ThemeData(
      useMaterial3: true,
      brightness: palette.brightness,
      colorScheme: colorScheme,
      fontFamily: CaskadeTokens.fontSans,
      visualDensity: palette.visualDensity,
      scaffoldBackgroundColor: palette.surfaceBase,
      dividerColor: palette.border,
      extensions: <ThemeExtension<dynamic>>[palette],
    );

    TextTheme applyCaskadeTypography(TextTheme source) {
      return source.copyWith(
        displayLarge: source.displayLarge?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
          color: palette.fg,
        ),
        displayMedium: source.displayMedium?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
          color: palette.fg,
        ),
        displaySmall: source.displaySmall?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
          color: palette.fg,
        ),
        headlineLarge: source.headlineLarge?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
          color: palette.fg,
        ),
        headlineMedium: source.headlineMedium?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
          color: palette.fg,
        ),
        headlineSmall: source.headlineSmall?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
          color: palette.fg,
        ),
        titleLarge: source.titleLarge?.copyWith(
          fontFamily: CaskadeTokens.fontDisplay,
          color: palette.fg,
        ),
      );
    }

    final isHighContrast = palette.isHighContrast;
    final focusOutlineColor = palette.isDark
        ? palette.accentAlt
        : palette.accent;
    final controlBorderWidth = isHighContrast ? 1.5 : 1.0;
    final focusBorderWidth = isHighContrast ? 2.5 : 1.5;

    final buttonMinSize = palette.isCompact
        ? const Size(48, 40)
        : const Size(48, 44);
    final filledPadding = palette.isCompact
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 18, vertical: 10);
    final outlinedPadding = palette.isCompact
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 10);
    final inputPadding = palette.isCompact
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 9)
        : const EdgeInsets.symmetric(horizontal: 14, vertical: 12);

    final overlayStyle = palette.isDark
        ? SystemUiOverlayStyle.light.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: palette.surfaceRaisedSolid,
            systemNavigationBarIconBrightness: Brightness.light,
          )
        : SystemUiOverlayStyle.dark.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: palette.surfaceRaisedSolid,
            systemNavigationBarIconBrightness: Brightness.dark,
          );

    return base.copyWith(
      textTheme: applyCaskadeTypography(base.textTheme),
      primaryTextTheme: applyCaskadeTypography(base.primaryTextTheme),
      iconTheme: IconThemeData(color: palette.fg),
      focusColor: focusOutlineColor.withValues(
        alpha: isHighContrast ? 0.35 : 0.16,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: palette.fg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: overlayStyle,
        titleTextStyle: TextStyle(
          fontFamily: CaskadeTokens.fontDisplay,
          color: palette.fg,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.surfaceRaised,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(palette.radiusPanel),
          side: BorderSide(
            color: isHighContrast ? palette.borderStrong : palette.border,
            width: controlBorderWidth,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surfaceRaisedSolid,
        indicatorColor: isHighContrast
            ? palette.accent
            : palette.accent.withValues(alpha: palette.isDark ? 0.22 : 0.16),
        indicatorShape: isHighContrast
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  palette.radiusControl.clamp(0.0, 20.0),
                ),
                side: BorderSide(color: palette.fg, width: 1.5),
              )
            : null,
        surfaceTintColor: Colors.transparent,
        height: palette.isCompact ? 68 : 76,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: CaskadeTokens.fontSans,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? palette.fg : palette.fgMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected
                ? (isHighContrast
                      ? palette.accentFg
                      : (palette.isDark ? palette.accentAlt : palette.accent))
                : palette.fgMuted,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: palette.surfaceRaisedSolid,
        indicatorColor: isHighContrast
            ? palette.accent
            : palette.accent.withValues(alpha: palette.isDark ? 0.22 : 0.16),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            palette.radiusControl.clamp(0.0, 20.0),
          ),
          side: isHighContrast
              ? BorderSide(color: palette.fg, width: 1.5)
              : BorderSide.none,
        ),
        useIndicator: true,
        minWidth: palette.isCompact ? 72 : 80,
        minExtendedWidth: palette.isCompact ? 188 : 204,
        selectedIconTheme: IconThemeData(
          size: 22,
          color: isHighContrast
              ? palette.accentFg
              : (palette.isDark ? palette.accentAlt : palette.accent),
        ),
        unselectedIconTheme: IconThemeData(size: 22, color: palette.fgMuted),
        selectedLabelTextStyle: TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: palette.fg,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: palette.fgMuted,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              backgroundColor: palette.accent,
              foregroundColor: palette.accentFg,
              minimumSize: buttonMinSize,
              padding: filledPadding,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(palette.radiusControl),
              ),
              textStyle: const TextStyle(
                fontFamily: CaskadeTokens.fontSans,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ).copyWith(
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return BorderSide(color: palette.fg, width: focusBorderWidth);
                }
                if (isHighContrast) {
                  return BorderSide(color: palette.borderStrong, width: 1.5);
                }
                return BorderSide.none;
              }),
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              foregroundColor: palette.fg,
              side: BorderSide(
                color: palette.borderStrong,
                width: controlBorderWidth,
              ),
              minimumSize: buttonMinSize,
              padding: outlinedPadding,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(palette.radiusControl),
              ),
              textStyle: const TextStyle(
                fontFamily: CaskadeTokens.fontSans,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ).copyWith(
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return BorderSide(
                    color: focusOutlineColor,
                    width: focusBorderWidth,
                  );
                }
                return BorderSide(
                  color: palette.borderStrong,
                  width: controlBorderWidth,
                );
              }),
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style:
            TextButton.styleFrom(
              foregroundColor: palette.isDark
                  ? palette.accentAlt
                  : palette.accent,
              minimumSize: buttonMinSize,
              textStyle: const TextStyle(
                fontFamily: CaskadeTokens.fontSans,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ).copyWith(
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return BorderSide(
                    color: focusOutlineColor,
                    width: focusBorderWidth,
                  );
                }
                return BorderSide.none;
              }),
            ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(
            kMinInteractiveDimension,
            kMinInteractiveDimension,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.accentFg;
          }
          return palette.fgMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.accent;
          }
          return palette.surfaceOverlay;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return focusOutlineColor;
          }
          if (states.contains(WidgetState.selected)) {
            return isHighContrast ? palette.fg : palette.accent;
          }
          return palette.borderStrong;
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surfaceOverlay,
        hintStyle: TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          color: palette.fgSubtle,
        ),
        contentPadding: inputPadding,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(palette.radiusInput),
          borderSide: BorderSide(
            color: palette.borderStrong,
            width: controlBorderWidth,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(palette.radiusInput),
          borderSide: BorderSide(
            color: palette.borderStrong,
            width: controlBorderWidth,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(palette.radiusInput),
          borderSide: BorderSide(
            color: focusOutlineColor,
            width: focusBorderWidth,
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: palette.surfaceOverlay,
        selectedColor: isHighContrast
            ? palette.accent
            : palette.accent.withValues(alpha: palette.isDark ? 0.25 : 0.16),
        side: BorderSide(
          color: palette.borderStrong,
          width: controlBorderWidth,
        ),
        labelStyle: TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          color: palette.fg,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          color: isHighContrast ? palette.accentFg : palette.fg,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(palette.radiusControl),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: palette.surfaceOverlay,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          color: palette.fg,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(palette.radiusPanel),
          side: BorderSide(
            color: palette.borderStrong,
            width: controlBorderWidth,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.surfaceOverlay,
        contentTextStyle: TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          color: palette.fg,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(palette.radiusInput),
          side: BorderSide(
            color: palette.borderStrong,
            width: controlBorderWidth,
          ),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surfaceOverlay,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: CaskadeTokens.fontDisplay,
          color: palette.fg,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
        contentTextStyle: TextStyle(
          fontFamily: CaskadeTokens.fontSans,
          color: palette.fgMuted,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(palette.radiusPanel),
          side: BorderSide(
            color: palette.borderStrong,
            width: controlBorderWidth,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surfaceOverlay,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: isHighContrast ? palette.fgMuted : palette.fgSubtle,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(palette.radiusPanel),
          ),
          side: isHighContrast
              ? BorderSide(color: palette.borderStrong, width: 1.5)
              : BorderSide.none,
        ),
      ),
    );
  }
}
