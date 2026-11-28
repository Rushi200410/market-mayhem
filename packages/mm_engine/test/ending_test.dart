import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'card_helpers.dart';
import 'helpers.dart';

VoteEndGame vote(String playerId, {bool yes = true}) =>
    VoteEndGame(commandId: cid(), playerId: playerId, inFavour: yes);

FinalStanding standingOf(GameState s, String playerId) => s.finalResults!
    .standings
    .firstWhere((FinalStanding f) => f.playerId == playerId);

void main() {
  group('votes needed (more than 50% by default)', () {
    test('2 players: both must agree', () {
      GameState s = newCardGame(players: 2, trades: 3);
      expect(GameEngine.votesNeeded(s), 2);
      s = step(s, vote('p1'));
      expect(s.phase, GamePhase.trading);
      s = step(s, vote('p2'));
      expect(s.phase, GamePhase.finished);
    });

    test('3 players: two votes are enough', () {
      GameState s = newCardGame(players: 3, trades: 3);
      expect(GameEngine.votesNeeded(s), 2);
      s = step(s, vote('p1'));
      expect(s.phase, GamePhase.trading);
      s = step(s, vote('p3'));
      expect(s.phase, GamePhase.finished);
    });

    test('4 players: exactly half is not enough, three are', () {
      GameState s = newCardGame(players: 4, trades: 3);
      expect(GameEngine.votesNeeded(s), 3);
      s = step(s, vote('p1'));
      s = step(s, vote('p2'));
      expect(s.phase, GamePhase.trading);
      s = step(s, vote('p3'));
      expect(s.phase, GamePhase.finished);
    });

    test('the threshold is configurable', () {
      // more than 75% of 4 players = 4 votes
      GameState s = newCardGame(
        players: 4,
        config: const GameConfig(
          tradesPerRound: 3,
          cardsPerPlayer: 0,
          endVotePercent: 75,
        ),
      );
      expect(GameEngine.votesNeeded(s), 4);
      s = step(s, vote('p1'));
      s = step(s, vote('p2'));
      s = step(s, vote('p3'));
      expect(s.phase, GamePhase.trading);
      s = step(s, vote('p4'));
      expect(s.phase, GamePhase.finished);
    });
  });

  group('voting', () {
    test('a vote can be taken back', () {
      GameState s = newCardGame(players: 3, trades: 3);
      s = step(s, vote('p1'));
      expect(s.endVotes, <String>{'p1'});
      s = step(s, vote('p1', yes: false));
      expect(s.endVotes, isEmpty);

      // one fresh vote out of three is still not enough
      s = step(s, vote('p2'));
      expect(s.phase, GamePhase.trading);
    });

    test('repeating the same vote is rejected', () {
      GameState s = newCardGame(players: 3, trades: 3);
      expectRejected(s, vote('p1', yes: false), RejectionCode.alreadyVoted);
      s = step(s, vote('p1'));
      expectRejected(s, vote('p1'), RejectionCode.alreadyVoted);
    });

    test('voting does not use up an opportunity', () {
      GameState s = newCardGame(players: 3, trades: 3);
      expect(s.currentPlayerId, 'p1');
      s = step(s, vote('p2'));
      expect(s.currentPlayerId, 'p1');
      expect(s.trades, isEmpty);
    });

    test('voting works at round end too', () {
      GameState s = passUntilRoundEnd(newCardGame(players: 3));
      s = step(s, vote('p1'));
      s = step(s, vote('p2'));
      expect(s.phase, GamePhase.finished);
    });

    test('the event reports how many votes are needed', () {
      final GameState s = newCardGame(players: 4, trades: 3);
      final Applied result = stepFull(s, vote('p1'));
      final EndVoteChanged e = result.events.whereType<EndVoteChanged>().single;
      expect(e.playerId, 'p1');
      expect(e.inFavour, isTrue);
      expect(e.votes, 1);
      expect(e.needed, 3);
    });

    test('a player who leaves takes their vote back', () {
      GameState s = newCardGame(players: 4, trades: 3);
      s = step(s, vote('p1'));
      s = step(s, vote('p3'));
      s = step(s, leave('p3'));
      expect(s.endVotes, <String>{'p1'});
      expect(s.phase, GamePhase.trading);
    });

    test('someone leaving can make the existing votes enough', () {
      GameState s = newCardGame(players: 4, trades: 3);
      s = step(s, vote('p1'));
      s = step(s, vote('p2'));
      expect(s.phase, GamePhase.trading); // 2 of 4 is not more than half

      final Applied result = stepFull(s, leave('p4'));
      // 3 players remain, 2 votes are now more than half
      expect(result.state.phase, GamePhase.finished);
      expect(result.events.whereType<GameFinished>(), hasLength(1));
    });

    test('votes are public', () {
      final GameState s = step(newCardGame(players: 3), vote('p2'));
      expect(viewFor(s, 'p1').publicState.endVotes, <String>{'p2'});
    });
  });

  group('finishing the game', () {
    test('trading stops and nothing can be done afterwards', () {
      GameState s = newCardGame(players: 2, trades: 3);
      s = step(s, vote('p1'));
      s = step(s, vote('p2'));

      expect(s.phase, GamePhase.finished);
      expect(s.finalResults, isNotNull);
      expectRejected(s, pass('p1'), RejectionCode.wrongPhase);
      expectRejected(s, vote('p1', yes: false), RejectionCode.wrongPhase);
    });

    test('the round in progress is calculated first', () {
      GameState s = newCardGame(
        trades: 3,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[up('a', 'c1', 25)],
          'p2': <GameCard>[],
        },
      );
      s = step(s, buy('p1', 'c1', 100)); // ₹10,000

      s = step(s, vote('p1'));
      final Applied end = stepFull(s, vote('p2'));
      final GameState after = end.state;

      expect(after.findCompany('c1')!.price, Money.rupees(125));
      expect(after.roundResolved, isTrue);
      expect(end.events.whereType<RoundResolved>(), hasLength(1));
      expect(end.events.whereType<TradingClosed>(), hasLength(1));
      expect(end.events.whereType<GameFinished>(), hasLength(1));
    });

    test('Chairmen who did not choose get an automatic cancellation', () {
      GameState s = newCardGame(
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[],
          'p2': <GameCard>[down('b', 'c1', 30)],
        },
      );
      s = step(s, buy('p1', 'c1', 510));
      s = step(s, pass('p2'));
      expect(s.phase, GamePhase.roundEnd);

      s = step(s, vote('p1'));
      s = step(s, vote('p2'));
      expect(s.findCompany('c1')!.price, Money.rupees(100));
      expect(s.lastSummary!.resultFor('c1')!.cancelledCardId, 'b');
    });

    test('the standings are ranked by net worth and the winner is declared',
        () {
      GameState s = newCardGame(
        players: 3,
        trades: 3,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[],
          'p2': <GameCard>[up('a', 'c1', 25)],
          'p3': <GameCard>[],
        },
      );
      s = step(s, buy('p1', 'c1', 100));
      s = step(s, vote('p1'));
      s = step(s, vote('p2'));

      final FinalResults r = s.finalResults!;
      expect(r.winnerIds, <String>['p1']);
      expect(r.standings.map((FinalStanding f) => f.playerId),
          <String>['p1', 'p2', 'p3']);
      expect(r.standings.map((FinalStanding f) => f.rank), <int>[1, 2, 2]);

      final FinalStanding p1 = standingOf(s, 'p1');
      expect(p1.cash, Money.rupees(90000));
      expect(p1.sharesValue, Money.rupees(12500));
      expect(p1.liabilities, Money.zero);
      expect(p1.netWorth, Money.rupees(102500));
      expect(p1.profitLoss, Money.rupees(2500));
      expect(standingOf(s, 'p3').profitLoss, Money.zero);
    });

    test('equal net worth gives joint winners', () {
      GameState s = newCardGame(players: 2, trades: 3);
      s = step(s, vote('p1'));
      s = step(s, vote('p2'));
      expect(s.finalResults!.winnerIds, <String>['p1', 'p2']);
    });

    test('liabilities are subtracted', () {
      GameState s = newCardGame(
        trades: 3,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('ln', ActionKind.loanOnStock)],
          'p2': <GameCard>[],
        },
      );
      s = step(s, buy('p1', 'c1', 100));
      s = step(s, pass('p2'));
      s = step(s, play('p1', 'ln', company: 'c1', quantity: 100));
      s = step(s, vote('p1'));
      s = step(s, vote('p2'));

      // Ending the game calculates the round first, which adds 10% interest:
      // 95,000 cash + 10,000 shares - 5,500 owed = 99,500
      final FinalStanding p1 = standingOf(s, 'p1');
      expect(p1.liabilities, Money.rupees(5500));
      expect(p1.netWorth, Money.rupees(99500));
    });

    test('a finalization haircut reduces the value of remaining shares', () {
      GameState s = newCardGame(
        config: const GameConfig(
          tradesPerRound: 1,
          cardsPerPlayer: 0,
          finalizationHaircutBp: 1000,
        ),
      );
      s = step(s, buy('p1', 'c1', 100)); // ₹10,000 of shares
      s = step(s, pass('p2'));
      s = step(s, vote('p1'));
      s = step(s, vote('p2'));

      final FinalStanding p1 = standingOf(s, 'p1');
      expect(p1.sharesValue, Money.rupees(9000));
      expect(p1.netWorth, Money.rupees(99000));
      expect(s.finalResults!.winnerIds, <String>['p2']);
    });

    test('players who left keep their snapshot and stay on the board', () {
      GameState s = newCardGame(players: 3, trades: 3);
      s = step(s, buy('p1', 'c1', 100));
      s = s.copyWith(companies: <Company>[
        s.findCompany('c1')!.withPrice(Money.rupees(150)),
        s.findCompany('c2')!,
      ]);
      s = step(s, leave('p1')); // exits with ₹1,05,000

      s = step(s, vote('p2'));
      s = step(s, vote('p3'));
      expect(s.phase, GamePhase.finished);

      final FinalResults r = s.finalResults!;
      expect(r.standings, hasLength(3));
      expect(r.standings.first.playerId, 'p1');
      expect(r.standings.first.status, PlayerStatus.left);
      expect(r.standings.first.netWorth, Money.rupees(105000));
      expect(r.winnerIds, <String>['p1']);
    });

    test('the end by maximum rounds records final results', () {
      GameState s = passUntilRoundEnd(newCardGame(
        config: const GameConfig(
          tradesPerRound: 1,
          cardsPerPlayer: 0,
          maxRounds: 1,
        ),
      ));
      s = (GameEngine.startNextRound(s) as Applied).state;
      expect(s.phase, GamePhase.finished);
      expect(s.finalResults!.reason, 'Maximum rounds reached.');
      expect(s.finalResults!.round, 1);
    });

    test('the end because players left records final results', () {
      final GameState s = step(newCardGame(players: 2), leave('p2'));
      expect(s.phase, GamePhase.finished);
      expect(s.finalResults!.reason, 'Fewer than two players remain.');
      expect(s.finalResults!.standings, hasLength(2));
    });

    test('the final results are public', () {
      GameState s = newCardGame(players: 2);
      s = step(s, vote('p1'));
      s = step(s, vote('p2'));
      expect(viewFor(s, 'p1').publicState.finalResults, isNotNull);
    });
  });

  group('config', () {
    test('end vote percent and haircut are validated', () {
      expect(const GameConfig(endVotePercent: 100).validate(), isNotEmpty);
      expect(const GameConfig(endVotePercent: -1).validate(), isNotEmpty);
      expect(const GameConfig(endVotePercent: 99).validate(), isEmpty);
      expect(const GameConfig(finalizationHaircutBp: 10001).validate(), isNotEmpty);
      expect(const GameConfig(finalizationHaircutBp: 10000).validate(), isEmpty);
    });
  });
}
