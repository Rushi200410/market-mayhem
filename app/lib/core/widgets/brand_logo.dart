import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The Market Mayhem logo, drawn in code (no image files needed): a gold
/// badge with rising candlesticks and an arrow shooting upward.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: LogoPainter()),
      );
}

class LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.shortestSide;
    final Rect box = Offset.zero & Size(s, s);
    final RRect badge = RRect.fromRectAndRadius(box, Radius.circular(s * 0.24));

    // Gold rim and indigo face.
    canvas.drawRRect(
      badge,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[AppColors.gold, AppColors.goldDark],
        ).createShader(box),
    );
    final RRect face = badge.deflate(s * 0.05);
    canvas.drawRRect(
      face,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF3B4DA8), AppColors.navy900],
        ).createShader(box),
    );

    // Candlesticks: x centre, wick top, wick bottom, body top, body bottom.
    void candle(double cx, double wt, double wb, double bt, double bb, Color c) {
      final Paint p = Paint()..color = c;
      canvas.drawRect(
          Rect.fromLTRB(s * (cx - 0.012), s * wt, s * (cx + 0.012), s * wb), p);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTRB(s * (cx - 0.065), s * bt, s * (cx + 0.065), s * bb),
            Radius.circular(s * 0.02)),
        p,
      );
    }

    candle(0.28, 0.50, 0.80, 0.58, 0.74, AppColors.bear);
    candle(0.50, 0.38, 0.76, 0.46, 0.68, AppColors.bull);
    candle(0.72, 0.22, 0.70, 0.30, 0.62, AppColors.bull);

    // Rising arrow.
    final Paint arrow = Paint()
      ..color = AppColors.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.05
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Path line = Path()
      ..moveTo(s * 0.18, s * 0.55)
      ..lineTo(s * 0.40, s * 0.40)
      ..lineTo(s * 0.54, s * 0.48)
      ..lineTo(s * 0.80, s * 0.22);
    canvas.drawPath(line, arrow);
    final Path head = Path()
      ..moveTo(s * 0.66, s * 0.20)
      ..lineTo(s * 0.82, s * 0.20)
      ..lineTo(s * 0.82, s * 0.36);
    canvas.drawPath(head, arrow);
  }

  @override
  bool shouldRepaint(LogoPainter old) => false;
}
