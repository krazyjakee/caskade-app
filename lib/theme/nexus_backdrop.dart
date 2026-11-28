import 'package:material_ui/material_ui.dart';

import 'caskade_tokens.dart';

/// Faint Nexus HUD grid and nebula wash rendered behind the main screens.
///
/// Drawn statically with cheap primitives so scrolling stays smooth and battery
/// cost stays near zero, matching Caskade's calm-by-default design rules.
class NexusBackdrop extends StatelessWidget {
  const NexusBackdrop({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduceEffects = MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: CaskadeTokens.surfaceBase),
        if (!reduceEffects)
          const IgnorePointer(
            child: CustomPaint(painter: _NexusBackdropPainter()),
          ),
        child,
      ],
    );
  }
}

class _NexusBackdropPainter extends CustomPainter {
  const _NexusBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Upper-right indigo nebula wash.
    final indigoCenter = Offset(size.width * 0.78, size.height * 0.14);
    final indigoRadius = size.shortestSide * 0.85;
    final indigoPaint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              CaskadeTokens.accent.withValues(alpha: 0.18),
              CaskadeTokens.accent.withValues(alpha: 0.0),
            ],
          ).createShader(
            Rect.fromCircle(center: indigoCenter, radius: indigoRadius),
          );
    canvas.drawRect(Offset.zero & size, indigoPaint);

    // Lower-left subtle cyan accent wash.
    final cyanCenter = Offset(size.width * 0.18, size.height * 0.82);
    final cyanRadius = size.shortestSide * 0.7;
    final cyanPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          CaskadeTokens.accentAlt.withValues(alpha: 0.08),
          CaskadeTokens.accentAlt.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: cyanCenter, radius: cyanRadius));
    canvas.drawRect(Offset.zero & size, cyanPaint);

    // Faint HUD grid.
    final gridPaint = Paint()
      ..color = CaskadeTokens.accentAlt.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    const step = CaskadeTokens.gridSize;
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
