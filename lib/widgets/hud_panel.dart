import 'package:material_ui/material_ui.dart';

import '../theme/caskade_tokens.dart';

/// Raised surface container with Caskade's Nexus hairline border and optional
/// subtle cyan HUD corner brackets.
///
/// Uses a [Material] surface so child [ListTile]s and [InkWell]s render ink
/// splashes properly on top of the panel background.
class HudPanel extends StatelessWidget {
  const HudPanel({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.highlighted = false,
    this.showCorners = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool highlighted;
  final bool showCorners;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(CaskadeTokens.radiusPanel);
    Widget panel = Material(
      color: CaskadeTokens.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: highlighted
              ? CaskadeTokens.accentAlt.withValues(alpha: 0.55)
              : CaskadeTokens.borderStrong,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );

    if (highlighted) {
      panel = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: CaskadeTokens.glow.withValues(alpha: 0.25),
              blurRadius: 18,
              spreadRadius: -4,
            ),
          ],
        ),
        child: panel,
      );
    }

    if (!showCorners) return panel;

    return CustomPaint(
      foregroundPainter: const _HudCornerPainter(),
      child: panel,
    );
  }
}

class _HudCornerPainter extends CustomPainter {
  const _HudCornerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const length = 12.0;
    const inset = 6.0;
    final paint = Paint()
      ..color = CaskadeTokens.accentAlt.withValues(alpha: 0.6)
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
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
