import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// Minimum WCAG 2.1 contrast ratio required for non-text accents against
/// theme surfaces (`surfaceBase` and `surfaceRaisedSolid`), matching
/// `caskade-ui-theme`.
const double kCaskadeMinAccentContrast = 3.0;

/// Minimum WCAG 2.1 contrast ratio required for accents against all surfaces
/// when OS High Contrast (`MediaQuery.highContrastOf`) is active.
const double kCaskadeHighContrastMinAccentContrast = 4.5;

/// Minimum WCAG 2.1 contrast ratio required for text labels drawn on top of
/// an accent fill.
const double kCaskadeMinAccentFgContrast = 4.5;

/// Built-in Caskade themes ported from the desktop `@caskade/tokens` presets.
enum CaskadeThemePreset {
  nexus(
    id: 'caskade.default',
    label: 'Nexus',
    description:
        'Indigo and cyan accents, glass panels, HUD frames, and a faint grid.',
    brightness: Brightness.dark,
  ),
  cobalt(
    id: 'caskade.cobalt',
    label: 'Cobalt',
    description:
        'Deep cobalt and clean white with pill controls and soft rounded panels.',
    brightness: Brightness.dark,
  ),
  emerald(
    id: 'caskade.emerald',
    label: 'Emerald',
    description:
        'Near-black and vivid emerald with crisp square tiles and bold accents.',
    brightness: Brightness.dark,
  ),
  engage(
    id: 'caskade.engage',
    label: 'Engage',
    description:
        'Bright white and pale grey with playful red and teal accents.',
    brightness: Brightness.light,
  );

  const CaskadeThemePreset({
    required this.id,
    required this.label,
    required this.description,
    required this.brightness,
  });

  final String id;
  final String label;
  final String description;
  final Brightness brightness;

  bool get isLight => brightness == Brightness.light;
}

/// Interface spacing density mirroring desktop Caskade's Appearance settings.
enum CaskadeDensity {
  comfortable(label: 'Comfortable', scale: 1.0),
  compact(label: 'Compact', scale: 0.85);

  const CaskadeDensity({required this.label, required this.scale});

  final String label;
  final double scale;
}

/// A curated accent colour option presented in the Appearance sheet.
@immutable
class CaskadeAccentSwatch {
  const CaskadeAccentSwatch({required this.label, required this.color});

  final String label;
  final Color color;
}

/// Result of validating and deriving accent tones against a theme's surfaces.
@immutable
class CaskadeAccentResult {
  const CaskadeAccentResult({
    required this.accent,
    required this.accentStrong,
    required this.accentFg,
    required this.glow,
    required this.wasAdjusted,
    required this.contrastOnBase,
    required this.contrastOnRaised,
  });

  final Color accent;
  final Color accentStrong;
  final Color accentFg;
  final Color glow;
  final bool wasAdjusted;
  final double contrastOnBase;
  final double contrastOnRaised;

  double get minContrast => math.min(contrastOnBase, contrastOnRaised);
}

/// Design tokens ported directly from `@caskade/tokens` (`--cs-*` Nexus look).
///
/// Static constants preserve Nexus defaults for backwards compatibility and
/// typography/motion definitions. Theme-aware widgets should read active
/// colours, radii, density, and effects from [CaskadePalette.of].
abstract final class CaskadeTokens {
  // Primitive palette
  static const Color indigo = Color(0xFF5B5FF7);
  static const Color violet = Color(0xFF7A6CFF);
  static const Color cyan = Color(0xFF38D9F5);
  static const Color white = Color(0xFFFFFFFF);
  static const Color nearBlack = Color(0xFF0B0E1A);
  static const Color pureBlack = Color(0xFF000000);
  static const Color green = Color(0xFF22C55E);
  static const Color orange = Color(0xFFF97316);
  static const Color purple = Color(0xFF7C5CFF);
  static const Color slate = Color(0xFF64748B);
  static const Color amber = Color(0xFFF5A524);
  static const Color red = Color(0xFFF0475B);

  // Curated custom accent swatches, each meeting >= 3:1 contrast against both
  // dark themes (Nexus, Cobalt, Emerald) and the light Engage theme.
  static const List<CaskadeAccentSwatch> accentSwatches = <CaskadeAccentSwatch>[
    CaskadeAccentSwatch(label: 'Indigo', color: Color(0xFF5B5FF7)),
    CaskadeAccentSwatch(label: 'Cyan', color: Color(0xFF0891B2)),
    CaskadeAccentSwatch(label: 'Emerald', color: Color(0xFF169650)),
    CaskadeAccentSwatch(label: 'Crimson', color: Color(0xFFD42C38)),
    CaskadeAccentSwatch(label: 'Amber', color: Color(0xFFB4690E)),
    CaskadeAccentSwatch(label: 'Violet', color: Color(0xFF7C5CFF)),
    CaskadeAccentSwatch(label: 'Rose', color: Color(0xFFDB2777)),
    CaskadeAccentSwatch(label: 'Teal', color: Color(0xFF0D9488)),
  ];

  // Semantic surfaces (Nexus defaults)
  static const Color surfaceBase = Color(0xFF060914);
  static const Color surfaceRaised = Color(0xD90D1224);
  static const Color surfaceRaisedSolid = Color(0xFF0D1224);
  static const Color surfaceOverlay = Color(0xFF131A31);
  static const Color surfaceHover = Color(0xFF18203F);

