import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/market_scaffold.dart';
import '../../core/widgets/screen_header.dart';
import '../../game/companies_data.dart';
import '../../game/game_controller.dart';
import 'option_choice.dart';

/// Lets the player choose the game options, then starts the game.
class GameSetupScreen extends ConsumerStatefulWidget {
  const GameSetupScreen({super.key, required this.mode});

  final LocalMode mode;

  @override
  ConsumerState<GameSetupScreen> createState() => _GameSetupScreenState();
}

class _GameSetupScreenState extends ConsumerState<GameSetupScreen> {
  int _botCount = 2;
  BotDifficulty _difficulty = BotDifficulty.medium;
  int _humanCount = 2;
  int _companyCount = 8;
  int _cash = 100000;
  int _trades = 3;
  int _cards = 8;
  int? _rounds = 10;
  late final List<TextEditingController> _names = <TextEditingController>[
    for (int i = 0; i < 6; i++) TextEditingController(text: 'Player ${i + 1}'),
  ];
  String? _error;

  @override
  void dispose() {
    for (final TextEditingController c in _names) {
      c.dispose();
    }
    super.dispose();
  }

  void _start() {
    final bool single = widget.mode == LocalMode.singlePlayer;
    final List<String> names = <String>[];
    if (!single) {
      for (int i = 0; i < _humanCount; i++) {
        final String n = _names[i].text.trim();
        names.add(n.isEmpty ? 'Player ${i + 1}' : n);
      }
    }
    final String? error = ref.read(gameControllerProvider.notifier).startGame(
          GameSetup(
            mode: widget.mode,
            humanNames: names,
            botCount: _botCount,
            companyCount: _companyCount,
            startingCash: Money.rupees(_cash),
            tradesPerRound: _trades,
            cardsPerPlayer: _cards,
            maxRounds: _rounds,
            difficulty: _difficulty,
          ),
        );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pushReplacementNamed(AppRoutes.game);
  }

  @override
  Widget build(BuildContext context) {
    final bool single = widget.mode == LocalMode.singlePlayer;

    return MarketScaffold(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ScreenHeader(title: single ? 'Single Player' : 'Pass & Play'),
            const SizedBox(height: 16),
            if (single) ...<Widget>[
              OptionChoice<int>(
                label: 'Computer opponents',
                values: const <int>[1, 2, 3, 4, 5, 6, 7],
                selected: _botCount,
                onSelected: (int v) => setState(() => _botCount = v),
              ),
              OptionChoice<BotDifficulty>(
                label: 'Difficulty',
                values: BotDifficulty.values,
                selected: _difficulty,
                format: (BotDifficulty d) => switch (d) {
                  BotDifficulty.easy => 'Easy',
                  BotDifficulty.medium => 'Medium',
                  BotDifficulty.hard => 'Hard',
                },
                onSelected: (BotDifficulty v) =>
                    setState(() => _difficulty = v),
              ),
            ]
            else ...<Widget>[
              OptionChoice<int>(
                label: 'Players',
                values: const <int>[2, 3, 4, 5, 6],
                selected: _humanCount,
                onSelected: (int v) => setState(() => _humanCount = v),
              ),
              for (int i = 0; i < _humanCount; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    controller: _names[i],
                    maxLength: 16,
                    decoration: InputDecoration(
                      labelText: 'Player ${i + 1} name',
                      counterText: '',
                    ),
                  ),
                ),
            ],
            OptionChoice<int>(
              label: 'Companies',
              values: const <int>[6, 8, 10, 12, 16, 20],
              selected: _companyCount,
              onSelected: (int v) => setState(() => _companyCount = v),
            ),
            OptionChoice<int>(
              label: 'Starting cash',
              values: const <int>[50000, 100000, 200000, 500000],
              selected: _cash,
              format: (int v) => '₹${groupIndian(v)}',
              onSelected: (int v) => setState(() => _cash = v),
            ),
            OptionChoice<int>(
              label: 'Trades per round',
              values: const <int>[3, 5],
              selected: _trades,
              onSelected: (int v) => setState(() => _trades = v),
            ),
            OptionChoice<int>(
              label: 'Cards per player',
              values: const <int>[6, 8, 10, 12],
              selected: _cards,
              onSelected: (int v) => setState(() => _cards = v),
            ),
            OptionChoice<int?>(
              label: 'Rounds',
              values: const <int?>[5, 10, 15, null],
              selected: _rounds,
              format: (int? v) => v == null ? 'Unlimited' : '$v',
              onSelected: (int? v) => setState(() => _rounds = v),
            ),
            Text(
              'Up to $maxCompanies companies exist. Computer players only see '
              'their own cards, just like you.',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!,
                    style: const TextStyle(color: AppColors.bear)),
              ),
            const SizedBox(height: 20),
            GoldButton(
              label: 'Start game',
              icon: Icons.play_arrow,
              onPressed: _start,
            ),
          ],
        ),
      ),
    );
  }
}
