import 'package:mm_engine/mm_engine.dart';

/// A player's name, or "-" when there is nobody.
String nameOf(GameState game, String? playerId) {
  if (playerId == null) return '-';
  return game.findPlayer(playerId)?.name ?? playerId;
}

/// How the company's price changed in its most recent move.
Money lastChange(Company company) {
  final List<Money> history = company.priceHistory;
  if (history.length < 2) return Money.zero;
  return history[history.length - 1] - history[history.length - 2];
}

/// The viewer's rank on the leaderboard (1 = richest).
int rankOf(GameState game, String playerId) {
  for (final RankEntry entry in leaderboard(game)) {
    if (entry.playerId == playerId) return entry.rank;
  }
  return 0;
}

/// Companies the player is Chairman of.
List<Company> chairmanships(GameState game, String playerId) => <Company>[
      for (final Company c in game.companies)
        if (chairmanOf(game, c.id) == playerId) c,
    ];

/// "5" for 5.0, "2.5" for 2.5.
String trimNumber(double value) =>
    value == value.roundToDouble() ? value.round().toString() : value.toString();
