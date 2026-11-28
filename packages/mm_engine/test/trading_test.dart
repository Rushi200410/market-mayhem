import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  group('buying', () {
    test('moves cash and shares and lowers availability', () {
      final GameState state = step(newTestGame(), buy('p1', 'c1', 10));
      final Player p1 = state.findPlayer('p1')!;

      // 10 shares at ₹100 = ₹1,000
      expect(p1.cash, state.config.startingCash - Money.rupees(1000));
      expect(p1.sharesOf('c1'), 10);
      expect(state.availableShares('c1'), 990);
    });

    test('records the trade in the history', () {
      final GameState state = step(newTestGame(), buy('p1', 'c1', 10));

      expect(state.trades, hasLength(1));
      final TradeRecord t = state.trades.single;
      expect(t.sequence, 1);
      expect(t.type, TradeType.buy);
      expect(t.playerId, 'p1');
      expect(t.companyId, 'c1');
      expect(t.quantity, 10);
      expect(t.unitPrice, Money.rupees(100));
      expect(t.total, Money.rupees(1000));
      expect(t.round, 1);
      expect(t.opportunity, 1);
    });

    test('emits a TradeExecuted event', () {
      final Applied result = stepFull(newTestGame(), buy('p1', 'c1', 1));
      expect(result.events.whereType<TradeExecuted>(), hasLength(1));
    });

    test('can spend exactly all cash', () {
      // 1000 shares at ₹100 = ₹1,00,000 = starting cash
      final GameState state = step(newTestGame(), buy('p1', 'c1', 1000));
      expect(state.findPlayer('p1')!.cash, Money.zero);
      expect(state.availableShares('c1'), 0);
    });

    test('rejects when cash is not enough', () {
      // 201 shares at ₹500 = ₹1,00,500 > ₹1,00,000
      expectRejected(
        newTestGame(),
        buy('p1', 'c2', 201),
        RejectionCode.insufficientCash,
      );
    });

    test('rejects more shares than are available', () {
      expectRejected(
        newTestGame(),
        buy('p1', 'c1', 1001),
        RejectionCode.sharesUnavailable,
      );
    });

    test('rejects buying shares that others already hold', () {
      GameState state = step(newTestGame(), buy('p1', 'c1', 1000));
      expectRejected(
        state,
        buy('p2', 'c1', 1),
        RejectionCode.sharesUnavailable,
      );
      // p2 can still pass and the game goes on
      state = step(state, pass('p2'));
      expect(state.currentPlayerId, 'p3');
    });

    test('rejects zero and negative quantities', () {
      expectRejected(
        newTestGame(),
        buy('p1', 'c1', 0),
        RejectionCode.invalidQuantity,
      );
      expectRejected(
        newTestGame(),
        buy('p1', 'c1', -5),
        RejectionCode.invalidQuantity,
      );
    });

    test('rejects an unknown company', () {
      expectRejected(
        newTestGame(),
        buy('p1', 'nope', 1),
        RejectionCode.unknownCompany,
      );
    });

    test('rejects trading a company priced at zero', () {
      final GameState base = newTestGame();
      final GameState broke = base.copyWith(
        companies: <Company>[
          base.findCompany('c1')!.withPrice(Money.zero),
          base.findCompany('c2')!,
        ],
      );
      expectRejected(
        broke,
        buy('p1', 'c1', 1),
        RejectionCode.companyNotTradable,
      );
    });
  });

  group('selling', () {
    GameState afterP1Buys() {
      // p1 buys 100 c1; p2 and p3 pass; now opportunity 2 and p1 to act.
      GameState s = step(newTestGame(), buy('p1', 'c1', 100));
      s = step(s, pass('p2'));
      s = step(s, pass('p3'));
      expect(s.currentPlayerId, 'p1');
      return s;
    }

    test('moves shares back to the bank and cash to the player', () {
      final GameState before = afterP1Buys();
      final GameState after = step(before, sell('p1', 'c1', 40));
      final Player p1 = after.findPlayer('p1')!;

      expect(p1.sharesOf('c1'), 60);
      expect(p1.cash, before.findPlayer('p1')!.cash + Money.rupees(4000));
      expect(after.availableShares('c1'), 940);
      expect(after.trades.last.type, TradeType.sell);
      expect(after.trades.last.total, Money.rupees(4000));
    });

    test('selling everything removes the holding entry', () {
      final GameState after = step(afterP1Buys(), sell('p1', 'c1', 100));
      expect(after.findPlayer('p1')!.holdings.containsKey('c1'), isFalse);
    });

    test('rejects selling shares the player does not own', () {
      expectRejected(
        afterP1Buys(),
        sell('p1', 'c1', 101),
        RejectionCode.insufficientShares,
      );
      expectRejected(
        afterP1Buys(),
        sell('p1', 'c2', 1),
        RejectionCode.insufficientShares,
      );
    });

    test('rejects bad quantity and unknown company', () {
      expectRejected(
        afterP1Buys(),
        sell('p1', 'c1', 0),
        RejectionCode.invalidQuantity,
      );
      expectRejected(
        afterP1Buys(),
        sell('p1', 'nope', 1),
        RejectionCode.unknownCompany,
      );
    });
  });

  group('authorisation and duplicates', () {
    test('rejects a command from the wrong player', () {
      expectRejected(newTestGame(), buy('p2', 'c1', 1), RejectionCode.notYourTurn);
      expectRejected(newTestGame(), pass('p3'), RejectionCode.notYourTurn);
    });

    test('rejects an unknown player', () {
      expectRejected(newTestGame(), pass('ghost'), RejectionCode.unknownPlayer);
    });

    test('rejects a repeated command id', () {
      final PassTurn first = pass('p1', id: 'same-id');
      final GameState state = step(newTestGame(), first);

      // Even a different, otherwise valid player cannot reuse the id.
      expectRejected(
        state,
        pass('p2', id: 'same-id'),
        RejectionCode.duplicateCommand,
      );
    });

    test('a rejected command changes nothing', () {
      final GameState state = newTestGame();
      final ApplyResult result = GameEngine.apply(state, buy('p2', 'c1', 5));
      expect(result, isA<Rejected>());
      expect(state.trades, isEmpty);
      expect(state.findPlayer('p2')!.cash, state.config.startingCash);
    });

    test('a rejected command can be retried with the same id', () {
      final BuyShares tooMany = BuyShares(
        commandId: 'retry-me',
        playerId: 'p1',
        companyId: 'c1',
        quantity: 5000,
      );
      final GameState state = newTestGame();
      expect(GameEngine.apply(state, tooMany), isA<Rejected>());

      const BuyShares fixed = BuyShares(
        commandId: 'retry-me',
        playerId: 'p1',
        companyId: 'c1',
        quantity: 5,
      );
      expect(GameEngine.apply(state, fixed), isA<Applied>());
    });

    test('trading is closed after the round ends', () {
      final GameState ended = passUntilRoundEnd(newTestGame());
      expect(ended.phase, GamePhase.roundEnd);
      expectRejected(ended, pass('p1'), RejectionCode.wrongPhase);
      expectRejected(ended, buy('p1', 'c1', 1), RejectionCode.wrongPhase);
    });
  });
}