  // Borders (Nexus defaults)
  static const Color border = Color(0x178EA2FF);
  static const Color borderStrong = Color(0x338EA2FF);

  // Foreground text (Nexus defaults)
  static const Color fg = Color(0xFFEEF0FB);
  static const Color fgMuted = Color(0xFFA3A9C4);
  static const Color fgSubtle = Color(0xFF6A7194);

  // Accent (Nexus defaults)
  static const Color accent = indigo;
  static const Color accentStrong = violet;
  static const Color accentAlt = cyan;
  static const Color accentFg = white;
  static const Color glow = Color(0x806F66FF);

  // Status colours (always paired with an icon and label)
  static const Color statusInstalled = green;
  static const Color statusAvailable = orange;
  static const Color statusEmulated = purple;
  static const Color statusMissing = slate;
  static const Color warning = amber;
  static const Color danger = red;

  // Radii (Nexus defaults)
  static const double radiusCard = 8;
  static const double radiusControl = 8;
  static const double radiusPanel = 14;
  static const double chamfer = 10;
  static const double gridSize = 48;

  // Typography families (bundled self-hosted fonts; zero web-font fetches)
  static const String fontDisplay = 'Oxanium';
  static const String fontSans = 'Inter';
  static const String fontMono = 'JetBrainsMono';

  // Motion
  static const Duration motionFast = Duration(milliseconds: 140);
  static const Duration motionBase = Duration(milliseconds: 240);
  static const Duration motionSlow = Duration(milliseconds: 520);
  static const Curve easeOut = Cubic(0.2, 0.8, 0.2, 1.0);
}

/// Active theme token palette attached to [ThemeData] as a [ThemeExtension].
///
/// Widgets read [CaskadePalette.of] so switching between Nexus, Cobalt,
/// Emerald, and Engage (or customising accent, density, and reduced effects)
/// updates every surface, border, badge, and HUD panel with zero raw colour
/// leaks.
@immutable
class CaskadePalette extends ThemeExtension<CaskadePalette> {
  const CaskadePalette({
    required this.preset,
    required this.brightness,
    required this.surfaceBase,
    required this.surfaceRaised,
    required this.surfaceRaisedSolid,
    required this.surfaceOverlay,
    required this.surfaceHover,
    required this.border,
    required this.borderStrong,
    required this.fg,
    required this.fgMuted,
    required this.fgSubtle,
    required this.accent,
    required this.accentStrong,
    required this.accentAlt,
    required this.accentFg,
    required this.glow,
    required this.statusInstalled,
    required this.statusAvailable,
    required this.statusEmulated,
    required this.statusMissing,
    required this.warning,
    required this.danger,
    required this.radiusCard,
    required this.radiusControl,
    required this.radiusPanel,
    required this.showHudGrid,
    required this.showHudCorners,
    required this.glowStrength,
    this.isCompact = false,
    this.reduceEffects = false,
    this.isHighContrast = false,
  });

  /// Default Nexus dark sci-fi palette (`themes/default`).
  static const CaskadePalette nexus = CaskadePalette(
    preset: CaskadeThemePreset.nexus,
    brightness: Brightness.dark,
    surfaceBase: CaskadeTokens.surfaceBase,
    surfaceRaised: CaskadeTokens.surfaceRaised,
    surfaceRaisedSolid: CaskadeTokens.surfaceRaisedSolid,
    surfaceOverlay: CaskadeTokens.surfaceOverlay,
    surfaceHover: CaskadeTokens.surfaceHover,
    border: CaskadeTokens.border,
    borderStrong: CaskadeTokens.borderStrong,
    fg: CaskadeTokens.fg,
    fgMuted: CaskadeTokens.fgMuted,
    fgSubtle: CaskadeTokens.fgSubtle,
    accent: CaskadeTokens.accent,
    accentStrong: CaskadeTokens.accentStrong,
    accentAlt: CaskadeTokens.accentAlt,
    accentFg: CaskadeTokens.accentFg,
    glow: CaskadeTokens.glow,
    statusInstalled: CaskadeTokens.statusInstalled,
    statusAvailable: CaskadeTokens.statusAvailable,
    statusEmulated: CaskadeTokens.statusEmulated,
    statusMissing: CaskadeTokens.statusMissing,
    warning: CaskadeTokens.warning,
    danger: CaskadeTokens.danger,
    radiusCard: CaskadeTokens.radiusCard,
    radiusControl: CaskadeTokens.radiusControl,
    radiusPanel: CaskadeTokens.radiusPanel,
    showHudGrid: true,
    showHudCorners: true,
    glowStrength: 1.0,
  );

