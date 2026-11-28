import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../game/game_controller.dart';
import '../profile/profile_provider.dart';

/// Pass & Play: shown between players. It shows nothing private, so the
/// previous player's cards can never be seen by the next player. The next
/// player must confirm before anything is revealed.
class HandoverView extends ConsumerWidget {
  const HandoverView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameUiState ui = ref.watch(gameControllerProvider);
    final GameState? game = ui.game;
    final String? id = ui.handoverFor;
    if (game == null || id == null) return const SizedBox.shrink();

    final Player? player = game.findPlayer(id);
    final String name = player?.name ?? id;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.swap_horiz, size: 48, color: AppColors.gold),
            const SizedBox(height: 16),
            const Text(
              'Pass the device to',
              style: TextStyle(color: AppColors.textMuted, fontSize: 16),
            ),
            const SizedBox(height: 12),
            CircleAvatar(
              radius: 44,
              backgroundColor: AppColors.navy700,
              child: Icon(
                Avatars.at(player?.avatarIndex ?? 0),
                size: 44,
                color: AppColors.gold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              name,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.gold,
                fontSize: 32,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Round ${game.round} · Opportunity ${game.opportunity} of '
              '${game.config.tradesPerRound}',
              style: const TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 24),
            const Text(
              'Everyone else, please look away.\n'
              'Your cards stay hidden until you confirm.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textPrimary),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 320,
              child: GoldButton(
                label: "I'm $name — continue",
                icon: Icons.lock_open,
                onPressed: () =>
                    ref.read(gameControllerProvider.notifier).confirmHandover(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
