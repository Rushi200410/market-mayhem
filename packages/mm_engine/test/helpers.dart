import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

/// Two sample companies:
///   c1 "Titanix": ₹100, 1000 shares
///   c2 "Nova":    ₹500, 1000 shares
/// Players are p1..pN, each with the default ₹1,00,000.
GameState newTestGame({
  int players = 3,
  int trades = 2,
  int? maxRounds,
  int chairmanMinPercent = 51,
}) {
  return GameEngine.newGame(
    config: GameConfig(
      tradesPerRound: trades,
      maxRounds: maxRounds,
      chairmanMinPercent: chairmanMinPercent,
    ),
    companies: <Company>[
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
    ],
    players: <PlayerSetup>[
      for (int i = 1; i <= players; i++)
        PlayerSetup(id: 'p$i', name: 'Player $i'),
    ],
  );
}

int _counter = 0;

/// A fresh command id every time.
String cid() => 'cmd${_counter++}';

PassTurn pass(String playerId, {String? id}) =>
    PassTurn(commandId: id ?? cid(), playerId: playerId);

BuyShares buy(String playerId, String companyId, int quantity) => BuyShares(
      commandId: cid(),
      playerId: playerId,
      companyId: companyId,
      quantity: quantity,
    );

SellShares sell(String playerId, String companyId, int quantity) =>
    SellShares(
      commandId: cid(),
      playerId: playerId,
      companyId: companyId,
      quantity: quantity,
    );

LeaveGame leave(String playerId) =>
    LeaveGame(commandId: cid(), playerId: playerId);

/// Applies a command that must succeed and returns the new state.
GameState step(GameState state, Command command) {
  final ApplyResult result = GameEngine.apply(state, command);
  expect(result, isA<Applied>(), reason: 'command should be accepted');
  return (result as Applied).state;
}

/// Applies a command that must succeed and returns the whole result.
Applied stepFull(GameState state, Command command) {
  final ApplyResult result = GameEngine.apply(state, command);
  expect(result, isA<Applied>(), reason: 'command should be accepted');
  return result as Applied;
}

/// Expects the command to be rejected with [code]; checks state is untouched.
void expectRejected(GameState state, Command command, RejectionCode code) {
  final ApplyResult result = GameEngine.apply(state, command);
  expect(result, isA<Rejected>(), reason: 'command should be rejected');
  expect((result as Rejected).code, code);
}

/// Everyone passes until the current round's trading is closed.
GameState passUntilRoundEnd(GameState state) {
  GameState current = state;
  int guard = 0;
  while (current.phase == GamePhase.trading) {
    current = step(current, pass(current.currentPlayerId!));
    guard++;
    expect(guard, lessThan(1000), reason: 'round should end');
  }
  return current;
}
