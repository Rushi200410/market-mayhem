import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

Company _company({
  String id = 'c1',
  int price = 100,
  int min = 10,
  int max = 1000,
  int shares = 1000,
}) =>
    Company(
      id: id,
      name: 'Co $id',
      initialPrice: Money.rupees(price),
      minPrice: Money.rupees(min),
      maxPrice: Money.rupees(max),
      totalShares: shares,
    );

void main() {
  group('GameConfig', () {
    test('defaults are valid', () {
      expect(const GameConfig().validate(), isEmpty);
    });

    test('rejects bad values', () {
      expect(const GameConfig(tradesPerRound: 0).validate(), isNotEmpty);
      expect(const GameConfig(startingCash: Money.zero).validate(), isNotEmpty);
      expect(const GameConfig(cardsPerPlayer: -1).validate(), isNotEmpty);
      expect(const GameConfig(maxRounds: 0).validate(), isNotEmpty);
    });

    test('Chairman threshold must be above 50 and at most 100', () {
      expect(const GameConfig(chairmanMinPercent: 50).validate(), isNotEmpty);
      expect(const GameConfig(chairmanMinPercent: 101).validate(), isNotEmpty);
      expect(const GameConfig(chairmanMinPercent: 51).validate(), isEmpty);
      expect(const GameConfig(chairmanMinPercent: 100).validate(), isEmpty);
    });
  });

  group('newGame', () {
    test('everyone starts with equal cash and no shares', () {
      final GameState state = newTestGame(players: 4);

      expect(state.players, hasLength(4));
      for (final Player p in state.players) {
        expect(p.cash, state.config.startingCash);
        expect(p.holdings, isEmpty);
        expect(p.isActive, isTrue);
      }
    });

    test('starts in round 1, opportunity 1, trading, with p1 to act', () {
      final GameState state = newTestGame(players: 3);

      expect(state.phase, GamePhase.trading);
      expect(state.round, 1);
      expect(state.opportunity, 1);
      expect(state.starterId, 'p1');
      expect(state.turnOrder, <String>['p1', 'p2', 'p3']);
      expect(state.currentPlayerId, 'p1');
      expect(state.trades, isEmpty);
    });

    test('all shares are available at the start', () {
      final GameState state = newTestGame();
      expect(state.availableShares('c1'), 1000);
      expect(state.sharesHeld('c1'), 0);
      expect(state.availableShares('missing'), 0);
    });

    test('companies start at their initial price with one history entry', () {
      final Company c = newTestGame().findCompany('c1')!;
      expect(c.price, Money.rupees(100));
      expect(c.priceHistory, <Money>[Money.rupees(100)]);
    });

    test('withPrice records price history', () {
      final Company c = newTestGame().findCompany('c1')!;
      final Company moved = c.withPrice(Money.rupees(120));
      expect(moved.price, Money.rupees(120));
      expect(moved.priceHistory, <Money>[Money.rupees(100), Money.rupees(120)]);
      expect(c.priceHistory, hasLength(1)); // original untouched
    });

    test('rejects too few or too many players', () {
      expect(() => newTestGame(players: 1), throwsArgumentError);
      expect(() => newTestGame(players: 9), throwsArgumentError);
      expect(() => newTestGame(players: 2), returnsNormally);
      expect(() => newTestGame(players: 8), returnsNormally);
    });

    test('rejects duplicate or blank players', () {
      expect(
        () => GameEngine.newGame(
          config: const GameConfig(),
          companies: <Company>[_company()],
          players: const <PlayerSetup>[
            PlayerSetup(id: 'a', name: 'A'),
            PlayerSetup(id: 'a', name: 'B'),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => GameEngine.newGame(
          config: const GameConfig(),
          companies: <Company>[_company()],
          players: const <PlayerSetup>[
            PlayerSetup(id: 'a', name: 'A'),
            PlayerSetup(id: 'b', name: '   '),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('rejects invalid companies', () {
      GameState build(List<Company> companies) => GameEngine.newGame(
            config: const GameConfig(),
            companies: companies,
            players: const <PlayerSetup>[
              PlayerSetup(id: 'a', name: 'A'),
              PlayerSetup(id: 'b', name: 'B'),
            ],
          );

      expect(() => build(<Company>[]), throwsArgumentError);
      expect(
        () => build(<Company>[_company(id: 'x'), _company(id: 'x')]),
        throwsArgumentError,
      );
      expect(() => build(<Company>[_company(shares: 0)]), throwsArgumentError);
      expect(
        () => build(<Company>[_company(price: 5, min: 10)]),
        throwsArgumentError,
      );
      expect(
        () => build(<Company>[_company(min: 500, max: 100)]),
        throwsArgumentError,
      );
    });

    test('rejects an invalid config', () {
      expect(
        () => GameEngine.newGame(
          config: const GameConfig(tradesPerRound: 0),
          companies: <Company>[_company()],
          players: const <PlayerSetup>[
            PlayerSetup(id: 'a', name: 'A'),
            PlayerSetup(id: 'b', name: 'B'),
          ],
        ),
        throwsArgumentError,
      );
    });
  });
}
