import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A tiny line chart of a price history. [values] are plain numbers (for
/// example paise); only their relative sizes matter.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.height = 56,
    this.color = AppColors.gold,
  });

  final List<int> values;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _SparklinePainter(values, color)),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.values, this.color);

  final List<int> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;

    int low = values.first;
    int high = values.first;
    for (final int v in values) {
      if (v < low) low = v;
      if (v > high) high = v;
    }
    final double range = (high - low).toDouble();

    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    final Path path = Path();
    for (int i = 0; i < values.length; i++) {
      final double x =
          values.length == 1 ? 0 : size.width * i / (values.length - 1);
      final double y = range == 0
          ? size.height / 2
          : size.height - (values[i] - low) / range * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}
