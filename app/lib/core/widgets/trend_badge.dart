import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Small green/red pill showing a price change, e.g. "+20".
/// Phase 1 takes plain text; real money formatting comes with the engine.
class TrendBadge extends StatelessWidget {
  const TrendBadge({
    super.key,
    required this.text,
    required this.isPositive,
  });

  final String text;
  final bool isPositive;

  @override
  Widget build(BuildContext context) {
    final Color color = isPositive ? AppColors.bull : AppColors.bear;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            isPositive ? Icons.trending_up : Icons.trending_down,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