  /// Deep cobalt and clean white palette (`themes/cobalt/tokens.json`).
  ///
  /// The accent (`#2F66EF`) sits one OKLCH lightness step above `#2A5FE8` so
  /// it meets >= 3:1 contrast against both `surfaceBase` (`#081433`, 3.68:1)
  /// and `surfaceRaisedSolid` (`#0F2152`, 3.14:1) while preserving white
  /// foreground contrast at 4.92:1.
  static const CaskadePalette cobalt = CaskadePalette(
    preset: CaskadeThemePreset.cobalt,
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF081433),
    surfaceRaised: Color(0xE60F2152),
    surfaceRaisedSolid: Color(0xFF0F2152),
    surfaceOverlay: Color(0xFF132A63),
    surfaceHover: Color(0xFF1A3678),
    border: Color(0x1F9FC0FF),
    borderStrong: Color(0x479FC0FF),
    fg: Color(0xFFF4F7FF),
    fgMuted: Color(0xFFC3D0EE),
    fgSubtle: Color(0xFF9DB0DA),
    accent: Color(0xFF2F66EF),
    accentStrong: Color(0xFF1D49C0),
    accentAlt: Color(0xFF8AB8FF),
    accentFg: Color(0xFFFFFFFF),
    glow: Color(0x665A8CFF),
    statusInstalled: Color(0xFF41D394),
    statusAvailable: Color(0xFFFFAD5C),
    statusEmulated: Color(0xFFAD97FF),
    statusMissing: Color(0xFF8A9CC4),
    warning: Color(0xFFFFC04D),
    danger: Color(0xFFFF6B78),
    radiusCard: 14,
    radiusControl: 999,
    radiusPanel: 20,
    showHudGrid: false,
    showHudCorners: false,
    glowStrength: 0.7,
  );

  /// Near-black and vivid emerald palette (`themes/emerald/tokens.json`).
  static const CaskadePalette emerald = CaskadePalette(
    preset: CaskadeThemePreset.emerald,
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF0B0D0C),
    surfaceRaised: Color(0xE6141816),
    surfaceRaisedSolid: Color(0xFF141816),
    surfaceOverlay: Color(0xFF1A1F1C),
    surfaceHover: Color(0xFF232A26),
    border: Color(0x1AC8FFD9),
    borderStrong: Color(0x38C8FFD9),
    fg: Color(0xFFF1F5F2),
    fgMuted: Color(0xFFB6C1BA),
    fgSubtle: Color(0xFF909D95),
    accent: Color(0xFF19B85F),
    accentStrong: Color(0xFF12924A),
    accentAlt: Color(0xFF7CF2A7),
    accentFg: Color(0xFF03140A),
    glow: Color(0x592FE07A),
    statusInstalled: Color(0xFF3FD67F),
    statusAvailable: Color(0xFFFFAB4A),
    statusEmulated: Color(0xFFB29BFF),
    statusMissing: Color(0xFF8C9890),
    warning: Color(0xFFF5C04A),
    danger: Color(0xFFFF6670),
    radiusCard: 2,
    radiusControl: 2,
    radiusPanel: 4,
    showHudGrid: false,
    showHudCorners: false,
    glowStrength: 0.6,
  );

  /// Light white and pale grey palette with red & teal (`themes/engage/tokens.json`).
  static const CaskadePalette engage = CaskadePalette(
    preset: CaskadeThemePreset.engage,
    brightness: Brightness.light,
    surfaceBase: Color(0xFFEEF0F3),
    surfaceRaised: Color(0xFFFFFFFF),
    surfaceRaisedSolid: Color(0xFFFFFFFF),
    surfaceOverlay: Color(0xFFFFFFFF),
    surfaceHover: Color(0xFFE2E5EA),
    border: Color(0x291C2026),
    borderStrong: Color(0x901C2026),
    fg: Color(0xFF16181D),
    fgMuted: Color(0xFF434956),
    fgSubtle: Color(0xFF565D6B),
    accent: Color(0xFFD42C38),
    accentStrong: Color(0xFFAD1F2A),
    accentAlt: Color(0xFF0A8A99),
    accentFg: Color(0xFFFFFFFF),
    glow: Color(0x00000000),
    statusInstalled: Color(0xFF18703D),
    statusAvailable: Color(0xFF9A4F00),
    statusEmulated: Color(0xFF5F45B8),
    statusMissing: Color(0xFF575E6A),
    warning: Color(0xFF7D5200),
    danger: Color(0xFFB9202B),
    radiusCard: 16,
    radiusControl: 999,
    radiusPanel: 20,
    showHudGrid: false,
    showHudCorners: false,
    glowStrength: 0.0,
  );

  /// High-contrast Nexus dark palette (`MediaQuery.highContrastOf == true`).
  ///
  /// Uses 100% opaque surfaces and borders, zero decorative washes, WCAG AAA
  /// primary text (>= 7:1), and >= 4.5:1 muted/subtle text, accents, and
  /// status colours against every surface.
  static const CaskadePalette nexusHighContrast = CaskadePalette(
    preset: CaskadeThemePreset.nexus,
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF000000),
    surfaceRaised: Color(0xFF0A0E1C),
    surfaceRaisedSolid: Color(0xFF0A0E1C),
    surfaceOverlay: Color(0xFF12182E),
    surfaceHover: Color(0xFF1C2545),
    border: Color(0xFF7B8EC8),
    borderStrong: Color(0xFFC2CFFF),
    fg: Color(0xFFFFFFFF),
    fgMuted: Color(0xFFDCE2FA),
    fgSubtle: Color(0xFFB4BFE3),
    accent: Color(0xFF8C92FF),
    accentStrong: Color(0xFFA6A8FF),
    accentAlt: Color(0xFF5CE6FF),
    accentFg: Color(0xFF000000),
    glow: Color(0x00000000),
    statusInstalled: Color(0xFF4EE887),
    statusAvailable: Color(0xFFFFA24D),
    statusEmulated: Color(0xFFB8A3FF),
    statusMissing: Color(0xFFB0BDD4),
    warning: Color(0xFFFFC44D),
    danger: Color(0xFFFF7A88),
    radiusCard: CaskadeTokens.radiusCard,
    radiusControl: CaskadeTokens.radiusControl,
    radiusPanel: CaskadeTokens.radiusPanel,
    showHudGrid: false,
    showHudCorners: false,
    glowStrength: 0.0,
    isHighContrast: true,
  );

  /// High-contrast Cobalt dark palette (`MediaQuery.highContrastOf == true`).
  static const CaskadePalette cobaltHighContrast = CaskadePalette(
    preset: CaskadeThemePreset.cobalt,
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF020818),
    surfaceRaised: Color(0xFF081433),
    surfaceRaisedSolid: Color(0xFF081433),
    surfaceOverlay: Color(0xFF0F204D),
    surfaceHover: Color(0xFF19306B),
    border: Color(0xFF7FA6E8),
    borderStrong: Color(0xFFD0E2FF),
    fg: Color(0xFFFFFFFF),
    fgMuted: Color(0xFFDCE8FF),
    fgSubtle: Color(0xFFB4CCF7),
    accent: Color(0xFF7AA8FF),
    accentStrong: Color(0xFF9BBFFF),
    accentAlt: Color(0xFF72E2FF),
    accentFg: Color(0xFF000000),
    glow: Color(0x00000000),
    statusInstalled: Color(0xFF5CE8A8),
    statusAvailable: Color(0xFFFFB35C),
    statusEmulated: Color(0xFFC2B0FF),
    statusMissing: Color(0xFFB4C4E6),
    warning: Color(0xFFFFCC5C),
    danger: Color(0xFFFF8590),
    radiusCard: 14,
    radiusControl: 999,
    radiusPanel: 20,
    showHudGrid: false,
    showHudCorners: false,
    glowStrength: 0.0,
    isHighContrast: true,
  );

  /// High-contrast Emerald dark palette (`MediaQuery.highContrastOf == true`).
  static const CaskadePalette emeraldHighContrast = CaskadePalette(
    preset: CaskadeThemePreset.emerald,
    brightness: Brightness.dark,
    surfaceBase: Color(0xFF000000),
    surfaceRaised: Color(0xFF0B110E),
    surfaceRaisedSolid: Color(0xFF0B110E),
    surfaceOverlay: Color(0xFF131D18),
    surfaceHover: Color(0xFF1D2C24),
    border: Color(0xFF66B884),
    borderStrong: Color(0xFFB8FFD0),
    fg: Color(0xFFFFFFFF),
    fgMuted: Color(0xFFD8F0E0),
    fgSubtle: Color(0xFFA8C9B5),
    accent: Color(0xFF3BE07E),
    accentStrong: Color(0xFF66EC9B),
    accentAlt: Color(0xFF88F7B4),
    accentFg: Color(0xFF000000),
    glow: Color(0x00000000),
    statusInstalled: Color(0xFF52E890),
    statusAvailable: Color(0xFFFFB057),
    statusEmulated: Color(0xFFBFA8FF),
    statusMissing: Color(0xFFAEC2B6),
    warning: Color(0xFFFFC952),
    danger: Color(0xFFFF7A85),
    radiusCard: 2,
    radiusControl: 2,
    radiusPanel: 4,
    showHudGrid: false,
    showHudCorners: false,
    glowStrength: 0.0,
    isHighContrast: true,
  );

  /// High-contrast Engage light palette (`MediaQuery.highContrastOf == true`).
  static const CaskadePalette engageHighContrast = CaskadePalette(
    preset: CaskadeThemePreset.engage,
    brightness: Brightness.light,
    surfaceBase: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFFFFFFF),
    surfaceRaisedSolid: Color(0xFFFFFFFF),
    surfaceOverlay: Color(0xFFF3F5F8),
    surfaceHover: Color(0xFFE4E8EF),
    border: Color(0xFF4A5160),
    borderStrong: Color(0xFF111318),
    fg: Color(0xFF000000),
    fgMuted: Color(0xFF1F242D),
    fgSubtle: Color(0xFF343A46),
    accent: Color(0xFFAD1220),
    accentStrong: Color(0xFF870B16),
    accentAlt: Color(0xFF00616E),
    accentFg: Color(0xFFFFFFFF),
    glow: Color(0x00000000),
    statusInstalled: Color(0xFF0E5C2E),
    statusAvailable: Color(0xFF7A3D00),
    statusEmulated: Color(0xFF4B2FA3),
    statusMissing: Color(0xFF3D434F),
    warning: Color(0xFF6B4300),
    danger: Color(0xFF9E111D),
    radiusCard: 16,
    radiusControl: 999,
    radiusPanel: 20,
    showHudGrid: false,
    showHudCorners: false,
    glowStrength: 0.0,
    isHighContrast: true,
  );

  final CaskadeThemePreset preset;
  final Brightness brightness;
  final Color surfaceBase;
  final Color surfaceRaised;
  final Color surfaceRaisedSolid;
  final Color surfaceOverlay;
  final Color surfaceHover;
  final Color border;
  final Color borderStrong;
  final Color fg;
  final Color fgMuted;
  final Color fgSubtle;
  final Color accent;
  final Color accentStrong;
  final Color accentAlt;
  final Color accentFg;
  final Color glow;
  final Color statusInstalled;
  final Color statusAvailable;
  final Color statusEmulated;
  final Color statusMissing;
  final Color warning;
  final Color danger;
  final double radiusCard;
  final double radiusControl;
  final double radiusPanel;
  final bool showHudGrid;
  final bool showHudCorners;
  final double glowStrength;
  final bool isCompact;
  final bool reduceEffects;
  final bool isHighContrast;

  bool get isDark => brightness == Brightness.dark;
  bool get isLight => brightness == Brightness.light;

  CaskadeDensity get density =>
      isCompact ? CaskadeDensity.compact : CaskadeDensity.comfortable;

  double get densityScale => density.scale;

  VisualDensity get visualDensity =>
      isCompact ? VisualDensity.compact : VisualDensity.standard;

  /// Clamped control radius for inputs and square buttons where full pill
  /// arcs would distort multiline fields.
  double get radiusInput => radiusControl.clamp(0.0, 14.0);

  /// Compact-aware spacing helpers.
  double get cardPadding => isCompact ? 9.0 : 12.0;
  double get panelPadding => isCompact ? 12.0 : 16.0;
  double get sectionSpacing => isCompact ? 12.0 : 16.0;
  double get listItemSpacing => isCompact ? 8.0 : 10.0;

  EdgeInsets get screenPadding => isCompact
      ? const EdgeInsets.fromLTRB(12, 6, 12, 20)
      : const EdgeInsets.fromLTRB(16, 8, 16, 28);

  bool get effectiveShowHudGrid =>
      showHudGrid && !reduceEffects && !isHighContrast;
  bool get effectiveShowHudCorners =>
      showHudCorners && !reduceEffects && !isHighContrast;
  double get effectiveGlowStrength =>
      (reduceEffects || isHighContrast) ? 0.0 : glowStrength;

  /// Returns the base palette for [preset] before customisation overrides.
  ///
  /// When [highContrast] is `true`, returns the high-contrast variant with
  /// opaque surfaces/borders, zero translucent washes, and elevated WCAG
  /// contrast across every foreground, accent, and status token.
  static CaskadePalette forPreset(
    CaskadeThemePreset preset, {
    bool highContrast = false,
  }) {
    if (highContrast) {
      return switch (preset) {
        CaskadeThemePreset.nexus => nexusHighContrast,
        CaskadeThemePreset.cobalt => cobaltHighContrast,
        CaskadeThemePreset.emerald => emeraldHighContrast,
        CaskadeThemePreset.engage => engageHighContrast,
      };
    }
    return switch (preset) {
      CaskadeThemePreset.nexus => nexus,
      CaskadeThemePreset.cobalt => cobalt,
      CaskadeThemePreset.emerald => emerald,
      CaskadeThemePreset.engage => engage,
    };
  }

  /// Resolves a [CaskadePalette] with optional custom accent (enforcing >= 3:1
  /// contrast, or >= 4.5:1 when [highContrast] is enabled), density,
  /// reduced-effects, and high-contrast overrides.
  static CaskadePalette resolve({
    CaskadeThemePreset preset = CaskadeThemePreset.nexus,
    Color? customAccent,
    CaskadeDensity density = CaskadeDensity.comfortable,
    bool reduceEffects = false,
    bool highContrast = false,
  }) {
    final base = forPreset(preset, highContrast: highContrast);
    final isCompact = density == CaskadeDensity.compact;
    if (customAccent == null) {
      return base.copyWith(isCompact: isCompact, reduceEffects: reduceEffects);
    }
    final derived = ensureAccessibleAccent(customAccent, base);
    return base.copyWith(
      accent: derived.accent,
      accentStrong: derived.accentStrong,
      accentFg: derived.accentFg,
      glow: (reduceEffects || highContrast) ? Colors.transparent : derived.glow,
      isCompact: isCompact,
      reduceEffects: reduceEffects,
    );
  }

  /// Returns a high-contrast counterpart preserving this palette's preset,
  /// compact density, reduced-effects preference, and any custom accent.
  CaskadePalette toHighContrast() {
    if (isHighContrast) return this;
    final defaultBase = forPreset(preset);
    final customAccent = accent == defaultBase.accent ? null : accent;
    return resolve(
      preset: preset,
      customAccent: customAccent,
      density: density,
      reduceEffects: reduceEffects,
      highContrast: true,
    );
  }

  /// Reads the active [CaskadePalette] from [context], falling back gracefully
  /// to [CaskadePalette.nexus] when rendered outside [CaskadeTheme] in tests
  /// and automatically upgrading to high-contrast tokens when OS high contrast
  /// (`MediaQuery.highContrastOf`) is active.
  static CaskadePalette of(BuildContext context) {
    final palette = Theme.of(context).extension<CaskadePalette>() ?? nexus;
    if (!palette.isHighContrast &&
        (MediaQuery.maybeHighContrastOf(context) ?? false)) {
      return palette.toHighContrast();
    }
    return palette;
  }

  /// Returns `true` when motion and decorative effects should be disabled via
  /// either the in-app Reduced effects toggle or OS Reduce Motion
  /// (`MediaQuery.disableAnimationsOf`).
  static bool shouldDisableAnimations(BuildContext context) {
    return of(context).reduceEffects ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
  }

  /// Returns [Duration.zero] when animations are disabled for [context], or
  /// [normal] otherwise.
  static Duration motionDuration(BuildContext context, Duration normal) {
    return shouldDisableAnimations(context) ? Duration.zero : normal;
  }

  @override
  CaskadePalette copyWith({
    CaskadeThemePreset? preset,
    Brightness? brightness,
    Color? surfaceBase,
    Color? surfaceRaised,
    Color? surfaceRaisedSolid,
    Color? surfaceOverlay,
    Color? surfaceHover,
    Color? border,
    Color? borderStrong,
    Color? fg,
    Color? fgMuted,
    Color? fgSubtle,
    Color? accent,
    Color? accentStrong,
    Color? accentAlt,
    Color? accentFg,
    Color? glow,
    Color? statusInstalled,
    Color? statusAvailable,
    Color? statusEmulated,
    Color? statusMissing,
    Color? warning,
    Color? danger,
    double? radiusCard,
    double? radiusControl,
    double? radiusPanel,
    bool? showHudGrid,
    bool? showHudCorners,
    double? glowStrength,
    bool? isCompact,
    bool? reduceEffects,
    bool? isHighContrast,
  }) {
    return CaskadePalette(
      preset: preset ?? this.preset,
      brightness: brightness ?? this.brightness,
      surfaceBase: surfaceBase ?? this.surfaceBase,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      surfaceRaisedSolid: surfaceRaisedSolid ?? this.surfaceRaisedSolid,
      surfaceOverlay: surfaceOverlay ?? this.surfaceOverlay,
      surfaceHover: surfaceHover ?? this.surfaceHover,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      fg: fg ?? this.fg,
      fgMuted: fgMuted ?? this.fgMuted,
      fgSubtle: fgSubtle ?? this.fgSubtle,
      accent: accent ?? this.accent,
      accentStrong: accentStrong ?? this.accentStrong,
      accentAlt: accentAlt ?? this.accentAlt,
      accentFg: accentFg ?? this.accentFg,
      glow: glow ?? this.glow,
      statusInstalled: statusInstalled ?? this.statusInstalled,
      statusAvailable: statusAvailable ?? this.statusAvailable,
      statusEmulated: statusEmulated ?? this.statusEmulated,
      statusMissing: statusMissing ?? this.statusMissing,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      radiusCard: radiusCard ?? this.radiusCard,
      radiusControl: radiusControl ?? this.radiusControl,
      radiusPanel: radiusPanel ?? this.radiusPanel,
      showHudGrid: showHudGrid ?? this.showHudGrid,
      showHudCorners: showHudCorners ?? this.showHudCorners,
      glowStrength: glowStrength ?? this.glowStrength,
      isCompact: isCompact ?? this.isCompact,
      reduceEffects: reduceEffects ?? this.reduceEffects,
      isHighContrast: isHighContrast ?? this.isHighContrast,
    );
  }

  @override
  CaskadePalette lerp(ThemeExtension<CaskadePalette>? other, double t) {
    if (other is! CaskadePalette) return this;
    return CaskadePalette(
      preset: t < 0.5 ? preset : other.preset,
      brightness: t < 0.5 ? brightness : other.brightness,
      surfaceBase: Color.lerp(surfaceBase, other.surfaceBase, t) ?? surfaceBase,
      surfaceRaised:
          Color.lerp(surfaceRaised, other.surfaceRaised, t) ?? surfaceRaised,
      surfaceRaisedSolid:
          Color.lerp(surfaceRaisedSolid, other.surfaceRaisedSolid, t) ??
          surfaceRaisedSolid,
      surfaceOverlay:
          Color.lerp(surfaceOverlay, other.surfaceOverlay, t) ?? surfaceOverlay,
      surfaceHover:
          Color.lerp(surfaceHover, other.surfaceHover, t) ?? surfaceHover,
      border: Color.lerp(border, other.border, t) ?? border,
      borderStrong:
          Color.lerp(borderStrong, other.borderStrong, t) ?? borderStrong,
      fg: Color.lerp(fg, other.fg, t) ?? fg,
      fgMuted: Color.lerp(fgMuted, other.fgMuted, t) ?? fgMuted,
      fgSubtle: Color.lerp(fgSubtle, other.fgSubtle, t) ?? fgSubtle,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentStrong:
          Color.lerp(accentStrong, other.accentStrong, t) ?? accentStrong,
      accentAlt: Color.lerp(accentAlt, other.accentAlt, t) ?? accentAlt,
      accentFg: Color.lerp(accentFg, other.accentFg, t) ?? accentFg,
      glow: Color.lerp(glow, other.glow, t) ?? glow,
      statusInstalled:
          Color.lerp(statusInstalled, other.statusInstalled, t) ??
          statusInstalled,
      statusAvailable:
          Color.lerp(statusAvailable, other.statusAvailable, t) ??
          statusAvailable,
      statusEmulated:
          Color.lerp(statusEmulated, other.statusEmulated, t) ?? statusEmulated,
      statusMissing:
          Color.lerp(statusMissing, other.statusMissing, t) ?? statusMissing,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      danger: Color.lerp(danger, other.danger, t) ?? danger,
      radiusCard: lerpDouble(radiusCard, other.radiusCard, t) ?? radiusCard,
      radiusControl:
          lerpDouble(radiusControl, other.radiusControl, t) ?? radiusControl,
      radiusPanel: lerpDouble(radiusPanel, other.radiusPanel, t) ?? radiusPanel,
      showHudGrid: t < 0.5 ? showHudGrid : other.showHudGrid,
      showHudCorners: t < 0.5 ? showHudCorners : other.showHudCorners,
      glowStrength:
          lerpDouble(glowStrength, other.glowStrength, t) ?? glowStrength,
      isCompact: t < 0.5 ? isCompact : other.isCompact,
      reduceEffects: t < 0.5 ? reduceEffects : other.reduceEffects,
      isHighContrast: t < 0.5 ? isHighContrast : other.isHighContrast,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is CaskadePalette &&
            preset == other.preset &&
            brightness == other.brightness &&
            surfaceBase == other.surfaceBase &&
            surfaceRaised == other.surfaceRaised &&
            surfaceRaisedSolid == other.surfaceRaisedSolid &&
            surfaceOverlay == other.surfaceOverlay &&
            surfaceHover == other.surfaceHover &&
            border == other.border &&
            borderStrong == other.borderStrong &&
            fg == other.fg &&
            fgMuted == other.fgMuted &&
            fgSubtle == other.fgSubtle &&
            accent == other.accent &&
            accentStrong == other.accentStrong &&
            accentAlt == other.accentAlt &&
            accentFg == other.accentFg &&
            glow == other.glow &&
            statusInstalled == other.statusInstalled &&
            statusAvailable == other.statusAvailable &&
            statusEmulated == other.statusEmulated &&
            statusMissing == other.statusMissing &&
            warning == other.warning &&
            danger == other.danger &&
            radiusCard == other.radiusCard &&
            radiusControl == other.radiusControl &&
            radiusPanel == other.radiusPanel &&
            showHudGrid == other.showHudGrid &&
            showHudCorners == other.showHudCorners &&
            glowStrength == other.glowStrength &&
            isCompact == other.isCompact &&
            reduceEffects == other.reduceEffects &&
            isHighContrast == other.isHighContrast);
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
    preset,
    brightness,
    surfaceBase,
    surfaceRaised,
    surfaceRaisedSolid,
    surfaceOverlay,
    surfaceHover,
    border,
    borderStrong,
    fg,
    fgMuted,
    fgSubtle,
    accent,
    accentStrong,
    accentAlt,
    accentFg,
    glow,
    statusInstalled,
    statusAvailable,
    statusEmulated,
    statusMissing,
    warning,
    danger,
    radiusCard,
    radiusControl,
    radiusPanel,
    showHudGrid,
    showHudCorners,
    glowStrength,
    isCompact,
    reduceEffects,
    isHighContrast,
  ]);
}

