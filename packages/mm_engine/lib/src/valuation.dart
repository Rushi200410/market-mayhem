import 'game_state.dart';
import 'money.dart';
import 'player.dart';

/// Market value of all shares a player holds at current prices.
Money holdingsValue(GameState state, Player player) {
  Money total = Money.zero;
  for (final MapEntry<String, int> entry in player.holdings.entries) {
    final company = state.findCompany(entry.key);
    if (company != null) {
      total = total + company.price.times(entry.value);
    }
  }
  return total;
}

/// Net worth = cash + market value of shares - liabilities.
/// A player who has left keeps the net worth recorded when they left.
Money netWorthOf(GameState state, Player player) {
  final Money? exit = player.exitNetWorth;
  if (player.status == PlayerStatus.left && exit != null) return exit;
  return player.cash + holdingsValue(state, player) - player.totalLiabilities;
}

/// Profit or loss compared with the starting cash.
Money profitLossOf(GameState state, Player player) =>
    netWorthOf(state, player) - state.config.startingCash;

class RankEntry {
  const RankEntry({
    required this.playerId,
    required this.name,
    required this.netWorth,
    required this.rank,
    required this.status,
  });

  final String playerId;
  final String name;
  final Money netWorth;

  /// 1 = richest. Equal net worth shares a rank (1, 2, 2, 4).
  final int rank;
  final PlayerStatus status;
}

class _Row {
  _Row(this.seat, this.player, this.netWorth);
  final int seat;
  final Player player;
  final Money netWorth;
}

/// Everyone ranked by net worth, richest first. Ties keep seating order.
List<RankEntry> leaderboard(GameState state) {
  final List<_Row> rows = <_Row>[
    for (int i = 0; i < state.players.length; i++)
      _Row(i, state.players[i], netWorthOf(state, state.players[i])),
  ];
  rows.sort((_Row a, _Row b) {
    final int byWorth = b.netWorth.compareTo(a.netWorth);
    return byWorth != 0 ? byWorth : a.seat.compareTo(b.seat);
  });

  final List<RankEntry> result = <RankEntry>[];
  int previousRank = 0;
  for (int i = 0; i < rows.length; i++) {
    final _Row row = rows[i];
    final bool tied = i > 0 && row.netWorth == rows[i - 1].netWorth;
    final int rank = tied ? previousRank : i + 1;
    previousRank = rank;
    result.add(RankEntry(
      playerId: row.player.id,
      name: row.player.name,
      netWorth: row.netWorth,
      rank: rank,
      status: row.player.status,
    ));
  }
  return result;
}
