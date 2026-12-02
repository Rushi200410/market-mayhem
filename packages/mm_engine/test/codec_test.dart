import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'card_helpers.dart';
import 'helpers.dart';

/// A game with a bit of everything: holdings, a loan, a pending action card,
/// hidden hands, and a resolved round.
GameState _busyGame() {
  GameState g = newCardGame(
    players: 3,
    trades: 2,
    hands: <String, List<GameCard>>{
      'p1': <GameCard>[
        up('p1-up', 'c1', 20),
        down('p1-down', 'c2', 30),
        act('p1-fraud', ActionKind.fraud),
        act('p1-loan', ActionKind.loanOnStock),
        market('p1-mkt', 500),
      ],
      'p2': <GameCard>[down('p2-secret', 'c1', 77)],
      'p3': <GameCard>[up('p3-secret', 'c2', 88)],
    },
  );
  g = step(g, buy('p1', 'c1', 10));
  return g;
}

String _roundTrip(GameState g) {
  final Map<String, dynamic> json = Codec.publicStateToJson(g);
  final GameState back = Codec.publicStateFromJson(Codec.decode(Codec.encode(json)));
  return Codec.encode(Codec.publicStateToJson(back));
}

void main() {
  test('a game state survives a JSON round trip unchanged', () {
    GameState g = newCardGame(
      players: 3,
      trades: 1,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[up('u', 'c1', 20), act('f', ActionKind.fraud)],
        'p2': <GameCard>[down('d', 'c2', 30)],
        'p3': <GameCard>[market('m', 500)],
      },
    );
    g = step(g, buy('p1', 'c1', 10));
    g = step(g, pass('p2'));
    g = step(g, pass('p3'));
    expect(g.phase, GamePhase.roundEnd);
    g = (RoundResolver.resolve(g, autoChairman: true) as Applied).state;

    final String before = Codec.encode(Codec.publicStateToJson(g));
    expect(_roundTrip(g), before);
    expect(g.lastSummary, isNotNull);
  });

  test('a view never contains other players cards or the seed', () {
    final GameState g = _busyGame();
    final String json = Codec.encode(Codec.viewToJson(viewFor(g, 'p1')));
    expect(json.contains('p2-secret'), isFalse);
    expect(json.contains('p3-secret'), isFalse);
    expect(json.contains('p1-up'), isTrue);
  });

  test('a decoded view gives a client a working state', () {
    GameState g = newCardGame(
      players: 2,
      trades: 1,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[up('u', 'c1', 20)],
        'p2': <GameCard>[down('d', 'c1', 50)],
      },
    );
    g = step(g, pass('p1'));
    g = step(g, pass('p2'));
    expect(g.phase, GamePhase.roundEnd);

    final PlayerView sent = Codec.viewFromJson(
      Codec.decode(Codec.encode(Codec.viewToJson(viewFor(g, 'p1')))),
    );
    final GameState client = Codec.stateForViewer(sent);
    final Company c1 = client.findCompany('c1')!;

    // At round end every passive card is revealed, so the client can show the
    // same card effects as the host.
    expect(
      RoundResolver.effectsFor(client, c1).map((CardEffect e) => e.cardId),
      RoundResolver.effectsFor(g, g.findCompany('c1')!)
          .map((CardEffect e) => e.cardId),
    );
    // The client still has no deck.
    expect(client.deck, isEmpty);
  });

  test('during trading a client only holds its own hand', () {
    final GameState g = newCardGame(
      players: 2,
      hands: <String, List<GameCard>>{
        'p1': <GameCard>[up('u', 'c1', 20)],
        'p2': <GameCard>[down('d', 'c1', 50)],
      },
    );
    final PlayerView v = Codec.viewFromJson(
      Codec.decode(Codec.encode(Codec.viewToJson(viewFor(g, 'p1')))),
    );
    final GameState client = Codec.stateForViewer(v);
    expect(client.hands.keys, <String>['p1']);
  });

  test('every command survives a JSON round trip', () {
    final List<Command> commands = <Command>[
      const BuyShares(
          commandId: 'a', playerId: 'p1', companyId: 'c1', quantity: 3),
      const SellShares(
          commandId: 'b', playerId: 'p1', companyId: 'c1', quantity: 2),
      const PassTurn(commandId: 'c', playerId: 'p1'),
      const LeaveGame(commandId: 'd', playerId: 'p1'),
      const PlayActionCard(
        commandId: 'e',
        playerId: 'p1',
        cardId: 'card',
        companyId: 'c2',
        quantity: 5,
        targetPlayerId: 'p2',
      ),
      const PlayActionCard(commandId: 'f', playerId: 'p1', cardId: 'card2'),
      const CancelNegativeCard(
          commandId: 'g', playerId: 'p1', companyId: 'c1', cardId: 'x'),
      RepayLoan(
          commandId: 'h',
          playerId: 'p1',
          loanId: 'L1',
          amount: Money.rupees(250)),
      const VoteEndGame(commandId: 'i', playerId: 'p1', inFavour: false),
    ];
    for (final Command c in commands) {
      final Map<String, dynamic> json =
          Codec.decode(Codec.encode(Codec.commandToJson(c)));
      final Command back = Codec.commandFromJson(json);
      expect(back.runtimeType, c.runtimeType);
      expect(Codec.encode(Codec.commandToJson(back)),
          Codec.encode(Codec.commandToJson(c)));
    }
  });

  test('malformed messages throw FormatException', () {
    expect(() => Codec.decode('not json'), throwsFormatException);
    expect(() => Codec.decode('[1,2]'), throwsFormatException);
    expect(() => Codec.commandFromJson(<String, dynamic>{'type': 'nope'}),
        throwsFormatException);
    expect(
        () => Codec.commandFromJson(<String, dynamic>{
              'type': 'buy',
              'commandId': 'x',
              'playerId': 'p1',
              'companyId': 'c1',
              'quantity': 'many',
            }),
        throwsFormatException);
    expect(() => Codec.cardFromJson(<String, dynamic>{'id': 1}),
        throwsFormatException);
    expect(() => Codec.publicStateFromJson(<String, dynamic>{}),
        throwsA(anything));
  });

  test('a received config with bad numbers is refused', () {
    final Map<String, dynamic> json =
        Codec.configToJson(const GameConfig())..['tradesPerRound'] = 0;
    expect(() => Codec.configFromJson(json), throwsFormatException);
  });

  test('the turn timer setting travels with the config', () {
    const GameConfig config = GameConfig(turnSeconds: 30);
    final GameConfig back =
        Codec.configFromJson(Codec.decode(Codec.encode(Codec.configToJson(config))));
    expect(back.turnSeconds, 30);
  });

  test('a config from an older version without a timer means no limit', () {
    final Map<String, dynamic> json = Codec.configToJson(const GameConfig())
      ..remove('turnSeconds');
    expect(Codec.configFromJson(json).turnSeconds, 0);
  });

  test('a negative turn timer is refused', () {
    expect(const GameConfig(turnSeconds: -1).validate(), isNotEmpty);
  });

  test('a saved game keeps hands, deck and seed through JSON', () {
    final GameState g = _busyGame().copyWith(
      deck: <GameCard>[up('deck-1', 'c1', 10), down('deck-2', 'c2', 15)],
      seed: 4242,
    );
    final Map<String, dynamic> json = Codec.saveToJson(g);
    final GameState back =
        Codec.saveFromJson(Codec.decode(Codec.encode(json)));

    expect(back.seed, 4242);
    expect(back.deck.map((GameCard c) => c.id), <String>['deck-1', 'deck-2']);
    expect(back.hands.keys, g.hands.keys);
    expect(back.hands['p2']!.single.id, 'p2-secret');
    expect(Codec.encode(Codec.saveToJson(back)), Codec.encode(json));
  });

  test('a saved game with a missing hands section is rejected', () {
    final Map<String, dynamic> json =
        Map<String, dynamic>.of(Codec.publicStateToJson(_busyGame()));
    expect(() => Codec.saveFromJson(json), throwsA(isA<FormatException>()));
  });

  test('a view still never contains the seed after saves exist', () {
    final GameState g = _busyGame().copyWith(seed: 987654);
    final String json = Codec.encode(Codec.viewToJson(viewFor(g, 'p1')));
    expect(json.contains('987654'), isFalse);
  });
}