/// Composites a translucent [foreground] over an opaque [background].
Color compositeOver(Color foreground, Color background) {
  final a = foreground.a;
  if (a >= 1.0) return foreground;
  final inv = 1.0 - a;
  return Color.from(
    alpha: 1.0,
    red: (foreground.r * a + background.r * inv).clamp(0.0, 1.0),
    green: (foreground.g * a + background.g * inv).clamp(0.0, 1.0),
    blue: (foreground.b * a + background.b * inv).clamp(0.0, 1.0),
  );
}

double _srgbToLinear(double channel) {
  if (channel <= 0.04045) {
    return channel / 12.92;
  }
  return math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
}

double _linearToSrgb(double channel) {
  if (channel <= 0.0031308) {
    return (12.92 * channel).clamp(0.0, 1.0);
  }
  return (1.055 * math.pow(math.max(0.0, channel), 1.0 / 2.4) - 0.055).clamp(
    0.0,
    1.0,
  );
}

double _cbrt(double value) {
  if (value == 0.0) return 0.0;
  final magnitude = math.pow(value.abs(), 1.0 / 3.0).toDouble();
  return value < 0 ? -magnitude : magnitude;
}

/// WCAG 2.1 relative luminance for an sRGB [color] (`0.0` black .. `1.0` white).
double relativeLuminance(Color color) {
  return 0.2126 * _srgbToLinear(color.r) +
      0.7152 * _srgbToLinear(color.g) +
      0.0722 * _srgbToLinear(color.b);
}

