import 'package:material_ui/material_ui.dart';

import 'caskade_tokens.dart';

/// Theme-aware backdrop rendered behind the main screens.
///
/// Uses [CaskadePalette.of] so Nexus paints its faint HUD grid and nebula
/// wash, Cobalt and Emerald paint a subtle glow wash with no grid, and Engage
/// (or any theme with reduced effects / disabled animations) renders a clean
/// flat `surfaceBase`.
class NexusBackdrop extends StatelessWidget {
  const NexusBackdrop({required this.child, super.key});

  /// Key attached to the backdrop nebula/grid [CustomPaint] when drawn.
  static const Key effectsKey = ValueKey<String>('nexus-backdrop-effects');

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final disableEffects =
        palette.reduceEffects ||
        palette.isHighContrast ||
        MediaQuery.disableAnimationsOf(context);
    final showGrid = !disableEffects && palette.effectiveShowHudGrid;
    final glowStrength = disableEffects ? 0.0 : palette.effectiveGlowStrength;
    final paintEffects = showGrid || glowStrength > 0.0;

    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(child: ColoredBox(color: palette.surfaceBase)),
        if (paintEffects)
          ExcludeSemantics(
            child: IgnorePointer(
              child: CustomPaint(
                key: effectsKey,
                painter: _NexusBackdropPainter(
                  accent: palette.accent,
                  accentAlt: palette.accentAlt,
                  showGrid: showGrid,
                  glowStrength: glowStrength,
                ),
              ),
            ),
          ),
        child,
      ],
    );
  }
}

class _NexusBackdropPainter extends CustomPainter {
  const _NexusBackdropPainter({
    required this.accent,
    required this.accentAlt,
    required this.showGrid,
    required this.glowStrength,
  });

  final Color accent;
  final Color accentAlt;
  final bool showGrid;
  final double glowStrength;

  @override
  void paint(Canvas canvas, Size size) {
    if (glowStrength > 0.0) {
      // Upper-right primary accent wash.
      final primaryCenter = Offset(size.width * 0.78, size.height * 0.14);
      final primaryRadius = size.shortestSide * 0.85;
      final primaryPaint = Paint()
        ..shader =
            RadialGradient(
              colors: [
                accent.withValues(alpha: (0.18 * glowStrength).clamp(0.0, 1.0)),
                accent.withValues(alpha: 0.0),
              ],
            ).createShader(
              Rect.fromCircle(center: primaryCenter, radius: primaryRadius),
            );
      canvas.drawRect(Offset.zero & size, primaryPaint);

      // Lower-left subtle secondary accent wash.
      final secondaryCenter = Offset(size.width * 0.18, size.height * 0.82);
      final secondaryRadius = size.shortestSide * 0.7;
      final secondaryPaint = Paint()
        ..shader =
            RadialGradient(
              colors: [
                accentAlt.withValues(
                  alpha: (0.08 * glowStrength).clamp(0.0, 1.0),
                ),
                accentAlt.withValues(alpha: 0.0),
              ],
            ).createShader(
              Rect.fromCircle(center: secondaryCenter, radius: secondaryRadius),
            );
      canvas.drawRect(Offset.zero & size, secondaryPaint);
    }

    if (showGrid) {
      final gridPaint = Paint()
        ..color = accentAlt.withValues(alpha: 0.05)
        ..strokeWidth = 1;
      const step = CaskadeTokens.gridSize;
      for (double x = 0; x <= size.width; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      }
      for (double y = 0; y <= size.height; y += step) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NexusBackdropPainter oldDelegate) {
    return oldDelegate.accent != accent ||
        oldDelegate.accentAlt != accentAlt ||
        oldDelegate.showGrid != showGrid ||
        oldDelegate.glowStrength != glowStrength;
  }
}
