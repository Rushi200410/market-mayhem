import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/market_scaffold.dart';
import '../../game/game_controller.dart';
import 'final_view.dart';
import 'game_header.dart';
import 'handover_view.dart';
import 'market_board.dart';
import 'round_end_view.dart';

/// Switches between handover, trading, round end and final results.
class GameScreen extends ConsumerWidget {
  const GameScreen({super.key});

  Future<void> _confirmQuit(BuildContext context, WidgetRef ref) async {
    final bool? quit = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Quit this game?'),
        content: const Text('Progress is not saved yet and will be lost.'),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Keep playing')),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Quit')),
        ],
      ),
    );
    if (quit == true && context.mounted) {
      ref.read(gameControllerProvider.notifier).abandonGame();
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.menu, (Route<dynamic> r) => false);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameUiState ui = ref.watch(gameControllerProvider);
    final GameState? game = ui.game;

    if (game == null) {
      return const MarketScaffold(
        child: Center(child: Text('No game is running.')),
      );
    }

    final Widget body;
    if (ui.disconnected) {
      body = const _ConnectionLost();
    } else if (ui.handoverFor != null) {
      body = const HandoverView();
    } else {
      switch (game.phase) {
        case GamePhase.trading:
          body = const MarketBoard();
        case GamePhase.roundEnd:
          body = const RoundEndView();
        case GamePhase.finished:
          body = const FinalView();
      }
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _confirmQuit(context, ref);
      },
      child: MarketScaffold(
        maxWidth: 900,
        child: Column(
          children: <Widget>[
            GameHeader(game: game, onQuit: () => _confirmQuit(context, ref)),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

class _ConnectionLost extends ConsumerWidget {
  const _ConnectionLost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.wifi_off, size: 48, color: AppColors.bear),
            const SizedBox(height: 12),
            const Text(
              'Connection to the host was lost.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textPrimary, fontSize: 18),
            ),
            const SizedBox(height: 8),
            const Text(
              'A computer player takes your seat so the others can continue.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 20),
            GoldButton(
              label: 'Back to menu',
              icon: Icons.home,
              onPressed: () {
                ref.read(gameControllerProvider.notifier).abandonGame();
                Navigator.of(context).pushNamedAndRemoveUntil(
                    AppRoutes.menu, (Route<dynamic> r) => false);
              },
            ),
          ],
        ),
      ),
    );
  }
}
