import 'cards.dart';
import 'game_state.dart';
import 'round_resolver.dart';

/// What one player is allowed to see. This is the only game information that
/// is ever sent to a client or given to an AI player: other players' cards,
/// the deck order and the shuffle seed are never included.
class PlayerView {
  const PlayerView({
    required this.playerId,
    required this.publicState,
    required this.myHand,
    required this.handSizes,
    required this.deckSize,
    required this.revealedCards,
  });

  final String playerId;

  /// Everything public: prices, holdings, turns, history, discard pile, queued
  /// action cards, Chairman choices. Its `hands`, `deck` and `seed` are empty.
  final GameState publicState;

  /// This player's own cards.
  final List<GameCard> myHand;

  /// How many cards each player holds (player id -> count).
  final Map<String, int> handSizes;

  final int deckSize;

  /// Cards revealed to everyone: only filled during the round-end phase,
  /// before the prices are calculated (player id -> passive cards).
  final Map<String, List<GameCard>> revealedCards;
}

/// Builds the view for [playerId]. Hidden information is removed here, so no
/// other code needs to remember to hide it.
PlayerView viewFor(GameState state, String playerId) {
  final List<GameCard> hand = state.hands[playerId] ?? const <GameCard>[];
  final bool revealNow =
      state.phase == GamePhase.roundEnd && !state.roundResolved;

  return PlayerView(
    playerId: playerId,
    publicState: state.copyWith(
      hands: const <String, List<GameCard>>{},
      deck: const <GameCard>[],
      seed: 0,
    ),
    myHand: List<GameCard>.unmodifiable(hand),
    handSizes: <String, int>{
      for (final MapEntry<String, List<GameCard>> e in state.hands.entries)
        e.key: e.value.length,
    },
    deckSize: state.deck.length,
    revealedCards: revealNow
        ? RoundResolver.revealedCards(state)
        : const <String, List<GameCard>>{},
  );
}
