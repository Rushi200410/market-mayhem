import 'game_state.dart';
import 'money.dart';
import 'player.dart';
import 'valuation.dart';

/// One line of the final leaderboard.
///
/// For a player who left earlier, only [netWorth] (the snapshot taken when
/// they left) and [rank] are meaningful; the other amounts are zero.
class FinalStanding {
  const FinalStanding({
    required this.playerId,
    required this.name,
    required this.rank,
    required this.status,
    required this.cash,
    required this.sharesValue,
    required this.liabilities,
    required this.dividends,
    required this.netWorth,
    required this.profitLoss,
  });

  final String playerId;
  final String name;

  /// 1 = winner. Equal net worth shares a rank (1, 2, 2, 4).
  final int rank;
  final PlayerStatus status;

  final Money cash;

  /// Value of the remaining shares at the final prices, after the
  /// finalization haircut (if any).
  final Money sharesValue;

  /// Loans (with interest) and other debts.
  final Money liabilities;

  /// Total dividends received during the game.
  final Money dividends;

  /// cash + sharesValue - liabilities
  final Money netWorth;

  /// Net worth minus the starting cash.
  final Money profitLoss;
}

/// The result of a finished game.
class FinalResults {
  const FinalResults({
    required this.reason,
    required this.round,
    required this.standings,
  });

  /// Why the game ended.
  final String reason;

  /// The round that was in progress when the game ended.
  final int round;

  /// Richest first.
  final List<FinalStanding> standings;

  /// Everyone with rank 1 (more than one player if they tie).
  List<String> get winnerIds => <String>[
        for (final FinalStanding s in standings)
          if (s.rank == 1) s.playerId,
      ];
}

class _Row {
  _Row(this.seat, this.player, this.netWorth, this.sharesValue);
  final int seat;
  final Player player;
  final Money netWorth;
  final Money sharesValue;
}

/// Calculates the final standings. Remaining shares are valued at the final
/// prices minus `config.finalizationHaircutBp` (default 0: full value).
/// Liabilities are always subtracted. A player who left keeps the snapshot
/// from when they left.
FinalResults buildFinalResults(GameState state, String reason) {
  final int haircutBp = state.config.finalizationHaircutBp;

  final List<_Row> rows = <_Row>[];
  for (int seat = 0; seat < state.players.length; seat++) {
    final Player p = state.players[seat];
    if (!p.isActive) {
      rows.add(_Row(seat, p, p.exitNetWorth ?? Money.zero, Money.zero));
      continue;
    }
    final Money rawValue = holdingsValue(state, p);
    final Money haircut = rawValue.percentBp(
      haircutBp,
      state.config.roundingMode,
    );
    final Money sharesValue = rawValue - haircut;
    rows.add(_Row(
      seat,
      p,
      p.cash + sharesValue - p.totalLiabilities,
      sharesValue,
    ));
  }

  rows.sort((_Row a, _Row b) {
    final int byWorth = b.netWorth.compareTo(a.netWorth);
    return byWorth != 0 ? byWorth : a.seat.compareTo(b.seat);
  });

  final List<FinalStanding> standings = <FinalStanding>[];
  int previousRank = 0;
  for (int i = 0; i < rows.length; i++) {
    final _Row row = rows[i];
    final bool tied = i > 0 && row.netWorth == rows[i - 1].netWorth;
    final int rank = tied ? previousRank : i + 1;
    previousRank = rank;
    final bool active = row.player.isActive;
    standings.add(FinalStanding(
      playerId: row.player.id,
      name: row.player.name,
      rank: rank,
      status: row.player.status,
      cash: active ? row.player.cash : Money.zero,
      sharesValue: row.sharesValue,
      liabilities: active ? row.player.totalLiabilities : Money.zero,
      dividends: row.player.dividends,
      netWorth: row.netWorth,
      profitLoss: row.netWorth - state.config.startingCash,
    ));
  }

  return FinalResults(
    reason: reason,
    round: state.round,
    standings: List<FinalStanding>.unmodifiable(standings),
  );
}
