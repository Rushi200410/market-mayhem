import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'card_helpers.dart';
import 'helpers.dart';

/// Two players, one opportunity each. Returns the state at round end.
GameState roundEndWith(
  Map<String, List<GameCard>> hands, {
  GameConfig? config,
  List<Company>? companies,
}) =>
    passUntilRoundEnd(
      newCardGame(hands: hands, config: config, companies: companies),
    );

Money priceOf(GameState s, String id) => s.findCompany(id)!.price;

void main() {
  group('price calculation', () {
    test('adds up positive and negative cards from all players', () {
      final GameState end = roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[up('a', 'c1', 30), down('b', 'c1', 10)],
        'p2': <GameCard>[up('c', 'c1', 5)],
      });
      final GameState after = resolved(end);

      // 100 + 30 - 10 + 5
      expect(priceOf(after, 'c1'), Money.rupees(125));

      final CompanyRoundResult r = after.lastSummary!.resultFor('c1')!;
      expect(r.priceBefore, Money.rupees(100));
      expect(r.priceAfter, Money.rupees(125));
      expect(r.positiveTotal, Money.rupees(35));
      expect(r.negativeTotal, Money.rupees(-10));
      expect(r.change, Money.rupees(25));
      expect(r.effects, hasLength(3));
    });

    test('a company with no cards keeps its price but gets a history entry', () {
      final GameState after = resolved(roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[up('a', 'c1', 25)],
        'p2': <GameCard>[],
      }));

      expect(after.findCompany('c1')!.priceHistory, <Money>[
        Money.rupees(100),
        Money.rupees(125),
      ]);
      expect(after.findCompany('c2')!.priceHistory, <Money>[
        Money.rupees(500),
        Money.rupees(500),
      ]);
    });

    test('cards are grouped by company and revealed by player', () {
      final GameState after = resolved(roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[up('a', 'c1', 10), up('b', 'c2', 50)],
        'p2': <GameCard>[down('c', 'c1', 4)],
      }));
      final RoundSummary summary = after.lastSummary!;

      expect(summary.revealedByPlayer.keys, <String>['p1', 'p2']);
      expect(ids(summary.revealedByPlayer['p1']!), <String>['a', 'b']);
      expect(priceOf(after, 'c1'), Money.rupees(106));
      expect(priceOf(after, 'c2'), Money.rupees(550));
      expect(summary.resultFor('c1')!.effects, hasLength(2));
      expect(summary.resultFor('c2')!.effects, hasLength(1));
    });

    test('market-wide cards move every company by a percentage', () {
      final GameState bull = resolved(roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[market('m', 1000)],
        'p2': <GameCard>[],
      }));
      expect(priceOf(bull, 'c1'), Money.rupees(110));
      expect(priceOf(bull, 'c2'), Money.rupees(550));

      final GameState bear = resolved(roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[market('m', -500)],
        'p2': <GameCard>[],
      }));
      expect(priceOf(bear, 'c1'), Money.rupees(95));
      expect(priceOf(bear, 'c2'), Money.rupees(475));
    });

    test('revealed passive cards are discarded; action cards stay in hand', () {
      final GameState after = resolved(roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[up('a', 'c1', 5), act('keep', ActionKind.dividend)],
        'p2': <GameCard>[down('b', 'c1', 5)],
      }));

      expect(ids(after.hands['p1']!), <String>['keep']);
      expect(after.hands['p2'], isEmpty);
      expect(ids(after.discard), <String>['a', 'b']);
    });

    test('net worth in the summary uses the new prices', () {
      GameState s = newCardGame(
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[],
          'p2': <GameCard>[up('a', 'c1', 25)],
        },
      );
      s = step(s, buy('p1', 'c1', 100)); // ₹10,000
      s = step(s, pass('p2'));
      final GameState after = resolved(s);

      // p1: 90,000 cash + 100 shares * ₹125
      expect(after.lastSummary!.netWorths['p1'], Money.rupees(102500));
      expect(after.lastSummary!.netWorths['p2'], Money.rupees(100000));
    });

    test('resolving needs the round-end phase and works only once', () {
      final GameState trading = newCardGame();
      final ApplyResult early = RoundResolver.resolve(trading);
      expect(early, isA<Rejected>());
      expect((early as Rejected).code, RejectionCode.wrongPhase);

      final GameState after = resolved(passUntilRoundEnd(trading));
      final ApplyResult twice = RoundResolver.resolve(after);
      expect((twice as Rejected).code, RejectionCode.roundAlreadyResolved);
    });

    test('startNextRound calculates the prices first if needed', () {
      final GameState end = roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[up('a', 'c1', 10)],
        'p2': <GameCard>[],
      });
      final Applied result = GameEngine.startNextRound(end) as Applied;

      expect(priceOf(result.state, 'c1'), Money.rupees(110));
      expect(result.state.round, 2);
      expect(result.state.roundResolved, isFalse);
      expect(result.events.whereType<RoundResolved>(), hasLength(1));
      expect(result.events.whereType<RoundStarted>(), hasLength(1));
    });

    test('startNextRound after resolving does not calculate twice', () {
      final GameState end = roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[up('a', 'c1', 10)],
        'p2': <GameCard>[],
      });
      final GameState calculated = resolved(end);
      final Applied result = GameEngine.startNextRound(calculated) as Applied;

      expect(priceOf(result.state, 'c1'), Money.rupees(110));
      expect(result.events.whereType<RoundResolved>(), isEmpty);
    });

    test('new cards are dealt for the next round', () {
      final List<GameCard> deck = <GameCard>[
        for (int i = 1; i <= 8; i++) up('d$i', 'c1', 1),
      ];
      GameState s = newCardGame(
        config: const GameConfig(tradesPerRound: 1, cardsPerPlayer: 2),
        deck: deck,
      );
      expect(s.deck, hasLength(4));

      s = passUntilRoundEnd(s);
      s = (GameEngine.startNextRound(s) as Applied).state;

      expect(s.hands['p1'], hasLength(2));
      expect(s.hands['p2'], hasLength(2));
      expect(s.deck, isEmpty);
      expect(s.discard, hasLength(4));
    });

    test('the same calculation always gives the same result', () {
      GameState build() => roundEndWith(<String, List<GameCard>>{
            'p1': <GameCard>[up('a', 'c1', 7), market('m', -300)],
            'p2': <GameCard>[down('b', 'c2', 33)],
          });
      final GameState a = resolved(build());
      final GameState b = resolved(build());
      for (final String id in <String>['c1', 'c2']) {
        expect(priceOf(a, id), priceOf(b, id));
      }
    });
  });

  group('Chairman cancellation', () {
    /// p1 buys 510 of c1 (51%) and so is Chairman; p2 passes.
    /// p1 holds +20; p2 holds -30 and -10.
    GameState chairmanRound() {
      GameState s = newCardGame(
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[up('a', 'c1', 20)],
          'p2': <GameCard>[down('b', 'c1', 30), down('d', 'c1', 10)],
        },
      );
      s = step(s, buy('p1', 'c1', 510));
      s = step(s, pass('p2'));
      expect(s.phase, GamePhase.roundEnd);
      return s;
    }

    test('without a cancellation every card counts', () {
      expect(priceOf(resolved(chairmanRound()), 'c1'), Money.rupees(80));
    });

    test('the Chairman cancels one negative card', () {
      GameState s = chairmanRound();
      final Applied result = stepFull(s, cancelCard('p1', 'c1', 'b'));
      s = result.state;
      expect(result.events.whereType<ChairmanCancelled>(), hasLength(1));
      expect(s.cancellations, <String, String>{'c1': 'b'});

      s = resolved(s);
      // 100 + 20 - 10 (the -30 card was cancelled)
      expect(priceOf(s, 'c1'), Money.rupees(110));

      final CompanyRoundResult r = s.lastSummary!.resultFor('c1')!;
      expect(r.cancelledCardId, 'b');
      expect(
        r.effects.firstWhere((CardEffect e) => e.cardId == 'b').cancelled,
        isTrue,
      );
      expect(r.negativeTotal, Money.rupees(-10));
      expect(s.cancellations, isEmpty); // cleared for the next round
    });

    test('the greatest negative card is highlighted', () {
      final CardEffect? worst =
          RoundResolver.greatestNegativeEffect(chairmanRound(), 'c1');
      expect(worst!.cardId, 'b');
      expect(worst.amount, Money.rupees(-30));
      expect(
        RoundResolver.greatestNegativeEffect(chairmanRound(), 'c2'),
        isNull,
      );
    });

    test('a market-wide bearish card counts as a negative card too', () {
      GameState s = newCardGame(
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[],
          'p2': <GameCard>[market('bear', -1000), down('small', 'c1', 2)],
        },
      );
      s = step(s, buy('p1', 'c1', 510));
      s = step(s, pass('p2'));

      // -10% of ₹100 = -₹10, bigger than the -₹2 card
      expect(RoundResolver.greatestNegativeEffect(s, 'c1')!.cardId, 'bear');

      s = step(s, cancelCard('p1', 'c1', 'bear'));
      s = resolved(s);
      expect(priceOf(s, 'c1'), Money.rupees(98));
      // The cancellation only protects the Chairman's company.
      expect(priceOf(s, 'c2'), Money.rupees(450));
    });

    test('autoChairman cancels the greatest negative card', () {
      final GameState s = resolved(chairmanRound(), autoChairman: true);
      expect(priceOf(s, 'c1'), Money.rupees(110));
      expect(s.lastSummary!.resultFor('c1')!.cancelledCardId, 'b');
    });

    test('autoChairman does nothing for a company without a Chairman', () {
      final GameState s = resolved(
        roundEndWith(<String, List<GameCard>>{
          'p1': <GameCard>[],
          'p2': <GameCard>[down('b', 'c1', 30)],
        }),
        autoChairman: true,
      );
      expect(priceOf(s, 'c1'), Money.rupees(70));
    });

    test('only the Chairman can cancel', () {
      expectRejected(
        chairmanRound(),
        cancelCard('p2', 'c1', 'b'),
        RejectionCode.notChairman,
      );
    });

    test('only a negative card affecting the company can be cancelled', () {
      final GameState s = chairmanRound();
      expectRejected(s, cancelCard('p1', 'c1', 'a'), RejectionCode.cardNotEligible);
      expectRejected(
        s,
        cancelCard('p1', 'c1', 'nope'),
        RejectionCode.cardNotEligible,
      );
    });

    test('only one card per company per round', () {
      final GameState s = step(chairmanRound(), cancelCard('p1', 'c1', 'b'));
      expectRejected(
        s,
        cancelCard('p1', 'c1', 'd'),
        RejectionCode.alreadyCancelled,
      );
    });

    test('an unknown company is rejected', () {
      expectRejected(
        chairmanRound(),
        cancelCard('p1', 'zzz', 'b'),
        RejectionCode.unknownCompany,
      );
    });

    test('cancelling is only possible at the end of the round', () {
      final GameState trading = newCardGame();
      expectRejected(
        trading,
        cancelCard('p1', 'c1', 'b'),
        RejectionCode.wrongPhase,
      );
    });

    test('cancelling is not possible after the prices are calculated', () {
      final GameState after = resolved(chairmanRound());
      expectRejected(
        after,
        cancelCard('p1', 'c1', 'b'),
        RejectionCode.roundAlreadyResolved,
      );
    });

    test('losing the 51% before the round ends removes the right', () {
      // p1 sells below the line during round 1's later opportunity.
      GameState s = newCardGame(
        trades: 2,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[],
          'p2': <GameCard>[down('b', 'c1', 30)],
        },
      );
      s = step(s, buy('p1', 'c1', 510));
      s = step(s, pass('p2'));
      s = step(s, sell('p1', 'c1', 10));
      s = step(s, pass('p2'));

      expect(s.phase, GamePhase.roundEnd);
      expectRejected(s, cancelCard('p1', 'c1', 'b'), RejectionCode.notChairman);
    });
  });

  group('circuit filters, fraud and the order of steps', () {
    /// p1 plays [first] on c1 in the single opportunity, p2 plays [second]
    /// (or passes). [extra] cards stay in p1's hand and are revealed.
    GameState playedRound({
      required GameCard first,
      GameCard? second,
      List<GameCard> p1Extra = const <GameCard>[],
      List<GameCard> p2Extra = const <GameCard>[],
      GameConfig? config,
    }) {
      GameState s = newCardGame(
        config: config,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[first, ...p1Extra],
          'p2': <GameCard>[if (second != null) second, ...p2Extra],
        },
      );
      s = step(s, play('p1', first.id, company: 'c1'));
      s = second == null
          ? step(s, pass('p2'))
          : step(s, play('p2', second.id, company: 'c1'));
      expect(s.phase, GamePhase.roundEnd);
      return s;
    }

    test('buyer circuit filter caps a rise at +20%', () {
      final GameState end = playedRound(
        first: act('bf', ActionKind.buyerCircuitFilter),
        p2Extra: <GameCard>[up('a', 'c1', 50)],
      );
      final GameState after = resolved(end);

      expect(priceOf(after, 'c1'), Money.rupees(120));
      final CompanyRoundResult r = after.lastSummary!.resultFor('c1')!;
      expect(r.circuitAdjustment, Money.rupees(-30));
      expect(r.circuitNote, contains('Buyer circuit filter'));
    });

    test('buyer circuit filter does not change a smaller rise', () {
      final GameState after = resolved(playedRound(
        first: act('bf', ActionKind.buyerCircuitFilter),
        p2Extra: <GameCard>[up('a', 'c1', 15)],
      ));
      expect(priceOf(after, 'c1'), Money.rupees(115));
      expect(after.lastSummary!.resultFor('c1')!.circuitAdjustment, Money.zero);
    });

    test('buyer circuit filter does not stop a fall', () {
      final GameState after = resolved(playedRound(
        first: act('bf', ActionKind.buyerCircuitFilter),
        p2Extra: <GameCard>[down('a', 'c1', 50)],
      ));
      expect(priceOf(after, 'c1'), Money.rupees(50));
    });

    test('seller circuit filter limits a fall to -20%', () {
      final GameState after = resolved(playedRound(
        first: act('sf', ActionKind.sellerCircuitFilter),
        p2Extra: <GameCard>[down('a', 'c1', 50)],
      ));
      expect(priceOf(after, 'c1'), Money.rupees(80));
      final CompanyRoundResult r = after.lastSummary!.resultFor('c1')!;
      expect(r.circuitAdjustment, Money.rupees(30));
      expect(r.circuitNote, contains('Seller circuit filter'));
    });

    test('a circuit filter on one company does not touch another', () {
      final GameState after = resolved(playedRound(
        first: act('bf', ActionKind.buyerCircuitFilter),
        p2Extra: <GameCard>[up('a', 'c2', 400)],
      ));
      expect(priceOf(after, 'c2'), Money.rupees(900));
    });

    test('a fraud card lowers the company by 10%', () {
      final GameState after = resolved(playedRound(
        first: act('fr', ActionKind.fraud),
      ));
      expect(priceOf(after, 'c1'), Money.rupees(90));
      expect(after.lastSummary!.resultFor('c1')!.fraudAdjustment, Money.rupees(-10));
    });

    test('two fraud cards stack', () {
      final GameState after = resolved(playedRound(
        first: act('f1', ActionKind.fraud),
        second: act('f2', ActionKind.fraud),
      ));
      expect(priceOf(after, 'c1'), Money.rupees(80));
    });

    test('default order: fraud first, then the circuit filter', () {
      // raw = +50 - 10 = +40, capped at +20
      final GameState after = resolved(playedRound(
        first: act('bf', ActionKind.buyerCircuitFilter),
        second: act('fr', ActionKind.fraud),
        p1Extra: <GameCard>[up('a', 'c1', 50)],
      ));
      expect(priceOf(after, 'c1'), Money.rupees(120));
    });

    test('the order of steps is configurable', () {
      // circuit filter first: +50 capped to +20, then fraud -10 = +10
      final GameState after = resolved(playedRound(
        first: act('bf', ActionKind.buyerCircuitFilter),
        second: act('fr', ActionKind.fraud),
        p1Extra: <GameCard>[up('a', 'c1', 50)],
        config: const GameConfig(
          tradesPerRound: 1,
          cardsPerPlayer: 0,
          roundSteps: <RoundStep>[
            RoundStep.chairmanCancellation,
            RoundStep.circuitFilters,
            RoundStep.fraud,
          ],
        ),
      ));
      expect(priceOf(after, 'c1'), Money.rupees(110));
    });

    test('queued cards are cleared after the round', () {
      final GameState end = playedRound(first: act('fr', ActionKind.fraud));
      expect(end.pendingActions, hasLength(1));
      expect(resolved(end).pendingActions, isEmpty);
    });

    test('config rejects bad step lists', () {
      expect(
        const GameConfig(roundSteps: <RoundStep>[RoundStep.fraud]).validate(),
        isNotEmpty,
      );
      expect(
        const GameConfig(roundSteps: <RoundStep>[
          RoundStep.fraud,
          RoundStep.fraud,
          RoundStep.circuitFilters,
        ]).validate(),
        isNotEmpty,
      );
      expect(
        const GameConfig(roundSteps: <RoundStep>[
          RoundStep.circuitFilters,
          RoundStep.fraud,
          RoundStep.chairmanCancellation,
        ]).validate(),
        isNotEmpty,
      );
      expect(
        const GameConfig(roundSteps: <RoundStep>[
          RoundStep.fraud,
          RoundStep.chairmanCancellation,
          RoundStep.circuitFilters,
        ]).validate(),
        isEmpty,
      );
    });
  });

  group('company limits and bankruptcy', () {
    test('the maximum price is enforced', () {
      final GameState after = resolved(roundEndWith(
        <String, List<GameCard>>{
          'p1': <GameCard>[up('a', 'c1', 50)],
          'p2': <GameCard>[],
        },
        companies: <Company>[limitedCompany(max: 110)],
      ));
      expect(priceOf(after, 'c1'), Money.rupees(110));
      final CompanyRoundResult r = after.lastSummary!.resultFor('c1')!;
      expect(r.hitMax, isTrue);
      expect(r.limitAdjustment, Money.rupees(-40));
    });

    test('the minimum price is enforced', () {
      final GameState after = resolved(roundEndWith(
        <String, List<GameCard>>{
          'p1': <GameCard>[down('a', 'c1', 30)],
          'p2': <GameCard>[],
        },
        companies: <Company>[limitedCompany(min: 90)],
      ));
      expect(priceOf(after, 'c1'), Money.rupees(90));
      final CompanyRoundResult r = after.lastSummary!.resultFor('c1')!;
      expect(r.hitMin, isTrue);
      expect(r.limitAdjustment, Money.rupees(20));
      expect(after.findCompany('c1')!.bankrupt, isFalse);
    });

    test('a company with minimum zero goes bankrupt at zero', () {
      GameState s = newCardGame(
        companies: <Company>[limitedCompany(min: 0)],
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[],
          'p2': <GameCard>[down('a', 'c1', 150)],
        },
      );
      s = step(s, buy('p1', 'c1', 100)); // ₹10,000
      s = step(s, pass('p2'));
      final Applied result = RoundResolver.resolve(s) as Applied;
      final GameState after = result.state;

      expect(after.findCompany('c1')!.price, Money.zero);
      expect(after.findCompany('c1')!.bankrupt, isTrue);
      expect(after.lastSummary!.resultFor('c1')!.bankrupt, isTrue);
      expect(result.events.whereType<CompanyBankrupt>(), hasLength(1));

      // The shares are worthless: p1 lost the ₹10,000 they paid.
      expect(
        netWorthOf(after, after.findPlayer('p1')!),
        Money.rupees(90000),
      );
    });

    test('a bankrupt company cannot be traded and stays at zero', () {
      GameState s = newCardGame(
        companies: <Company>[limitedCompany(min: 0)],
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[],
          'p2': <GameCard>[down('a', 'c1', 150)],
        },
      );
      s = step(s, pass('p1'));
      s = step(s, pass('p2'));
      s = (GameEngine.startNextRound(s) as Applied).state;

      expect(s.findCompany('c1')!.bankrupt, isTrue);
      expectRejected(
        s,
        buy(s.currentPlayerId!, 'c1', 1),
        RejectionCode.companyNotTradable,
      );

      // A positive card in a later round does not revive it.
      s = s.copyWith(hands: <String, List<GameCard>>{
        'p1': <GameCard>[up('later', 'c1', 50)],
        'p2': <GameCard>[],
      });
      s = passUntilRoundEnd(s);
      s = resolved(s);
      expect(s.findCompany('c1')!.price, Money.zero);
    });
  });
}
