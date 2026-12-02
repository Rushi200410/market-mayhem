import 'dart:math';

import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'card_helpers.dart';

/// Plays a whole bots-only game and returns the final results as JSON text.
///
/// After every move it checks rules that must always hold. With
/// [saveAtRoundEnd] it also saves the game to JSON and carries on from the
/// restored copy, which proves that a resumed game plays out exactly like an
/// uninterrupted one.
String _play({
  required int seed,
  required int players,
  required int cards,
  required int trades,
  required int rounds,
  required bool saveAtRoundEnd,
}) {
  int counter = 0;
  String id() => 'soak-${counter++}';

  final List<Company> companies = defaultCompanies();
  GameState game = GameEngine.newGame(
    config: GameConfig(
      tradesPerRound: trades,
      cardsPerPlayer: cards,
      maxRounds: rounds,
    ),
    companies: companies,
    players: <PlayerSetup>[
      for (int i = 1; i <= players; i++) PlayerSetup(id: 'p$i', name: 'Bot $i'),
    ],
    deck: buildStandardDeck(companies, sets: 12),
    seed: seed,
  );
  final Random random = Random(seed);

  void check(GameState g, String where) {
    final String why = 'seed $seed, $players players, $where';
    for (final Company c in g.companies) {
      expect(g.sharesHeld(c.id) <= c.totalShares, isTrue,
          reason: 'more shares owned than exist in ${c.id}; $why');
      expect(c.price.minor >= c.minPrice.minor || c.bankrupt, isTrue,
          reason: '${c.id} below its minimum price; $why');
      expect(c.price.minor <= c.maxPrice.minor, isTrue,
          reason: '${c.id} above its maximum price; $why');
    }
    for (final Player p in g.players) {
      for (final MapEntry<String, int> h in p.holdings.entries) {
        expect(h.value >= 0, isTrue,
            reason: '${p.id} holds a negative amount of ${h.key}; $why');
      }
    }
    if (g.phase == GamePhase.trading) {
      expect(g.currentPlayerId, isNotNull, reason: why);
      expect(g.opportunity >= 1 && g.opportunity <= trades, isTrue,
          reason: 'opportunity ${g.opportunity}; $why');
    }
  }

  int guard = 0;
  while (game.phase != GamePhase.finished) {
    expect(guard++ < 20000, isTrue, reason: 'seed $seed never finished');
    if (game.phase == GamePhase.trading) {
      final String who = game.currentPlayerId!;
      final List<Command> wishes = Bot.choose(
        view: viewFor(game, who),
        personality:
            botPersonalities[(seed + who.hashCode) % botPersonalities.length],
        difficulty: BotDifficulty.values[(seed + players) % 3],
        random: random,
        newCommandId: id,
      );
      ApplyResult? applied;
      for (final Command w in wishes) {
        final ApplyResult r = GameEngine.apply(game, w);
        if (r is Applied) {
          applied = r;
          break;
        }
      }
      expect(applied, isNotNull, reason: 'no legal move; seed $seed');
      game = (applied! as Applied).state;
    } else if (!game.roundResolved) {
      game = (RoundResolver.resolve(game, autoChairman: true) as Applied).state;
      if (saveAtRoundEnd) {
        final String text = Codec.encode(Codec.saveToJson(game));
        game = Codec.saveFromJson(Codec.decode(text));
      }
    } else {
      game = (GameEngine.startNextRound(game, autoChairman: true) as Applied)
          .state;
    }
    check(game, 'round ${game.round}, ${game.phase.name}');
  }

  expect(game.finalResults, isNotNull);
  expect(game.finalResults!.standings.length, players);
  return Codec.encode(Codec.finalToJson(game.finalResults!));
}

void main() {
  test('120 varied bot games keep every rule invariant', () {
    int games = 0;
    for (int seed = 1; seed <= 20; seed++) {
      for (final int players in <int>[2, 3, 4, 6, 8, 5]) {
        _play(
          seed: seed,
          players: players,
          cards: seed.isEven ? 6 : 8,
          trades: seed % 3 == 0 ? 5 : 3,
          rounds: 4 + seed % 4,
          saveAtRoundEnd: false,
        );
        games++;
      }
    }
    expect(games, 120);
  });

  test('a game resumed from a save plays out exactly like the original', () {
    for (int seed = 1; seed <= 12; seed++) {
      final int players = 2 + seed % 5;
      final String straight = _play(
        seed: seed, players: players, cards: 8, trades: 3, rounds: 5,
        saveAtRoundEnd: false,
      );
      final String resumed = _play(
        seed: seed, players: players, cards: 8, trades: 3, rounds: 5,
        saveAtRoundEnd: true,
      );
      expect(resumed, straight, reason: 'seed $seed differs after resuming');
    }
  });
}
