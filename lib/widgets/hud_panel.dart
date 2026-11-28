import 'package:material_ui/material_ui.dart';

import '../theme/caskade_tokens.dart';

/// Raised surface container with Caskade's theme-aware hairline border and
/// optional HUD corner brackets.
///
/// Uses a [Material] surface so child [ListTile]s and [InkWell]s render ink
/// splashes properly on top of the panel background. Respects both theme
/// preset tokens (e.g. Cobalt, Emerald, and Engage hide HUD corners) and the
/// user's reduced-effects / compact-density preferences.
class HudPanel extends StatelessWidget {
  const HudPanel({
    required this.child,
    this.padding,
    this.highlighted = false,
    this.showCorners = false,
    super.key,
  });

  /// Key attached to the HUD corner bracket [CustomPaint] when drawn.
  static const Key cornersKey = ValueKey<String>('hud-panel-corners');

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool highlighted;
  final bool showCorners;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final disableEffects =
        palette.reduceEffects ||
        palette.isHighContrast ||
        MediaQuery.disableAnimationsOf(context);
    final radius = BorderRadius.circular(palette.radiusPanel);
    final effectivePadding = padding ?? EdgeInsets.all(palette.panelPadding);
    final highlightColor = palette.isHighContrast
        ? (palette.isDark ? palette.accentAlt : palette.accent)
        : palette.accentAlt.withValues(alpha: palette.isDark ? 0.55 : 0.7);
    final borderWidth = palette.isHighContrast
        ? (highlighted ? 2.0 : 1.5)
        : 1.0;

    Widget panel = Material(
      color: palette.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: highlighted ? highlightColor : palette.borderStrong,
          width: borderWidth,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: effectivePadding, child: child),
    );

    final glowStrength = disableEffects ? 0.0 : palette.effectiveGlowStrength;
    if (highlighted && glowStrength > 0.0) {
      panel = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: palette.glow.withValues(
                alpha: (0.25 * glowStrength).clamp(0.0, 1.0),
              ),
              blurRadius: 18,
              spreadRadius: -4,
            ),
          ],
        ),
        child: panel,
      );
    }

    final drawCorners =
        showCorners && !disableEffects && palette.effectiveShowHudCorners;
    if (!drawCorners) return panel;

    return CustomPaint(
      key: cornersKey,
      foregroundPainter: _HudCornerPainter(
        color: palette.accentAlt.withValues(alpha: 0.6),
      ),
      child: panel,
    );
  }
}

class _HudCornerPainter extends CustomPainter {
  const _HudCornerPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const length = 12.0;
    const inset = 6.0;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(inset, inset + length)
        ..lineTo(inset, inset)
        ..lineTo(inset + length, inset),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - length, inset)
        ..lineTo(size.width - inset, inset)
        ..lineTo(size.width - inset, inset + length),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(inset, size.height - inset - length)
        ..lineTo(inset, size.height - inset)
        ..lineTo(inset + length, size.height - inset),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - length, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset - length),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _HudCornerPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
