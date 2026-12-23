import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A slowly moving background: soft coloured glows drift over the indigo
/// gradient. It stands still in tests and when the phone asks for reduced
/// motion, and costs very little (three gradient circles).
class LivingBackground extends StatefulWidget {
  const LivingBackground({super.key, required this.child, this.tint});

  final Widget child;

  /// Main glow colour. Games change it every round so the table keeps
  /// looking fresh.
  final Color? tint;

  @override
  State<LivingBackground> createState() => _LivingBackgroundState();
}

class _LivingBackgroundState extends State<LivingBackground>
    with SingleTickerProviderStateMixin {
  static bool get _underTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    if (!_underTest) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 28),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool still = _controller == null ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    final Color tint = widget.tint ?? AppColors.teal;
    final Widget paint = still
        ? CustomPaint(painter: _GlowPainter(0, tint), size: Size.infinite)
        : AnimatedBuilder(
            animation: _controller!,
            builder: (BuildContext context, Widget? w) => CustomPaint(
              painter: _GlowPainter(_controller!.value, tint),
              size: Size.infinite,
            ),
          );
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                Color(0xFF2A3A86),
                AppColors.navy800,
                AppColors.navy900,
              ],
            ),
          ),
        ),
        RepaintBoundary(child: paint),
        widget.child,
      ],
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.t, this.tint);

  final double t;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final double a = t * 2 * math.pi;
    void glow(Offset c, double r, Color color, double alpha) {
      final Paint p = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r));
      canvas.drawCircle(c, r, p);
    }

    final double w = size.width;
    final double h = size.height;
    glow(Offset(w * (0.2 + 0.1 * math.sin(a)), h * (0.18 + 0.05 * math.cos(a))),
        w * 0.75, tint, 0.28);
    glow(Offset(w * (0.85 + 0.08 * math.cos(a + 1)), h * (0.5 + 0.08 * math.sin(a + 2))),
        w * 0.7, AppColors.violet, 0.22);
    glow(Offset(w * (0.3 + 0.1 * math.sin(a + 3)), h * (0.92 + 0.04 * math.cos(a))),
        w * 0.8, AppColors.coral, 0.12);
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.t != t || old.tint != tint;
}
