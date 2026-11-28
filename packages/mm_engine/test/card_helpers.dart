import 'package:mm_engine/mm_engine.dart';

import 'helpers.dart';

/// Company c1 "Titanix": ₹100, range ₹10-₹1000, 1000 shares.
/// Company c2 "Nova":    ₹500, range ₹50-₹5000, 1000 shares.
List<Company> defaultCompanies() => <Company>[
      Company(
        id: 'c1',
        name: 'Titanix',
        initialPrice: Money.rupees(100),
        minPrice: Money.rupees(10),
        maxPrice: Money.rupees(1000),
        totalShares: 1000,
      ),
      Company(
        id: 'c2',
        name: 'Nova',
        initialPrice: Money.rupees(500),
        minPrice: Money.rupees(50),
        maxPrice: Money.rupees(5000),
        totalShares: 1000,
      ),
    ];

/// A company with custom limits, for max/min/bankruptcy tests.
Company limitedCompany({
  String id = 'c1',
  int price = 100,
  int min = 10,
  int max = 1000,
}) =>
    Company(
      id: id,
      name: 'Co $id',
      initialPrice: Money.rupees(price),
      minPrice: Money.rupees(min),
      maxPrice: Money.rupees(max),
      totalShares: 1000,
    );

/// A game with p1..pN. Players receive no cards unless [config] asks for
/// some and a [deck] is given. If [hands] is given, it replaces everyone's
/// hands, which lets a test decide exactly who holds what.
GameState newCardGame({
  int players = 2,
  int trades = 1,
  GameConfig? config,
  List<Company>? companies,
  Map<String, List<GameCard>>? hands,
  List<GameCard> deck = const <GameCard>[],
  int seed = 1,
}) {
  final GameState base = GameEngine.newGame(
    config: config ?? GameConfig(tradesPerRound: trades, cardsPerPlayer: 0),
    companies: companies ?? defaultCompanies(),
    players: <PlayerSetup>[
      for (int i = 1; i <= players; i++)
        PlayerSetup(id: 'p$i', name: 'Player $i'),
    ],
    deck: deck,
    seed: seed,
  );
  return hands == null ? base : base.copyWith(hands: hands);
}

/// Passive card: [rupees] added to company [company].
GameCard up(String id, String company, int rupees) => GameCard.companyMove(
      id: id,
      name: id,
      companyId: company,
      delta: Money.rupees(rupees),
    );

/// Passive card: [rupees] taken from company [company].
GameCard down(String id, String company, int rupees) => GameCard.companyMove(
      id: id,
      name: id,
      companyId: company,
      delta: Money.rupees(-rupees),
    );

/// Market-wide passive card in basis points (1000 = +10%).
GameCard market(String id, int basisPoints) =>
    GameCard.marketMove(id: id, name: id, basisPoints: basisPoints);

GameCard act(String id, ActionKind kind) =>
    GameCard.action(id: id, name: id, kind: kind);

PlayActionCard play(
  String playerId,
  String cardId, {
  String? company,
  int? quantity,
  String? target,
}) =>
    PlayActionCard(
      commandId: cid(),
      playerId: playerId,
      cardId: cardId,
      companyId: company,
      quantity: quantity,
      targetPlayerId: target,
    );

CancelNegativeCard cancelCard(String playerId, String company, String card) =>
    CancelNegativeCard(
      commandId: cid(),
      playerId: playerId,
      companyId: company,
      cardId: card,
    );

RepayLoan repay(String playerId, String loanId, int rupees) => RepayLoan(
      commandId: cid(),
      playerId: playerId,
      loanId: loanId,
      amount: Money.rupees(rupees),
    );

/// Calculates the round and returns the new state.
GameState resolved(GameState roundEnd, {bool autoChairman = false}) {
  final ApplyResult result =
      RoundResolver.resolve(roundEnd, autoChairman: autoChairman);
  if (result is! Applied) {
    throw StateError('resolve was rejected: ${(result as Rejected).message}');
  }
  return result.state;
}

/// Card ids in a hand, for easy comparison.
List<String> ids(Iterable<GameCard> cards) =>
    cards.map((GameCard c) => c.id).toList();
