import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// Draws a line for each level that [child] is below, so it's clear what belongs
/// together
class TreeLines extends StatelessWidget {
  const TreeLines({
    super.key,
    required this.depth,
    required this.indent,
    required this.child,
  });

  final int depth;

  /// How far each level is to the right
  final double indent;

  final Widget child;

  /// Deep trees still have to leave room for the text on a phone
  static double indentFor(double width, int deepest) =>
      min(20, width * 0.3 / deepest);

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _Lines(
      depth,
      indent,
      Theme.of(context).colorScheme.outlineVariant,
    ),
    child: child,
  );
}

class _Lines extends CustomPainter {
  const _Lines(this.depth, this.indent, this.color);

  final int depth;
  final double indent;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var level = 0; level < depth; level++) {
      final x = 14 + level * indent;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_Lines old) =>
      old.depth != depth || old.indent != indent || old.color != color;
}
