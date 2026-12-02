import 'package:flutter/material.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/theme/app_colors.dart';
import 'game_helpers.dart';

/// Round, opportunity and whose turn it is. Always visible during play.
class GameHeader extends StatelessWidget {
  const GameHeader({
    super.key,
    required this.game,
    required this.onQuit,
    required this.onPause,
  });

  final GameState game;
  final VoidCallback onQuit;
  final VoidCallback onPause;

  @override
  Widget build(BuildContext context) {
    final int? maxRounds = game.config.maxRounds;
    final String round =
        maxRounds == null ? 'Round ${game.round}' : 'Round ${game.round} of $maxRounds';

    final String detail;
    switch (game.phase) {
      case GamePhase.trading:
        detail = 'Opportunity ${game.opportunity} of '
            '${game.config.tradesPerRound} · '
            "${nameOf(game, game.currentPlayerId)}'s turn";
      case GamePhase.roundEnd:
        detail = game.roundResolved ? 'Round summary' : 'Trading closed';
      case GamePhase.finished:
        detail = 'Game over';
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
      decoration: const BoxDecoration(
        color: AppColors.navy800,
        border: Border(bottom: BorderSide(color: AppColors.navy700)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  round,
                  style: const TextStyle(
                    color: AppColors.gold,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  detail,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Pause menu',
            icon: const Icon(Icons.pause_circle_outline,
                color: AppColors.textMuted),
            onPressed: onPause,
          ),
          IconButton(
            tooltip: 'Quit game',
            icon: const Icon(Icons.exit_to_app, color: AppColors.textMuted),
            onPressed: onQuit,
          ),
        ],
      ),
    );
  }
}