/// WCAG 2.1 contrast ratio between [a] and [b] (`1.0` .. `21.0`).
double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  final high = math.max(la, lb);
  final low = math.min(la, lb);
  return (high + 0.05) / (low + 0.05);
}

/// Returns a crisp foreground colour (`white`, Caskade `nearBlack`, or
/// `pureBlack`) with at least 4.5:1 WCAG AA contrast against [background].
Color accessibleForegroundFor(Color background) {
  final opaque = background.withValues(alpha: 1.0);
  final whiteRatio = contrastRatio(CaskadeTokens.white, opaque);
  final nearBlackRatio = contrastRatio(CaskadeTokens.nearBlack, opaque);
  if (whiteRatio >= nearBlackRatio &&
      whiteRatio >= kCaskadeMinAccentFgContrast) {
    return CaskadeTokens.white;
  }
  if (nearBlackRatio > whiteRatio &&
      nearBlackRatio >= kCaskadeMinAccentFgContrast) {
    return CaskadeTokens.nearBlack;
  }
  final pureBlackRatio = contrastRatio(CaskadeTokens.pureBlack, opaque);
  return whiteRatio >= pureBlackRatio
      ? CaskadeTokens.white
      : CaskadeTokens.pureBlack;
}

class _Oklch {
  const _Oklch(this.l, this.c, this.h);

