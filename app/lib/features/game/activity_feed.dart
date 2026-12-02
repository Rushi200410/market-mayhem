import 'package:flutter/material.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/theme/app_colors.dart';
import 'game_helpers.dart';

/// The newest move on the table, shown big so nobody misses it. A new move
/// fades in with a short highlight.
class LastMoveBanner extends StatelessWidget {
  const LastMoveBanner({super.key, required this.game});

  final GameState game;

  @override
  Widget build(BuildContext context) {
    final List<TradeRecord> trades = game.trades;
    final TradeRecord? last = trades.isEmpty ? null : trades.last;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      transitionBuilder: (Widget child, Animation<double> animation) =>
          FadeTransition(
        opacity: animation,
        child: SizeTransition(sizeFactor: animation, child: child),
      ),
      child: last == null
          ? const _Banner(
              key: ValueKey<int>(-1),
              icon: Icons.hourglass_empty,
              color: AppColors.textMuted,
              text: 'Waiting for the first move…',
            )
          : () {
              final (IconData, Color) style = tradeStyle(
                last.type,
                AppColors.bull,
                AppColors.bear,
                AppColors.gold,
                AppColors.textMuted,
              );
              return _Banner(
                key: ValueKey<int>(trades.length),
                icon: style.$1,
                color: style.$2,
                text: describeTrade(game, last),
              );
            }(),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.8)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The recent moves of this round, newest first (the very newest is in the
/// banner above, so it is skipped here).
class ActivityFeed extends StatelessWidget {
  const ActivityFeed({super.key, required this.game, this.maxLines = 4});

  final GameState game;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final List<TradeRecord> thisRound = <TradeRecord>[
      for (final TradeRecord t in game.trades)
        if (t.round == game.round) t,
    ];
    // Drop the newest one: the banner shows it.
    final List<TradeRecord> older = thisRound.length <= 1
        ? <TradeRecord>[]
        : thisRound.sublist(0, thisRound.length - 1);
    final List<TradeRecord> shown =
        older.reversed.take(maxLines).toList(growable: false);

    if (shown.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final TradeRecord t in shown)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: <Widget>[
                Icon(
                  tradeStyle(t.type, AppColors.bull, AppColors.bear,
                          AppColors.gold, AppColors.textMuted)
                      .$1,
                  size: 12,
                  color: tradeStyle(t.type, AppColors.bull, AppColors.bear,
                          AppColors.gold, AppColors.textMuted)
                      .$2,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    describeTrade(game, t),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
