import 'cards.dart';
import 'money.dart';
import 'round_summary.dart';
import 'trade_record.dart';

/// Things that happened while applying a command. The UI and network layers
/// use these for animations, logs and notifications.
sealed class GameEvent {
  const GameEvent();
}

final class TradeExecuted extends GameEvent {
  const TradeExecuted(this.record);
  final TradeRecord record;
}

final class PlayerLeft extends GameEvent {
  const PlayerLeft({
    required this.playerId,
    required this.netWorth,
    required this.rank,
  });

  final String playerId;
  final Money netWorth;
  final int rank;
}

final class OpportunityStarted extends GameEvent {
  const OpportunityStarted({required this.round, required this.opportunity});
  final int round;
  final int opportunity;
}

/// Every opportunity has been used; trading is frozen for this round.
final class TradingClosed extends GameEvent {
  const TradingClosed({required this.round});
  final int round;
}

final class RoundStarted extends GameEvent {
  const RoundStarted({required this.round, required this.starterId});
  final int round;
  final String starterId;
}

final class GameFinished extends GameEvent {
  const GameFinished({required this.reason});
  final String reason;
}

/// An action card was played.
final class ActionPlayed extends GameEvent {
  const ActionPlayed({
    required this.playerId,
    required this.cardId,
    required this.kind,
    this.companyId,
  });

  final String playerId;
  final String cardId;
  final ActionKind kind;
  final String? companyId;
}

/// The Chairman chose a negative card to cancel.
final class ChairmanCancelled extends GameEvent {
  const ChairmanCancelled({
    required this.companyId,
    required this.cardId,
    required this.playerId,
  });

  final String companyId;
  final String cardId;
  final String playerId;
}

/// The round's prices were calculated.
final class RoundResolved extends GameEvent {
  const RoundResolved(this.summary);
  final RoundSummary summary;
}

final class LoanDefaulted extends GameEvent {
  const LoanDefaulted({
    required this.playerId,
    required this.loanId,
    required this.seizedShares,
  });

  final String playerId;
  final String loanId;
  final int seizedShares;
}

/// A player voted (or took back a vote) to end the game.
final class EndVoteChanged extends GameEvent {
  const EndVoteChanged({
    required this.playerId,
    required this.inFavour,
    required this.votes,
    required this.needed,
  });

  final String playerId;
  final bool inFavour;

  /// Votes in favour right now.
  final int votes;

  /// Votes needed for the game to end.
  final int needed;
}

final class CompanyBankrupt extends GameEvent {
  const CompanyBankrupt({required this.companyId});
  final String companyId;
}