  final double l;
  final double c;
  final double h;
}

_Oklch _toOklch(Color color) {
  final lr = _srgbToLinear(color.r);
  final lg = _srgbToLinear(color.g);
  final lb = _srgbToLinear(color.b);
  final l = _cbrt(0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb);
  final m = _cbrt(0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb);
  final s = _cbrt(0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb);
  final bigL = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s;
  final a = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s;
  final b = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s;
  return _Oklch(bigL, math.sqrt(a * a + b * b), math.atan2(b, a));
}

Color _fromOklch(_Oklch lch) {
  final a = lch.c * math.cos(lch.h);
  final b = lch.c * math.sin(lch.h);
  final lCube = lch.l + 0.3963377774 * a + 0.2158037573 * b;
  final mCube = lch.l - 0.1055613458 * a - 0.0638541728 * b;
  final sCube = lch.l - 0.0894841775 * a - 1.291485548 * b;
  final l = lCube * lCube * lCube;
  final m = mCube * mCube * mCube;
  final s = sCube * sCube * sCube;
  return Color.from(
    alpha: 1.0,
    red: _linearToSrgb(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    green: _linearToSrgb(
      -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    ),
    blue: _linearToSrgb(-0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s),
  );
}

/// Ensures [candidate] meets >= 3.0:1 WCAG contrast (or >= 4.5:1 when
/// [CaskadePalette.isHighContrast] is enabled) against both
/// [CaskadePalette.surfaceBase] and [CaskadePalette.surfaceRaisedSolid] (plus
/// the composited raised surface and overlay surface in high-contrast mode),
/// mirroring `caskade-ui-theme`'s OKLCH lightness adjustment, and derives
/// matching `accentStrong`, `accentFg` (>= 4.5:1), and `glow` tones.
CaskadeAccentResult ensureAccessibleAccent(
  Color candidate,
  CaskadePalette palette, {
  double? minContrast,
}) {
  final targetContrast =
      minContrast ??
      (palette.isHighContrast
          ? kCaskadeHighContrastMinAccentContrast
          : kCaskadeMinAccentContrast);
  final opaqueCandidate = candidate.withValues(alpha: 1.0);
  final baseSurface = palette.surfaceBase.withValues(alpha: 1.0);
  final raisedSolid = palette.surfaceRaisedSolid.withValues(alpha: 1.0);
  final raisedComposited = compositeOver(palette.surfaceRaised, baseSurface);
  final surfaces = <Color>[
    baseSurface,
    raisedSolid,
    raisedComposited,
    if (palette.isHighContrast) palette.surfaceOverlay.withValues(alpha: 1.0),
  ];

  double worstContrast(Color color) {
    var lowest = double.infinity;
    for (final surface in surfaces) {
      final ratio = contrastRatio(color, surface);
      if (ratio < lowest) lowest = ratio;
    }
    return lowest;
  }

  final initialLch = _toOklch(opaqueCandidate);
  final darkTheme = palette.isDark;
  var accent = opaqueCandidate;
  var wasAdjusted = false;
  var step = 0;

  while (worstContrast(accent) < targetContrast) {
    step += 1;
    final nextL = initialLch.l + (darkTheme ? 0.02 : -0.02) * step;
    if (nextL <= 0.0 || nextL >= 1.0) {
      // Fall back to a high-contrast neutral/tinted anchor if chroma clipped.
      accent = darkTheme ? CaskadeTokens.white : CaskadeTokens.pureBlack;
      wasAdjusted = true;
      break;
    }
    accent = _fromOklch(_Oklch(nextL, initialLch.c, initialLch.h));
    wasAdjusted = true;
  }

  final tone = _toOklch(accent);
  final strong = _fromOklch(
    _Oklch(
      (tone.l + (darkTheme ? 0.06 : -0.06)).clamp(0.05, 0.95),
      tone.c,
      tone.h + 0.12,
    ),
  );
  final accentFg = accessibleForegroundFor(accent);
  final glowBase = _fromOklch(
    _Oklch((tone.l + 0.04).clamp(0.0, 0.95), tone.c, tone.h),
  );
  final glow = palette.effectiveGlowStrength <= 0.0
      ? Colors.transparent
      : glowBase.withValues(
          alpha: (0.5 * palette.effectiveGlowStrength).clamp(0.0, 1.0),
        );

  return CaskadeAccentResult(
    accent: accent,
    accentStrong: strong,
    accentFg: accentFg,
    glow: glow,
    wasAdjusted: wasAdjusted,
    contrastOnBase: contrastRatio(accent, baseSurface),
    contrastOnRaised: math.min(
      contrastRatio(accent, raisedSolid),
      contrastRatio(accent, raisedComposited),
    ),
  );
}
