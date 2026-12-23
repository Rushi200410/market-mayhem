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
import '../../net/lan_lobby.dart';
import '../tour/tour_overlay.dart';
import '../tour/tour_provider.dart';
import 'market_board.dart';
import 'round_end_view.dart';

const List<Color> _roundTints = <Color>[
  AppColors.teal,
  AppColors.violet,
  AppColors.coral,
  Color(0xFF4DA3FF),
  AppColors.gold,
];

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

  Future<void> _showPause(BuildContext context, WidgetRef ref) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => SimpleDialog(
        title: const Text('Paused'),
        children: <Widget>[
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Resume'),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).pushNamed(AppRoutes.settings);
            },
            child: const Text('Settings'),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              _confirmQuit(context, ref);
            },
            child: const Text('Quit game'),
          ),
        ],
      ),
    );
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

    final bool showTour = !ref.watch(tourSeenProvider) &&
        !ui.disconnected &&
        ui.handoverFor == null &&
        game.phase == GamePhase.trading;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _confirmQuit(context, ref);
      },
      child: MarketScaffold(
        maxWidth: 900,
        tint: _roundTints[game.round % _roundTints.length],
        child: Stack(
          children: <Widget>[
            Column(
              children: <Widget>[
                GameHeader(
                  game: game,
                  onQuit: () => _confirmQuit(context, ref),
                  onPause: () => _showPause(context, ref),
                ),
                Expanded(child: body),
              ],
            ),
            if (showTour) const Positioned.fill(child: TourOverlay()),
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
    final LanLobbyState lobby = ref.watch(lanLobbyProvider);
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
              'A computer player takes your seat so the others can '
              'continue. You can try to take it back.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 20),
            if (lobby.connecting)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: CircularProgressIndicator(),
              )
            else
              GoldButton(
                key: const Key('reconnectButton'),
                label: 'Reconnect',
                icon: Icons.refresh,
                onPressed: () async {
                  final String? error =
                      await ref.read(lanLobbyProvider.notifier).rejoin();
                  if (error != null && context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(error)));
                  }
                },
              ),
            if (lobby.status != null)
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text(
                  lobby.status!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.bear, fontSize: 12),
                ),
              ),
            const SizedBox(height: 12),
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
