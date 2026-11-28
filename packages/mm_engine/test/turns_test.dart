import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  group('turn order and opportunities', () {
    test('players act in seating order within an opportunity', () {
      GameState s = newTestGame(players: 3, trades: 2);
      expect(s.currentPlayerId, 'p1');
      s = step(s, pass('p1'));
      expect(s.currentPlayerId, 'p2');
      s = step(s, pass('p2'));
      expect(s.currentPlayerId, 'p3');
    });

    test('opportunity 2 does not start until everyone finished opportunity 1',
        () {
      GameState s = newTestGame(players: 3, trades: 2);
      s = step(s, pass('p1'));
      s = step(s, pass('p2'));
      expect(s.opportunity, 1);

      final Applied last = stepFull(s, pass('p3'));
      expect(last.state.opportunity, 2);
      expect(last.state.currentPlayerId, 'p1');
      expect(
        last.events.whereType<OpportunityStarted>().single.opportunity,
        2,
      );
    });

    test('a pass counts as a completed opportunity and is recorded', () {
      final GameState s = step(newTestGame(), pass('p1'));
      expect(s.trades.single.type, TradeType.pass);
      expect(s.trades.single.total, Money.zero);
      expect(s.currentPlayerId, 'p2');
    });

    test('trading closes after the last opportunity of the last player', () {
      GameState s = newTestGame(players: 3, trades: 2);
      // opportunity 1
      s = step(s, pass('p1'));
      s = step(s, pass('p2'));
      s = step(s, pass('p3'));
      // opportunity 2
      s = step(s, pass('p1'));
      s = step(s, pass('p2'));
      expect(s.phase, GamePhase.trading);

      final Applied last = stepFull(s, pass('p3'));
      expect(last.state.phase, GamePhase.roundEnd);
      expect(last.state.currentPlayerId, isNull);
      expect(last.events.whereType<TradingClosed>(), hasLength(1));
    });

    test('every player gets exactly tradesPerRound actions per round', () {
      final GameState ended = passUntilRoundEnd(
        newTestGame(players: 4, trades: 3),
      );
      for (final String id in <String>['p1', 'p2', 'p3', 'p4']) {
        expect(ended.trades.where((TradeRecord t) => t.playerId == id), hasLength(3));
      }
      expect(ended.trades, hasLength(12));
    });

    test('trade sequence numbers count up from 1', () {
      final GameState ended = passUntilRoundEnd(newTestGame());
      final List<int> seq = ended.trades.map((TradeRecord t) => t.sequence).toList();
      expect(seq, <int>[for (int i = 1; i <= seq.length; i++) i]);
    });
  });

  group('rounds and rotating starter', () {
    test('cannot start the next round while trading is open', () {
      final ApplyResult r = GameEngine.startNextRound(newTestGame());
      expect(r, isA<Rejected>());
      expect((r as Rejected).code, RejectionCode.wrongPhase);
    });

    test('the starting player rotates every round and wraps around', () {
      GameState s = newTestGame(players: 3, trades: 1);
      expect(s.starterId, 'p1');

      final List<String> starters = <String>[s.starterId];
      for (int i = 0; i < 3; i++) {
        s = passUntilRoundEnd(s);
        s = (GameEngine.startNextRound(s) as Applied).state;
        starters.add(s.starterId);
      }

      expect(starters, <String>['p1', 'p2', 'p3', 'p1']);
      expect(s.round, 4);
    });

    test('a new round resets the opportunity and uses the rotated order', () {
      GameState s = passUntilRoundEnd(newTestGame(players: 3, trades: 2));
      final Applied result = GameEngine.startNextRound(s) as Applied;
      s = result.state;

      expect(s.phase, GamePhase.trading);
      expect(s.round, 2);
      expect(s.opportunity, 1);
      expect(s.turnOrder, <String>['p2', 'p3', 'p1']);
      expect(s.currentPlayerId, 'p2');
      expect(result.events.whereType<RoundStarted>().single.starterId, 'p2');
    });

    test('maxRounds ends the game instead of starting another round', () {
      GameState s = newTestGame(trades: 1, maxRounds: 2);
      s = passUntilRoundEnd(s);
      s = (GameEngine.startNextRound(s) as Applied).state;
      expect(s.round, 2);

      s = passUntilRoundEnd(s);
      final Applied end = GameEngine.startNextRound(s) as Applied;
      expect(end.state.phase, GamePhase.finished);
      expect(end.events.whereType<GameFinished>(), hasLength(1));
      expectRejected(end.state, pass('p1'), RejectionCode.wrongPhase);
    });

    test('holdings and cash carry over between rounds', () {
      GameState s = step(newTestGame(trades: 1), buy('p1', 'c1', 10));
      s = passUntilRoundEnd(s);
      s = (GameEngine.startNextRound(s) as Applied).state;
      expect(s.findPlayer('p1')!.sharesOf('c1'), 10);
      expect(s.trades, hasLength(3));
    });
  });

  group('leaving the game', () {
    test('records net worth and rank, and returns shares to the bank', () {
      GameState s = step(newTestGame(), buy('p1', 'c1', 100));
      // c1 rises to ₹150: p1 holds 100 shares -> +₹5,000.
      s = s.copyWith(companies: <Company>[
        s.findCompany('c1')!.withPrice(Money.rupees(150)),
        s.findCompany('c2')!,
      ]);

      final Applied result = stepFull(s, leave('p1'));
      final GameState after = result.state;
      final Player p1 = after.findPlayer('p1')!;

      expect(p1.status, PlayerStatus.left);
      expect(p1.exitNetWorth, Money.rupees(105000));
      expect(p1.exitRank, 1);
      expect(p1.holdings, isEmpty);
      expect(after.availableShares('c1'), 1000);

      final PlayerLeft event = result.events.whereType<PlayerLeft>().single;
      expect(event.playerId, 'p1');
      expect(event.netWorth, Money.rupees(105000));
      expect(event.rank, 1);
    });

    test("a leaver's snapshot does not change when prices move", () {
      GameState s = step(newTestGame(), buy('p1', 'c1', 100));
      s = s.copyWith(companies: <Company>[
        s.findCompany('c1')!.withPrice(Money.rupees(150)),
        s.findCompany('c2')!,
      ]);
      s = step(s, leave('p1'));
      s = s.copyWith(companies: <Company>[
        s.findCompany('c1')!.withPrice(Money.rupees(300)),
        s.findCompany('c2')!,
      ]);

      expect(netWorthOf(s, s.findPlayer('p1')!), Money.rupees(105000));
    });

    test('a player who left can no longer act', () {
      final GameState s = step(newTestGame(), leave('p3'));
      expectRejected(s, pass('p3'), RejectionCode.playerNotActive);
      expectRejected(s, leave('p3'), RejectionCode.playerNotActive);
    });

    test('the leaver can leave out of turn', () {
      final GameState s = step(newTestGame(), leave('p3'));
      expect(s.turnOrder, <String>['p1', 'p2']);
      expect(s.currentPlayerId, 'p1');
    });

    test('leaving on your own turn passes play to the next player', () {
      GameState s = step(newTestGame(), pass('p1'));
      expect(s.currentPlayerId, 'p2');
      s = step(s, leave('p2'));

      expect(s.turnOrder, <String>['p1', 'p3']);
      expect(s.currentPlayerId, 'p3');
      s = step(s, pass('p3'));
      expect(s.opportunity, 2);
      expect(s.currentPlayerId, 'p1');
    });

    test('an earlier player leaving does not skip or repeat anyone', () {
      GameState s = step(newTestGame(), pass('p1'));
      expect(s.currentPlayerId, 'p2');
      s = step(s, leave('p1'));
      expect(s.currentPlayerId, 'p2');
    });

    test('the last player of an opportunity leaving ends the opportunity', () {
      GameState s = newTestGame(players: 3, trades: 2);
      s = step(s, pass('p1'));
      s = step(s, pass('p2'));
      expect(s.currentPlayerId, 'p3');

      final Applied result = stepFull(s, leave('p3'));
      expect(result.state.opportunity, 2);
      expect(result.state.currentPlayerId, 'p1');
      expect(result.events.whereType<OpportunityStarted>(), hasLength(1));
    });

    test('the last player leaving in the last opportunity closes trading', () {
      GameState s = newTestGame(players: 3, trades: 1);
      s = step(s, pass('p1'));
      s = step(s, pass('p2'));
      final Applied result = stepFull(s, leave('p3'));
      expect(result.state.phase, GamePhase.roundEnd);
    });

    test('the game finishes when fewer than two players remain', () {
      final GameState s = newTestGame(players: 2);
      final Applied result = stepFull(s, leave('p2'));
      expect(result.state.phase, GamePhase.finished);
      expect(result.events.whereType<GameFinished>(), hasLength(1));
      expectRejected(result.state, pass('p1'), RejectionCode.wrongPhase);
    });

    test('rotation skips players who have left', () {
      GameState s = step(newTestGame(players: 3, trades: 1), leave('p2'));
      final List<String> starters = <String>[s.starterId];

      for (int i = 0; i < 3; i++) {
        s = passUntilRoundEnd(s);
        s = (GameEngine.startNextRound(s) as Applied).state;
        starters.add(s.starterId);
      }
      // p1 and p3 remain: p1 -> p3 -> p1 -> p3
      expect(starters, <String>['p1', 'p3', 'p1', 'p3']);
    });

    test('the starter leaving hands the next round to the next active seat', () {
      GameState s = passUntilRoundEnd(newTestGame(players: 3, trades: 1));
      s = step(s, leave('p2'));
      s = (GameEngine.startNextRound(s) as Applied).state;

      // previous starter p1 -> next seat p2 has left -> p3
      expect(s.starterId, 'p3');
      expect(s.turnOrder, <String>['p3', 'p1']);
    });

    test('a leaving starter is skipped when the round advances', () {
      GameState s = passUntilRoundEnd(newTestGame(players: 3, trades: 1));
      s = step(s, leave('p1'));
      s = (GameEngine.startNextRound(s) as Applied).state;

      expect(s.starterId, 'p2');
      expect(s.turnOrder, <String>['p2', 'p3']);
    });
  });
}
