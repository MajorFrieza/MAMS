import 'package:flutter/material.dart';

import '../../theme/mams_theme.dart';

/// White card with border, radius 16 and soft shadow.
/// Give it a [title] to get the header row (Space Grotesk 16/600) with an
/// optional [trailing] action.
class MamsPanel extends StatelessWidget {
  const MamsPanel({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.padding = const EdgeInsets.all(MamsSpace.xl),
  });

  final Widget child;
  final String? title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: MamsColors.card,
        borderRadius: BorderRadius.circular(MamsRadius.card),
        border: Border.all(color: MamsColors.border),
        boxShadow: MamsShadows.soft,
      ),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    title!,
                    style: MamsText.display(size: 16, weight: FontWeight.w600),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: MamsSpace.lg),
          ],
          child,
        ],
      ),
    );
  }
}

/// Dark "ink" surface with the radial ink gradient and circuit grid texture.
/// Used for the clock-in hero card and the login side panel.
class InkSurface extends StatelessWidget {
  const InkSurface({
    super.key,
    required this.child,
    this.radius = MamsRadius.hero,
    this.padding = const EdgeInsets.all(MamsSpace.xxl),
    this.glow = true,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: MamsColors.inkGradient,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: glow ? MamsShadows.gold : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const Positioned.fill(child: CircuitGrid()),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Faint gold grid lines every 32px, echoing the circuit "M" logo.
class CircuitGrid extends StatelessWidget {
  const CircuitGrid({super.key, this.opacity = 0.35});

  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Opacity(
        opacity: opacity,
        child: const CustomPaint(painter: _CircuitGridPainter()),
      ),
    );
  }
}

class _CircuitGridPainter extends CustomPainter {
  const _CircuitGridPainter();

  static const _step = 32.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = MamsColors.gold.withValues(alpha: 0.12)
      ..strokeWidth = 1;
    for (var x = 0.0; x <= size.width; x += _step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y <= size.height; y += _step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
