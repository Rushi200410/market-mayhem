import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../game/game_controller.dart';

/// Final leaderboard and winner.
class FinalView extends ConsumerWidget {
  const FinalView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FinalResults? results = ref.watch(gameControllerProvider).game?.finalResults;
    if (results == null) return const SizedBox.shrink();

    final List<String> winners = <String>[
      for (final FinalStanding s in results.standings)
        if (s.rank == 1) s.name,
    ];

    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              const Icon(Icons.emoji_events, size: 56, color: AppColors.gold),
              const SizedBox(height: 8),
              Text(
                winners.length == 1
                    ? '${winners.first} wins!'
                    : 'Tie: ${winners.join(' & ')}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: AppColors.gold,
                    fontSize: 28,
                    fontWeight: FontWeight.w900),
              ),
              Text('${results.reason} · round ${results.round}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textMuted)),
              const SizedBox(height: 16),
              for (final FinalStanding s in results.standings)
                Card(
                  color: AppColors.navy800,
                  child: ListTile(
                    leading: Text('${s.rank}',
                        style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 22,
                            fontWeight: FontWeight.w900)),
                    title: Text(
                        s.name + (s.status == PlayerStatus.left ? ' (left)' : ''),
                        style: const TextStyle(color: AppColors.textPrimary)),
                    subtitle: Text(
                      'Cash ${rupees(s.cash)} · Shares ${rupees(s.sharesValue)}'
                      ' · Debt ${rupees(s.liabilities)}\n'
                      'Profit/loss ${rupees(s.profitLoss, plus: true)}',
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                    isThreeLine: true,
                    trailing: Text(rupees(s.netWorth),
                        style: const TextStyle(
                            color: AppColors.gold,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: GoldButton(
              label: 'Back to menu',
              icon: Icons.home,
              onPressed: () {
                ref.read(gameControllerProvider.notifier).abandonGame();
                Navigator.of(context)
                    .pushNamedAndRemoveUntil(AppRoutes.menu, (Route<dynamic> r) => false);
              },
            ),
          ),
        ),
      ],
    );
  }
}
