import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'card_helpers.dart';
import 'helpers.dart';

Money cashOf(GameState s, String playerId) => s.findPlayer(playerId)!.cash;

void main() {
  group('playing an action card (general rules)', () {
    GameState withCard(GameCard card, {int players = 2, int trades = 2}) =>
        newCardGame(
          players: players,
          trades: trades,
          hands: <String, List<GameCard>>{
            'p1': <GameCard>[card],
            'p2': <GameCard>[],
            'p3': <GameCard>[],
          }..removeWhere((String id, _) => int.parse(id.substring(1)) > players),
        );

    test('uses up the opportunity, is recorded and moves to the discard', () {
      final GameState s = withCard(act('cu', ActionKind.currencyUp));
      final Applied result = stepFull(s, play('p1', 'cu'));
      final GameState after = result.state;

      expect(after.currentPlayerId, 'p2');
      expect(after.hands['p1'], isEmpty);
      expect(ids(after.discard), <String>['cu']);
      expect(after.trades.single.type, TradeType.action);
      expect(after.trades.single.playerId, 'p1');
      expect(result.events.whereType<ActionPlayed>().single.kind,
          ActionKind.currencyUp);
    });

    test('the card must be in the player\'s hand', () {
      final GameState s = withCard(act('cu', ActionKind.currencyUp));
      expectRejected(s, play('p1', 'other'), RejectionCode.cardNotInHand);
    });

    test('another player\'s card cannot be played', () {
      final GameState s = withCard(act('cu', ActionKind.currencyUp));
      // p1 holds it; it is p1's turn, but p2 tries.
      expectRejected(s, play('p2', 'cu'), RejectionCode.notYourTurn);
    });

    test('only on your own turn', () {
      GameState s = newCardGame(
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[],
          'p2': <GameCard>[act('cu', ActionKind.currencyUp)],
        },
      );
      expectRejected(s, play('p2', 'cu'), RejectionCode.notYourTurn);
      s = step(s, pass('p1'));
      expect(GameEngine.apply(s, play('p2', 'cu')), isA<Applied>());
    });

    test('a passive card cannot be played as an action', () {
      final GameState s = newCardGame(
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[up('a', 'c1', 5)],
          'p2': <GameCard>[],
        },
      );
      expectRejected(s, play('p1', 'a'), RejectionCode.notActionCard);
    });

    test('not allowed when trading is closed', () {
      // A turn card (dividend) cannot be played once trading is closed.
      // Round-end cards can; see timing_test.dart.
      final GameState end = passUntilRoundEnd(withCard(
        act('dv', ActionKind.dividend),
        trades: 1,
      ));
      expectRejected(
          end, play('p1', 'dv', company: 'c1'), RejectionCode.wrongPhase);
    });

    test('a rejected card stays in the hand', () {
      final GameState s = withCard(act('dv', ActionKind.dividend));
      expectRejected(s, play('p1', 'dv'), RejectionCode.missingParameter);
      expect(ids(s.hands['p1']!), <String>['dv']);
    });

    test('the same command id cannot be used twice', () {
      final GameState s = withCard(act('cu', ActionKind.currencyUp));
      final PlayActionCard cmd = PlayActionCard(
        commandId: 'once',
        playerId: 'p1',
        cardId: 'cu',
      );
      final GameState after = step(s, cmd);
      expectRejected(after, cmd, RejectionCode.duplicateCommand);
    });
  });

  group('Currency +10% and -10%', () {
    GameState game(ActionKind kind, {int players = 3}) => newCardGame(
          players: players,
          trades: 2,
          hands: <String, List<GameCard>>{
            'p1': <GameCard>[act('x', kind)],
            'p2': <GameCard>[],
            'p3': <GameCard>[],
          }..removeWhere((String id, _) => int.parse(id.substring(1)) > players),
        );

    test('Currency +10% raises the player\'s own cash by 10%', () {
      final GameState after =
          step(game(ActionKind.currencyUp), play('p1', 'x'));
      expect(cashOf(after, 'p1'), Money.rupees(110000));
      expect(cashOf(after, 'p2'), Money.rupees(100000));
      expect(netWorthOf(after, after.findPlayer('p1')!), Money.rupees(110000));
    });

    test('Currency -10% hits every other player', () {
      final GameState after =
          step(game(ActionKind.currencyDown), play('p1', 'x'));
      expect(cashOf(after, 'p1'), Money.rupees(100000));
      expect(cashOf(after, 'p2'), Money.rupees(90000));
      expect(cashOf(after, 'p3'), Money.rupees(90000));
    });

    test('Currency -10% can target one player', () {
      final GameState after =
          step(game(ActionKind.currencyDown), play('p1', 'x', target: 'p3'));
      expect(cashOf(after, 'p2'), Money.rupees(100000));
      expect(cashOf(after, 'p3'), Money.rupees(90000));
    });

    test('Currency -10% rejects yourself and unknown players', () {
      final GameState s = game(ActionKind.currencyDown);
      expectRejected(
        s,
        play('p1', 'x', target: 'p1'),
        RejectionCode.invalidTarget,
      );
      expectRejected(
        s,
        play('p1', 'x', target: 'ghost'),
        RejectionCode.invalidTarget,
      );
    });

    test('Currency -10% skips players who have left', () {
      GameState s = game(ActionKind.currencyDown);
      s = step(s, leave('p3'));
      s = step(s, play('p1', 'x'));
      expect(cashOf(s, 'p2'), Money.rupees(90000));
    });

    test('the percentage is configurable', () {
      final GameState s = newCardGame(
        config: const GameConfig(
          tradesPerRound: 2,
          cardsPerPlayer: 0,
          rules: ActionRules(currencyUpBp: 2500),
        ),
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('x', ActionKind.currencyUp)],
          'p2': <GameCard>[],
        },
      );
      expect(cashOf(step(s, play('p1', 'x')), 'p1'), Money.rupees(125000));
    });
  });

  group('Dividend', () {
    /// p1 owns 100 c1, p2 owns 200 c1, then p1 declares a dividend.
    GameState dividendGame() {
      GameState s = newCardGame(
        trades: 2,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('dv', ActionKind.dividend)],
          'p2': <GameCard>[],
        },
      );
      s = step(s, buy('p1', 'c1', 100)); // -₹10,000
      s = step(s, buy('p2', 'c1', 200)); // -₹20,000
      return s;
    }

    test('pays every holder 5% of the value of their shares', () {
      final GameState after =
          step(dividendGame(), play('p1', 'dv', company: 'c1'));

      // p1: 10,000 * 5% = ₹500; p2: 20,000 * 5% = ₹1,000
      expect(cashOf(after, 'p1'), Money.rupees(90500));
      expect(cashOf(after, 'p2'), Money.rupees(81000));
      expect(after.findPlayer('p1')!.dividends, Money.rupees(500));
      expect(after.findPlayer('p2')!.dividends, Money.rupees(1000));
    });

    test('the player must own shares of that company', () {
      final GameState s = dividendGame();
      expectRejected(
        s,
        play('p1', 'dv', company: 'c2'),
        RejectionCode.insufficientShares,
      );
    });

    test('rejects a missing or unknown company', () {
      final GameState s = dividendGame();
      expectRejected(s, play('p1', 'dv'), RejectionCode.missingParameter);
      expectRejected(
        s,
        play('p1', 'dv', company: 'zzz'),
        RejectionCode.unknownCompany,
      );
    });
  });

  group('Rights Issue', () {
    GameState rightsGame({int trades = 2}) {
      GameState s = newCardGame(
        trades: trades,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('ri', ActionKind.rightsIssue)],
          'p2': <GameCard>[],
        },
      );
      s = step(s, buy('p1', 'c1', 100)); // cash 90,000
      s = step(s, pass('p2'));
      return s;
    }

    test('buys extra shares at a 20% discount', () {
      final GameState after = step(
        rightsGame(),
        play('p1', 'ri', company: 'c1', quantity: 50),
      );
      // issue price ₹80 * 50 = ₹4,000
      expect(cashOf(after, 'p1'), Money.rupees(86000));
      expect(after.findPlayer('p1')!.sharesOf('c1'), 150);
      expect(after.trades.last.total, Money.rupees(4000));
      expect(after.trades.last.quantity, 50);
    });

    test('can take up to the number of shares owned, no more', () {
      final GameState s = rightsGame();
      expect(
        GameEngine.apply(s, play('p1', 'ri', company: 'c1', quantity: 100)),
        isA<Applied>(),
      );
      expectRejected(
        s,
        play('p1', 'ri', company: 'c1', quantity: 101),
        RejectionCode.invalidQuantity,
      );
    });

    test('needs a quantity of at least one', () {
      final GameState s = rightsGame();
      expectRejected(
        s,
        play('p1', 'ri', company: 'c1'),
        RejectionCode.invalidQuantity,
      );
      expectRejected(
        s,
        play('p1', 'ri', company: 'c1', quantity: 0),
        RejectionCode.invalidQuantity,
      );
    });

    test('needs enough cash', () {
      // p1 spends nearly everything on c2 first, then tries a rights issue on c1.
      GameState s = newCardGame(
        trades: 3,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('ri', ActionKind.rightsIssue)],
          'p2': <GameCard>[],
        },
      );
      s = step(s, buy('p1', 'c1', 100)); // cash 90,000
      s = step(s, pass('p2'));
      s = step(s, buy('p1', 'c2', 180)); // 90,000 -> 0
      s = step(s, pass('p2'));
      expect(cashOf(s, 'p1'), Money.zero);
      expectRejected(
        s,
        play('p1', 'ri', company: 'c1', quantity: 10),
        RejectionCode.insufficientCash,
      );
    });

    test('needs shares to be available', () {
      GameState s = newCardGame(
        trades: 2,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('ri', ActionKind.rightsIssue)],
          'p2': <GameCard>[],
        },
      );
      s = step(s, buy('p1', 'c1', 100));
      s = step(s, buy('p2', 'c1', 900)); // every share is now owned
      expect(s.availableShares('c1'), 0);
      expectRejected(
        s,
        play('p1', 'ri', company: 'c1', quantity: 1),
        RejectionCode.sharesUnavailable,
      );
    });

    test('rights shares count towards the Chairman threshold', () {
      GameState s = newCardGame(
        trades: 2,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('ri', ActionKind.rightsIssue)],
          'p2': <GameCard>[],
        },
      );
      s = step(s, buy('p1', 'c1', 300));
      s = step(s, pass('p2'));
      expect(chairmanOf(s, 'c1'), isNull);
      s = step(s, play('p1', 'ri', company: 'c1', quantity: 250));
      expect(chairmanOf(s, 'c1'), 'p1'); // 550 of 1000
    });
  });

  group('Loan on Stock Sanctioned', () {
    /// p1 buys 100 c1 (opportunity 1), then plays the loan card in
    /// opportunity 2 pledging [pledge] shares. 3 opportunities per round.
    GameState loanGame({int pledge = 100}) {
      GameState s = newCardGame(
        trades: 3,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('ln', ActionKind.loanOnStock)],
          'p2': <GameCard>[],
        },
      );
      s = step(s, buy('p1', 'c1', 100));
      s = step(s, pass('p2'));
      s = step(s, play('p1', 'ln', company: 'c1', quantity: pledge));
      s = step(s, pass('p2'));
      return s;
    }

    test('lends 50% of the value of the pledged shares', () {
      final GameState s = loanGame();
      final Player p1 = s.findPlayer('p1')!;

      // 100 shares * ₹100 = ₹10,000 -> loan ₹5,000
      expect(p1.cash, Money.rupees(95000));
      expect(p1.loans, hasLength(1));
      final Loan loan = p1.loans.single;
      expect(loan.principal, Money.rupees(5000));
      expect(loan.outstanding, Money.rupees(5000));
      expect(loan.collateralShares, 100);
      expect(loan.companyId, 'c1');
      expect(loan.interestBp, 1000);
      expect(loan.roundTaken, 1);
      expect(p1.pledgedShares('c1'), 100);
    });

    test('net worth is unchanged by taking a loan', () {
      final GameState s = loanGame();
      expect(netWorthOf(s, s.findPlayer('p1')!), Money.rupees(100000));
      expect(s.findPlayer('p1')!.totalLiabilities, Money.rupees(5000));
    });

    test('pledged shares cannot be sold', () {
      final GameState s = loanGame();
      expect(s.currentPlayerId, 'p1');
      expectRejected(
        s,
        sell('p1', 'c1', 1),
        RejectionCode.sharesPledged,
      );
    });

    test('unpledged shares can still be sold', () {
      final GameState s = loanGame(pledge: 60);
      expect(
        GameEngine.apply(s, sell('p1', 'c1', 40)),
        isA<Applied>(),
      );
      expectRejected(s, sell('p1', 'c1', 41), RejectionCode.sharesPledged);
    });

    test('pledged shares still count for Chairman', () {
      GameState s = newCardGame(
        trades: 3,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('ln', ActionKind.loanOnStock)],
          'p2': <GameCard>[],
        },
      );
      s = step(s, buy('p1', 'c1', 510));
      s = step(s, pass('p2'));
      s = step(s, play('p1', 'ln', company: 'c1', quantity: 510));
      expect(chairmanOf(s, 'c1'), 'p1');
    });

    test('cannot pledge more than the unpledged shares owned', () {
      GameState s = newCardGame(
        trades: 3,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('ln', ActionKind.loanOnStock)],
          'p2': <GameCard>[],
        },
      );
      s = step(s, buy('p1', 'c1', 100));
      s = step(s, pass('p2'));
      expectRejected(
        s,
        play('p1', 'ln', company: 'c1', quantity: 101),
        RejectionCode.insufficientShares,
      );
      expectRejected(
        s,
        play('p1', 'ln', company: 'c1'),
        RejectionCode.invalidQuantity,
      );
      expectRejected(
        s,
        play('p1', 'ln', company: 'c2', quantity: 1),
        RejectionCode.insufficientShares,
      );
    });

    test('repaying in parts, then in full, releases the collateral', () {
      GameState s = loanGame();
      final String loanId = s.findPlayer('p1')!.loans.single.id;

      s = step(s, repay('p1', loanId, 2000));
      expect(s.findPlayer('p1')!.loans.single.outstanding, Money.rupees(3000));
      expect(s.findPlayer('p1')!.cash, Money.rupees(93000));
      expect(s.trades.last.type, TradeType.repay);
      // repaying does not use up the opportunity
      expect(s.currentPlayerId, 'p1');
      expectRejected(s, sell('p1', 'c1', 1), RejectionCode.sharesPledged);

      s = step(s, repay('p1', loanId, 3000));
      expect(s.findPlayer('p1')!.loans, isEmpty);
      expect(s.findPlayer('p1')!.cash, Money.rupees(90000));
      expect(GameEngine.apply(s, sell('p1', 'c1', 100)), isA<Applied>());
    });

    test('repayment is validated', () {
      final GameState s = loanGame();
      final String loanId = s.findPlayer('p1')!.loans.single.id;

      expectRejected(
        s,
        repay('p1', loanId, 5001),
        RejectionCode.invalidQuantity,
      );
      expectRejected(s, repay('p1', loanId, 0), RejectionCode.invalidQuantity);
      expectRejected(s, repay('p1', 'nope', 10), RejectionCode.loanNotFound);
      expectRejected(s, repay('p2', loanId, 10), RejectionCode.loanNotFound);
    });

    test('repayment needs the cash', () {
      GameState s = loanGame();
      final String loanId = s.findPlayer('p1')!.loans.single.id;
      final Player p1 = s.findPlayer('p1')!;
      s = s.withPlayer(p1.copyWith(cash: Money.rupees(100)));
      expectRejected(
        s,
        repay('p1', loanId, 200),
        RejectionCode.insufficientCash,
      );
    });

    test('repayment is only possible while trading is open', () {
      final GameState s = loanGame();
      final String loanId = s.findPlayer('p1')!.loans.single.id;
      final GameState end = passUntilRoundEnd(s);
      expectRejected(end, repay('p1', loanId, 10), RejectionCode.wrongPhase);
    });

    test('interest is added at the end of every round', () {
      GameState s = loanGame();
      s = passUntilRoundEnd(s);
      s = (GameEngine.startNextRound(s) as Applied).state;

      // ₹5,000 + 10% = ₹5,500
      expect(s.findPlayer('p1')!.loans.single.outstanding, Money.rupees(5500));
      expect(
        netWorthOf(s, s.findPlayer('p1')!),
        Money.rupees(100000) - Money.rupees(500),
      );
    });

    test('an unpaid loan defaults after three rounds and the shares are seized',
        () {
      GameState s = loanGame();
      final String loanId = s.findPlayer('p1')!.loans.single.id;
      Applied last = Applied(s, const <GameEvent>[]);

      // Round 1 (taken), 2, 3 and 4 each end with interest; at the end of
      // round 4 the loan is 3 rounds old and defaults.
      for (int i = 1; i <= 4; i++) {
        s = passUntilRoundEnd(s);
        last = GameEngine.startNextRound(s) as Applied;
        s = last.state;
        if (i < 4) {
          expect(s.findPlayer('p1')!.loans, hasLength(1), reason: 'round $i');
        }
      }

      final Player p1 = s.findPlayer('p1')!;
      expect(p1.loans, isEmpty);
      expect(p1.sharesOf('c1'), 0);
      expect(p1.liabilities, Money.zero); // collateral covered the debt
      expect(p1.cash, Money.rupees(95000));
      expect(s.availableShares('c1'), 1000);
      expect(s.lastSummary!.defaultedLoanIds, <String>[loanId]);
      expect(last.events.whereType<LoanDefaulted>(), hasLength(1));
      expect(last.events.whereType<LoanDefaulted>().single.seizedShares, 100);
    });

    test('a default leaves a debt when the collateral lost value', () {
      // p1 pledged 100 shares and borrowed ₹5,000 in round 1. By round 4 the
      // price has fallen to ₹10, so the collateral is worth only ₹1,000.
      GameState s = loanGame();
      s = s.copyWith(
        phase: GamePhase.roundEnd,
        round: 4,
        companies: <Company>[
          s.findCompany('c1')!.withPrice(Money.rupees(10)),
          s.findCompany('c2')!,
        ],
      );
      final GameState after = resolved(s);
      final Player p1 = after.findPlayer('p1')!;

      // owed ₹5,000 + 10% = ₹5,500; collateral ₹1,000; shortfall ₹4,500
      expect(p1.loans, isEmpty);
      expect(p1.sharesOf('c1'), 0);
      expect(p1.liabilities, Money.rupees(4500));
      expect(
        netWorthOf(after, p1),
        Money.rupees(95000) - Money.rupees(4500),
      );
    });

    test('a player who leaves takes their loans into the recorded net worth',
        () {
      final GameState s = step(loanGame(), leave('p1'));
      final Player p1 = s.findPlayer('p1')!;
      expect(p1.exitNetWorth, Money.rupees(100000));
      expect(p1.loans, isEmpty);
      expect(s.availableShares('c1'), 1000);
    });
  });

  group('Fraud and circuit filters (queued)', () {
    test('are queued publicly and cost the player their opportunity', () {
      final GameState s = newCardGame(
        trades: 2,
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('fr', ActionKind.fraud)],
          'p2': <GameCard>[],
        },
      );
      final GameState after = step(s, play('p1', 'fr', company: 'c2'));

      expect(after.pendingActions, hasLength(1));
      expect(after.pendingActions.single.kind, ActionKind.fraud);
      expect(after.pendingActions.single.companyId, 'c2');
      expect(after.pendingActions.single.playerId, 'p1');
      expect(after.currentPlayerId, 'p2');

      // Everyone can see which cards are queued.
      expect(viewFor(after, 'p2').publicState.pendingActions, hasLength(1));
    });

    test('need a valid company', () {
      final GameState s = newCardGame(
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('bf', ActionKind.buyerCircuitFilter)],
          'p2': <GameCard>[],
        },
      );
      expectRejected(s, play('p1', 'bf'), RejectionCode.missingParameter);
      expectRejected(
        s,
        play('p1', 'bf', company: 'zzz'),
        RejectionCode.unknownCompany,
      );
    });

    test('cannot target a bankrupt company', () {
      final GameState base = newCardGame(
        companies: <Company>[limitedCompany(min: 0)],
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('fr', ActionKind.fraud)],
          'p2': <GameCard>[],
        },
      );
      final GameState broke = base.copyWith(companies: <Company>[
        base.findCompany('c1')!.withPrice(Money.zero).markBankrupt(),
      ]);
      expectRejected(
        broke,
        play('p1', 'fr', company: 'c1'),
        RejectionCode.companyNotTradable,
      );
    });
  });
}
