import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// A ring that drains while a player's turn is running. It is only a display:
/// the host passes the turn when time is up.
class TurnTimerRing extends StatefulWidget {
  const TurnTimerRing({
    super.key,
    required this.startedAt,
    required this.seconds,
    required this.child,
    this.size = 52,
  });

  final DateTime? startedAt;
  final int seconds;
  final Widget child;
  final double size;

  @override
  State<TurnTimerRing> createState() => _TurnTimerRingState();
}

class _TurnTimerRingState extends State<TurnTimerRing> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Seconds left, never below zero.
  double get _remaining {
    final DateTime? started = widget.startedAt;
    if (started == null) return widget.seconds.toDouble();
    final double used =
        DateTime.now().difference(started).inMilliseconds / 1000.0;
    final double left = widget.seconds - used;
    return left < 0 ? 0 : left;
  }

  @override
  Widget build(BuildContext context) {
    final double remaining = _remaining;
    final double fraction =
        widget.seconds <= 0 ? 0 : (remaining / widget.seconds).clamp(0.0, 1.0);
    final Color color = remaining <= 5 ? AppColors.bear : AppColors.gold;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          SizedBox(
            width: widget.size,
            height: widget.size,
            child: CircularProgressIndicator(
              value: fraction,
              strokeWidth: 4,
              color: color,
              backgroundColor: AppColors.navy700,
            ),
          ),
          widget.child,
          Positioned(
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: AppColors.navy900,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                remaining.ceil().toString(),
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
