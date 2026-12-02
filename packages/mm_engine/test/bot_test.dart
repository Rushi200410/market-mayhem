import 'dart:math';

import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'card_helpers.dart';

int _counter = 0;
String _id() => 'bot-${_counter++}';

BotPersonality get _bold => botPersonalities.first;

List<Command> _choose(
  GameState game,
  String playerId, {
  BotDifficulty difficulty = BotDifficulty.hard,
  int seed = 1,
  BotPersonality? personality,
}) =>
    Bot.choose(
      view: viewFor(game, playerId),
      personality: personality ?? _bold,
      difficulty: difficulty,
      random: Random(seed),
      newCommandId: _id,
    );

void main() {
  test('every answer ends with a pass, so a bot can never get stuck', () {
    final GameState game = newCardGame(players: 2);
    for (final BotDifficulty d in BotDifficulty.values) {
      for (final BotPersonality p in botPersonalities) {
        final List<Command> wishes =
            _choose(game, 'p1', difficulty: d, personality: p);
        expect(wishes, isNotEmpty);
        expect(wishes.last, isA<PassTurn>());
      }
    }
  });

  test('with no useful cards a bot just passes', () {
    final GameState game = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{'p1': <GameCard>[], 'p2': <GameCard>[]},
    );
    final List<Command> wishes = _choose(game, 'p1');
    expect(wishes.length, 1);
    expect(wishes.single, isA<PassTurn>());
  });

  test('a bot buys the company its own cards say will rise', () {
    final GameState game = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[up('u1', 'c1', 20), up('u2', 'c1', 20)],
        'p2': <GameCard>[],
      },
    );
    final List<Command> wishes = _choose(game, 'p1');
    final Command first = wishes.first;
    expect(first, isA<BuyShares>());
    expect((first as BuyShares).companyId, 'c1');
    expect(first.quantity, greaterThan(0));
    expect(GameEngine.apply(game, first), isA<Applied>());
  });

  test('a bot never offers to buy more than it can afford', () {
    final GameState game = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[up('u1', 'c1', 50)],
        'p2': <GameCard>[],
      },
    );
    for (final BotPersonality p in botPersonalities) {
      for (final Command c in _choose(game, 'p1', personality: p)) {
        expect(GameEngine.apply(game, c), isA<Applied>(),
            reason: '${p.name}: ${c.runtimeType}');
      }
    }
  });

  test('a bot sells a holding its cards say will fall', () {
    GameState game = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[down('d1', 'c1', 40)],
        'p2': <GameCard>[],
      },
    );
    final Player p1 = game.findPlayer('p1')!;
    game = game.withPlayer(p1.withShares('c1', 10));

    final List<Command> wishes = _choose(game, 'p1');
    final Command first = wishes.first;
    expect(first, isA<SellShares>());
    expect((first as SellShares).quantity, 10);
    expect(GameEngine.apply(game, first), isA<Applied>());
  });

  test('a bot never sells shares it has pledged for a loan', () {
    GameState game = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[down('d1', 'c1', 40)],
        'p2': <GameCard>[],
      },
    );
    final Player p1 = game.findPlayer('p1')!;
    game = game.withPlayer(p1.withShares('c1', 10).copyWith(loans: <Loan>[
      Loan(
        id: 'L1',
        companyId: 'c1',
        collateralShares: 10,
        principal: Money.rupees(500),
        outstanding: Money.rupees(500),
        interestBp: 1000,
        roundTaken: 1,
      ),
    ]));
    final List<Command> wishes = _choose(game, 'p1');
    expect(wishes.whereType<SellShares>(), isEmpty);
  });

  test('a bot plays Currency +10% when it has the card', () {
    final GameState game = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[act('a1', ActionKind.currencyUp)],
        'p2': <GameCard>[],
      },
    );
    final List<Command> wishes = _choose(game, 'p1');
    expect(wishes.first, isA<PlayActionCard>());
    expect((wishes.first as PlayActionCard).cardId, 'a1');
    expect(GameEngine.apply(game, wishes.first), isA<Applied>());
  });

  test('a bot with Rights Issue uses it on a company it already owns', () {
    GameState game = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[act('r1', ActionKind.rightsIssue)],
        'p2': <GameCard>[],
      },
    );
    game = game.withPlayer(game
        .findPlayer('p1')!
        .copyWith(holdings: <String, int>{'c1': 10}));

    bool played = false;
    for (int seed = 0; seed < 10; seed++) {
      for (final Command c in _choose(game, 'p1', seed: seed)) {
        if (c is PlayActionCard && c.cardId == 'r1') {
          played = true;
          expect(c.companyId, 'c1');
          expect(c.quantity, inInclusiveRange(1, 10));
          expect(GameEngine.apply(game, c), isA<Applied>());
        }
      }
    }
    expect(played, isTrue);
  });

  test('a bot does not play Rights Issue on a company it owns nothing of',
      () {
    final GameState game = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[act('r1', ActionKind.rightsIssue)],
        'p2': <GameCard>[],
      },
    );
    for (int seed = 0; seed < 10; seed++) {
      expect(
        _choose(game, 'p1', seed: seed)
            .whereType<PlayActionCard>()
            .where((PlayActionCard c) => c.cardId == 'r1'),
        isEmpty,
      );
    }
  });

  test('a bot protects shares with the Seller Circuit Filter when it expects '
      'a big fall', () {
    GameState game = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[
          down('d1', 'c1', 60),
          act('f1', ActionKind.sellerCircuitFilter),
        ],
        'p2': <GameCard>[],
      },
    );
    game = game.withPlayer(game
        .findPlayer('p1')!
        .copyWith(holdings: <String, int>{'c1': 10}));

    bool played = false;
    for (int seed = 0; seed < 10; seed++) {
      for (final Command c in _choose(game, 'p1', seed: seed)) {
        if (c is PlayActionCard && c.cardId == 'f1') {
          played = true;
          expect(c.companyId, 'c1');
          expect(GameEngine.apply(game, c), isA<Applied>());
        }
      }
    }
    expect(played, isTrue);
  });

  test('a bot cannot see other players hidden cards', () {
    final GameState a = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[up('u1', 'c1', 20)],
        'p2': <GameCard>[down('x', 'c2', 99)],
      },
    );
    final GameState b = a.copyWith(hands: <String, List<GameCard>>{
      'p1': <GameCard>[up('u1', 'c1', 20)],
      'p2': <GameCard>[up('y', 'c1', 500), act('z', ActionKind.fraud)],
    });

    String describe(List<Command> l) => l
        .map((Command c) => c is BuyShares
            ? 'buy ${c.companyId} ${c.quantity}'
            : c is SellShares
                ? 'sell ${c.companyId} ${c.quantity}'
                : c.runtimeType.toString())
        .join(',');

    expect(describe(_choose(a, 'p1', seed: 7)),
        describe(_choose(b, 'p1', seed: 7)));
  });

  test('easy bots never play action cards', () {
    final GameState game = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[act('a1', ActionKind.currencyUp)],
        'p2': <GameCard>[],
      },
    );
    for (int seed = 0; seed < 20; seed++) {
      final List<Command> wishes =
          _choose(game, 'p1', difficulty: BotDifficulty.easy, seed: seed);
      expect(wishes.whereType<PlayActionCard>(), isEmpty);
    }
  });

  test('bots-only games always finish, whatever the seed', () {
    for (int seed = 1; seed <= 5; seed++) {
      final List<Company> companies = defaultCompanies();
      final List<PlayerSetup> players = <PlayerSetup>[
        for (int i = 1; i <= 4; i++) PlayerSetup(id: 'p$i', name: 'Bot $i'),
      ];
      GameState game = GameEngine.newGame(
        config: const GameConfig(
            tradesPerRound: 3, cardsPerPlayer: 6, maxRounds: 4),
        companies: companies,
        players: players,
        deck: buildStandardDeck(companies, sets: 4),
        seed: seed,
      );
      final Random random = Random(seed);

      int guard = 0;
      while (game.phase != GamePhase.finished && guard++ < 5000) {
        if (game.phase == GamePhase.trading) {
          final String id = game.currentPlayerId!;
          final List<Command> wishes = Bot.choose(
            view: viewFor(game, id),
            personality: botPersonalities[(seed + id.hashCode) %
                botPersonalities.length],
            difficulty: BotDifficulty.values[seed % 3],
            random: random,
            newCommandId: _id,
          );
          ApplyResult? applied;
          for (final Command w in wishes) {
            final ApplyResult r = GameEngine.apply(game, w);
            if (r is Applied) {
              applied = r;
              break;
            }
          }
          game = (applied! as Applied).state;
        } else if (!game.roundResolved) {
          game = (RoundResolver.resolve(game, autoChairman: true) as Applied)
              .state;
        } else {
          game = (GameEngine.startNextRound(game, autoChairman: true)
                  as Applied)
              .state;
        }
      }

      expect(game.phase, GamePhase.finished, reason: 'seed $seed');
      expect(game.finalResults, isNotNull);
      expect(game.finalResults!.standings.length, 4);
    }
  });
}
