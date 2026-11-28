import 'package:material_ui/material_ui.dart';

/// Design tokens ported directly from `@caskade/tokens` (`--cs-*` Nexus look).
///
/// UI widgets read colours, radii, and motion timings from here rather than
/// hardcoding raw values, keeping the companion app visually aligned with the
/// desktop and console Caskade surfaces.
abstract final class CaskadeTokens {
  // Primitive palette
  static const Color indigo = Color(0xFF5B5FF7);
  static const Color violet = Color(0xFF7A6CFF);
  static const Color cyan = Color(0xFF38D9F5);
  static const Color white = Color(0xFFFFFFFF);
  static const Color green = Color(0xFF22C55E);
  static const Color orange = Color(0xFFF97316);
  static const Color purple = Color(0xFF7C5CFF);
  static const Color slate = Color(0xFF64748B);
  static const Color amber = Color(0xFFF5A524);
  static const Color red = Color(0xFFF0475B);

  // Semantic surfaces
  static const Color surfaceBase = Color(0xFF060914);
  static const Color surfaceRaised = Color(0xD90D1224);
  static const Color surfaceRaisedSolid = Color(0xFF0D1224);
  static const Color surfaceOverlay = Color(0xFF131A31);
  static const Color surfaceHover = Color(0xFF18203F);

  // Borders
  static const Color border = Color(0x178EA2FF);
  static const Color borderStrong = Color(0x338EA2FF);

  // Foreground text
  static const Color fg = Color(0xFFEEF0FB);
  static const Color fgMuted = Color(0xFFA3A9C4);
  static const Color fgSubtle = Color(0xFF6A7194);

  // Accent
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

  // Radii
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
