import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

GameState _withPrices(GameState s, {int? c1, int? c2}) => s.copyWith(
      companies: <Company>[
        c1 == null
            ? s.findCompany('c1')!
            : s.findCompany('c1')!.withPrice(Money.rupees(c1)),
        c2 == null
            ? s.findCompany('c2')!
            : s.findCompany('c2')!.withPrice(Money.rupees(c2)),
      ],
    );

void main() {
  group('net worth', () {
    test('starts equal to the starting cash', () {
      final GameState s = newTestGame();
      for (final Player p in s.players) {
        expect(netWorthOf(s, p), s.config.startingCash);
        expect(profitLossOf(s, p), Money.zero);
      }
    });

    test('buying at the current price does not change net worth', () {
      final GameState s = step(newTestGame(), buy('p1', 'c1', 100));
      expect(netWorthOf(s, s.findPlayer('p1')!), s.config.startingCash);
    });

    test('follows share prices up and down', () {
      GameState s = step(newTestGame(), buy('p1', 'c1', 100));

      s = _withPrices(s, c1: 150);
      expect(netWorthOf(s, s.findPlayer('p1')!), Money.rupees(105000));
      expect(profitLossOf(s, s.findPlayer('p1')!), Money.rupees(5000));
      expect(holdingsValue(s, s.findPlayer('p1')!), Money.rupees(15000));

      s = _withPrices(s, c1: 80);
      expect(netWorthOf(s, s.findPlayer('p1')!), Money.rupees(98000));
      expect(profitLossOf(s, s.findPlayer('p1')!), Money.rupees(-2000));
    });

    test('liabilities are subtracted', () {
      final GameState s = newTestGame();
      final Player p1 = s.findPlayer('p1')!;
      final Player indebted = Player(
        id: p1.id,
        name: p1.name,
        cash: p1.cash,
        liabilities: Money.rupees(2000),
      );
      final GameState withDebt = s.withPlayer(indebted);

      expect(netWorthOf(withDebt, indebted), Money.rupees(98000));
    });
  });

  group('leaderboard', () {
    test('everyone ties for first at the start', () {
      final List<RankEntry> board = leaderboard(newTestGame());
      expect(board.map((RankEntry e) => e.rank), <int>[1, 1, 1]);
      expect(
        board.map((RankEntry e) => e.playerId),
        <String>['p1', 'p2', 'p3'],
      );
    });

    test('ranks by net worth and shares a rank on ties (1, 2, 2, 4)', () {
      GameState s = newTestGame(players: 4, trades: 1);
      s = step(s, buy('p1', 'c1', 100));
      s = step(s, pass('p2'));
      s = step(s, pass('p3'));
      s = step(s, buy('p4', 'c2', 100));
      s = _withPrices(s, c1: 150, c2: 250);

      final List<RankEntry> board = leaderboard(s);
      expect(
        board.map((RankEntry e) => e.playerId),
        <String>['p1', 'p2', 'p3', 'p4'],
      );
      expect(board.map((RankEntry e) => e.rank), <int>[1, 2, 2, 4]);
      expect(board.first.netWorth, Money.rupees(105000));
      expect(board.last.netWorth, Money.rupees(75000));
    });

    test('players who left stay on the board with their exit net worth', () {
      GameState s = step(newTestGame(), buy('p1', 'c1', 100));
      s = _withPrices(s, c1: 150);
      s = step(s, leave('p1'));

      final List<RankEntry> board = leaderboard(s);
      expect(board.first.playerId, 'p1');
      expect(board.first.status, PlayerStatus.left);
      expect(board.first.netWorth, Money.rupees(105000));
    });
  });

  group('Chairman', () {
    test('nobody is Chairman at the start', () {
      final GameState s = newTestGame();
      expect(chairmanOf(s, 'c1'), isNull);
      expect(allChairmen(s), <String, String?>{'c1': null, 'c2': null});
    });

    test('51% of the total shares makes a Chairman', () {
      // 510 of 1000 shares
      final GameState s = step(newTestGame(), buy('p1', 'c1', 510));
      expect(chairmanOf(s, 'c1'), 'p1');
      expect(chairmanOf(s, 'c2'), isNull);
    });

    test('just below 51% is not enough', () {
      final GameState s = step(newTestGame(), buy('p1', 'c1', 509));
      expect(chairmanOf(s, 'c1'), isNull);
    });

    test('Chairman status is lost when shares are sold below the line', () {
      GameState s = step(newTestGame(), buy('p1', 'c1', 510));
      s = step(s, pass('p2'));
      s = step(s, pass('p3'));
      expect(chairmanOf(s, 'c1'), 'p1');

      s = step(s, sell('p1', 'c1', 1));
      expect(chairmanOf(s, 'c1'), isNull);
    });

    test('Chairman status is measured against total, not owned, shares', () {
      // p1 and p2 hold 300 each; neither has 51% of 1000 even though together
      // they hold all the shares that have been sold.
      GameState s = step(newTestGame(), buy('p1', 'c1', 300));
      s = step(s, buy('p2', 'c1', 300));
      expect(chairmanOf(s, 'c1'), isNull);
    });

    test('a player who leaves is no longer Chairman', () {
      GameState s = step(newTestGame(), buy('p1', 'c1', 600));
      expect(chairmanOf(s, 'c1'), 'p1');
      s = step(s, leave('p1'));
      expect(chairmanOf(s, 'c1'), isNull);
    });

    test('the threshold is configurable', () {
      final GameState s = step(
        newTestGame(chairmanMinPercent: 75),
        buy('p1', 'c1', 700),
      );
      expect(chairmanOf(s, 'c1'), isNull);

      final GameState s2 = step(
        newTestGame(chairmanMinPercent: 75),
        buy('p1', 'c1', 750),
      );
      expect(chairmanOf(s2, 'c1'), 'p1');
    });

    test('an unknown company has no Chairman', () {
      expect(chairmanOf(newTestGame(), 'nope'), isNull);
    });
  });
}
