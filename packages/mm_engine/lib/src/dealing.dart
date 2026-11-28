import 'dart:math';

import 'cards.dart';
import 'game_state.dart';
import 'player.dart';

/// Deals cards to players. Only the host ever calls this.
class Dealer {
  Dealer._();

  /// Gives every active player cards from the top of the deck until they hold
  /// `config.cardsPerPlayer`. Unplayed action cards stay in hand and count
  /// towards that number. When the deck runs out, the discard pile is
  /// shuffled (using the state's seed) and becomes the new deck. If there are
  /// still not enough cards, players simply get fewer.
  static GameState topUp(GameState state) {
    List<GameCard> deck = List<GameCard>.of(state.deck);
    List<GameCard> discard = List<GameCard>.of(state.discard);
    final Map<String, List<GameCard>> hands = <String, List<GameCard>>{
      for (final MapEntry<String, List<GameCard>> e in state.hands.entries)
        e.key: List<GameCard>.of(e.value),
    };

    for (final Player player in state.players) {
      if (!player.isActive) continue;
      final List<GameCard> hand =
          hands.putIfAbsent(player.id, () => <GameCard>[]);
      while (hand.length < state.config.cardsPerPlayer) {
        if (deck.isEmpty) {
          if (discard.isEmpty) break;
          deck = List<GameCard>.of(discard)
            ..shuffle(Random(state.seed * 31 + state.round));
          discard = <GameCard>[];
        }
        hand.add(deck.removeAt(0));
      }
    }

    return state.copyWith(hands: hands, deck: deck, discard: discard);
  }
}
