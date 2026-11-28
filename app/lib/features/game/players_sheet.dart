import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../game/game_controller.dart';
import '../profile/profile_provider.dart';
import 'game_helpers.dart';

void showPlayersSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.navy800,
    builder: (BuildContext ctx) => const _PlayersSheet(),
  );
}

class _PlayersSheet extends ConsumerWidget {
  const _PlayersSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameUiState ui = ref.watch(gameControllerProvider);
    final GameState? game = ui.game;
    final String? viewer = ui.viewerId;
    if (game == null || viewer == null) return const SizedBox.shrink();
    final GameController ctl = ref.read(gameControllerProvider.notifier);

    final int needed = GameEngine.votesNeeded(game);
    final bool voted = game.endVotes.contains(viewer);

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        const Text('Players',
            style: TextStyle(
                color: AppColors.gold,
                fontSize: 20,
                fontWeight: FontWeight.w800)),
        for (final RankEntry e in leaderboard(game))
          ListTile(
            leading: CircleAvatar(
              backgroundColor: AppColors.navy700,
              child: Icon(
                  Avatars.at(game.findPlayer(e.playerId)?.avatarIndex ?? 0),
                  color: AppColors.gold),
            ),
            title: Text(
              '${e.rank}. ${e.name}${e.playerId == viewer ? ' (you)' : ''}',
              style: const TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: Text(
              [
                'Net worth ${rupees(e.netWorth)}',
                if (e.status == PlayerStatus.left) 'left the game',
                if (game.endVotes.contains(e.playerId)) 'voted to end',
              ].join(' · '),
              style: const TextStyle(color: AppColors.textMuted),
            ),
          ),
        const Divider(),
        Text('End-game votes: ${game.endVotes.length} (more than '
            '${game.config.endVotePercent}% of players needed; $needed votes)',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () {
            ctl.voteEnd(viewer, inFavour: !voted);
            Navigator.of(context).popUntil(ModalRoute.withName('/game'));
          },
          child: Text(voted ? 'Take back my vote' : 'Vote to end the game'),
        ),
        if (ui.mode == LocalMode.passAndPlay &&
            game.currentPlayerId == viewer) ...<Widget>[
          const SizedBox(height: 8),
          GoldButton(
            label: 'Leave the game',
            icon: Icons.logout,
            onPressed: () {
              ctl.leaveCurrent();
              Navigator.of(context).popUntil(ModalRoute.withName('/game'));
            },
          ),
        ],
      ],
    );
  }
}
