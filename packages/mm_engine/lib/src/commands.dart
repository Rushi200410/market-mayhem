import 'events.dart';
import 'game_state.dart';
import 'money.dart';

/// A request from a player. Clients only ever send commands, never state.
/// [commandId] must be unique per command; resending the same id is rejected,
/// which protects against duplicate network messages.
sealed class Command {
  const Command({required this.commandId, required this.playerId});

  final String commandId;
  final String playerId;
}

final class BuyShares extends Command {
  const BuyShares({
    required super.commandId,
    required super.playerId,
    required this.companyId,
    required this.quantity,
  });

  final String companyId;
  final int quantity;
}

final class SellShares extends Command {
  const SellShares({
    required super.commandId,
    required super.playerId,
    required this.companyId,
    required this.quantity,
  });

  final String companyId;
  final int quantity;
}

/// Uses up the player's opportunity without trading.
final class PassTurn extends Command {
  const PassTurn({required super.commandId, required super.playerId});
}

/// The player leaves the game. Allowed at any time, not only on their turn.
final class LeaveGame extends Command {
  const LeaveGame({required super.commandId, required super.playerId});
}

/// Plays an action card from the player's hand. Uses up the opportunity.
/// Which extra fields are needed depends on the card:
///  - dividend, fraud, circuit filters: [companyId]
///  - rights issue, loan on stock: [companyId] and [quantity]
///  - currency -10%: optional [targetPlayerId] (empty = every other player)
///  - currency +10%: nothing extra
final class PlayActionCard extends Command {
  const PlayActionCard({
    required super.commandId,
    required super.playerId,
    required this.cardId,
    this.companyId,
    this.quantity,
    this.targetPlayerId,
  });

  final String cardId;
  final String? companyId;
  final int? quantity;
  final String? targetPlayerId;
}

/// The Chairman of [companyId] cancels one negative card at the end of the
/// round. Allowed once per company per round.
final class CancelNegativeCard extends Command {
  const CancelNegativeCard({
    required super.commandId,
    required super.playerId,
    required this.companyId,
    required this.cardId,
  });

  final String companyId;
  final String cardId;
}

/// Pays back part or all of a loan. Allowed any time trading is open and does
/// not use up an opportunity.
final class RepayLoan extends Command {
  const RepayLoan({
    required super.commandId,
    required super.playerId,
    required this.loanId,
    required this.amount,
  });

  final String loanId;
  final Money amount;
}

/// Votes for (or takes back a vote for) ending the game. Allowed at any time
/// before the game is finished and does not use up an opportunity. The game
/// ends when more than `config.endVotePercent`% of active players agree.
final class VoteEndGame extends Command {
  const VoteEndGame({
    required super.commandId,
    required super.playerId,
    this.inFavour = true,
  });

  final bool inFavour;
}

enum RejectionCode {
  alreadyVoted,
  duplicateCommand,
  unknownPlayer,
  playerNotActive,
  wrongPhase,
  notYourTurn,
  unknownCompany,
  invalidQuantity,
  companyNotTradable,
  sharesUnavailable,
  insufficientCash,
  insufficientShares,
  sharesPledged,
  cardNotInHand,
  notActionCard,
  missingParameter,
  invalidTarget,
  notChairman,
  alreadyCancelled,
  cardNotEligible,
  loanNotFound,
  roundAlreadyResolved,
}

sealed class ApplyResult {
  const ApplyResult();
}

/// The command was valid; [state] is the new game state.
final class Applied extends ApplyResult {
  const Applied(this.state, this.events);
  final GameState state;
  final List<GameEvent> events;
}

/// The command was invalid; the game state is unchanged.
final class Rejected extends ApplyResult {
  const Rejected(this.code, this.message);
  final RejectionCode code;
  final String message;
}
