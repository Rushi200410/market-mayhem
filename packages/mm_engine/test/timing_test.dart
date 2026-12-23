import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'card_helpers.dart';
import 'helpers.dart';

const GameConfig strict = GameConfig(
  tradesPerRound: 1,
  cardsPerPlayer: 0,
  rules: ActionRules(strictTiming: true),
);

/// p1 and p2 both pass: the game is now in the round-end window.
GameState roundEndWith(Map<String, List<GameCard>> hands,
    {GameConfig config = strict}) {
  GameState s = newCardGame(config: config, hands: hands);
  s = step(s, pass('p1'));
  s = step(s, pass('p2'));
  expect(s.phase, GamePhase.roundEnd);
  return s;
}

Money priceOf(GameState s, String id) => s.findCompany(id)!.price;

void main() {
  group('action card timing', () {
    test('every kind has a timing', () {
      expect(ActionKind.loanOnStock.timing, ActionTiming.yourTurn);
      expect(ActionKind.dividend.timing, ActionTiming.yourTurn);
      expect(ActionKind.rightsIssue.timing, ActionTiming.yourTurn);
      expect(ActionKind.fraud.timing, ActionTiming.roundEnd);
      expect(ActionKind.currencyUp.timing, ActionTiming.roundEnd);
      expect(ActionKind.priceRewind.timing, ActionTiming.roundEnd);
    });

    test('strict: a round-end card cannot be played on your turn', () {
      final GameState s = newCardGame(config: strict, hands: <String, List<GameCard>>{
        'p1': <GameCard>[act('fr', ActionKind.fraud)],
        'p2': <GameCard>[],
      });
      expectRejected(s, play('p1', 'fr', company: 'c1'), RejectionCode.wrongPhase);
    });

    test('not strict: the old behaviour still works', () {
      final GameState s = newCardGame(
        config: const GameConfig(tradesPerRound: 1, cardsPerPlayer: 0),
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('fr', ActionKind.fraud)],
          'p2': <GameCard>[],
        },
      );
      expect(GameEngine.apply(s, play('p1', 'fr', company: 'c1')), isA<Applied>());
    });

    test('a round-end card can be played in the round-end window', () {
      final GameState end = roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[act('fr', ActionKind.fraud)],
        'p2': <GameCard>[],
      });
      final Applied r = stepFull(end, play('p1', 'fr', company: 'c1'));
      expect(r.state.phase, GamePhase.roundEnd);
      expect(r.state.pendingActions.single.kind, ActionKind.fraud);
      expect(r.state.hands['p1'], isEmpty);
      // It does not use up a turn or move the game on.
      final GameState after = resolved(r.state);
      expect(priceOf(after, 'c1'), Money.rupees(90));
    });

    test('a turn card cannot be played in the round-end window', () {
      final GameState end = roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[act('dv', ActionKind.dividend)],
        'p2': <GameCard>[],
      });
      expectRejected(end, play('p1', 'dv', company: 'c1'), RejectionCode.wrongPhase);
    });

    test('any player may play in the window, not just one', () {
      final GameState end = roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[act('cu', ActionKind.currencyUp)],
        'p2': <GameCard>[act('fr', ActionKind.fraud)],
      });
      GameState s = step(end, play('p2', 'fr', company: 'c1'));
      final Money before = s.findPlayer('p1')!.cash;
      s = step(s, play('p1', 'cu'));
      expect(s.findPlayer('p1')!.cash > before, isTrue);
    });

    test('nothing can be played after prices are calculated', () {
      final GameState end = roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[act('fr', ActionKind.fraud)],
        'p2': <GameCard>[],
      });
      final GameState after = resolved(end);
      expectRejected(after, play('p1', 'fr', company: 'c1'), RejectionCode.wrongPhase);
    });
  });

  group('Price Rewind', () {
    test('undoes the whole move of a company', () {
      final GameState end = roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[act('rw', ActionKind.priceRewind), down('d', 'c1', 40)],
        'p2': <GameCard>[up('u', 'c1', 30)],
      });
      final GameState played = step(end, play('p1', 'rw', company: 'c1'));
      final GameState after = resolved(played);
      expect(priceOf(after, 'c1'), Money.rupees(100));
      final CompanyRoundResult r = after.lastSummary!.resultFor('c1')!;
      expect(r.circuitNote, contains('Price Rewind'));
    });

    test('leaves other companies alone', () {
      final GameState end = roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[act('rw', ActionKind.priceRewind), up('u', 'c2', 50)],
        'p2': <GameCard>[],
      });
      final GameState after =
          resolved(step(end, play('p1', 'rw', company: 'c1')));
      expect(priceOf(after, 'c2'), Money.rupees(550));
    });

    test('needs a company', () {
      final GameState end = roundEndWith(<String, List<GameCard>>{
        'p1': <GameCard>[act('rw', ActionKind.priceRewind)],
        'p2': <GameCard>[],
      });
      expectRejected(end, play('p1', 'rw'), RejectionCode.missingParameter);
    });
  });

  group('saving the rule', () {
    test('strictTiming survives the save format', () {
      final GameState s = newCardGame(config: strict);
      final GameState back = Codec.saveFromJson(Codec.saveToJson(s));
      expect(back.config.rules.strictTiming, isTrue);
    });
  });
}
