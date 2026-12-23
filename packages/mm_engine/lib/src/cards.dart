import 'company.dart';
import 'money.dart';

enum CardCategory { passive, action }

/// The action cards the game starts with. New kinds are added here plus one
/// case in `ActionEffects` (actions.dart); the rest of the engine is unchanged.
enum ActionKind {
  loanOnStock,
  dividend,
  rightsIssue,
  fraud,
  buyerCircuitFilter,
  sellerCircuitFilter,
  currencyUp,
  currencyDown,
  priceRewind,
}

/// When an action card may be played.
enum ActionTiming {
  /// As your one action during a trading turn.
  yourTurn,

  /// In the round-end window, after the cards are opened and before the
  /// prices are calculated.
  roundEnd,
}

extension ActionKindTiming on ActionKind {
  ActionTiming get timing {
    switch (this) {
      case ActionKind.loanOnStock:
      case ActionKind.dividend:
      case ActionKind.rightsIssue:
        return ActionTiming.yourTurn;
      case ActionKind.fraud:
      case ActionKind.buyerCircuitFilter:
      case ActionKind.sellerCircuitFilter:
      case ActionKind.currencyUp:
      case ActionKind.currencyDown:
      case ActionKind.priceRewind:
        return ActionTiming.roundEnd;
    }
  }
}

/// A card in the deck. Three shapes:
///  - company move (passive): a fixed price change for one company,
///  - market move (passive): a percentage change for every company,
///  - action: a special ability chosen and aimed when it is played.
class GameCard {
  const GameCard.companyMove({
    required this.id,
    required this.name,
    required this.companyId,
    required this.delta,
    this.description = '',
    this.quote,
  })  : category = CardCategory.passive,
        marketBp = null,
        action = null;

  const GameCard.marketMove({
    required this.id,
    required this.name,
    required int basisPoints,
    this.description = '',
    this.quote,
  })  : category = CardCategory.passive,
        companyId = null,
        delta = null,
        marketBp = basisPoints,
        action = null;

  const GameCard.action({
    required this.id,
    required this.name,
    required ActionKind kind,
    this.description = '',
    this.quote,
  })  : category = CardCategory.action,
        companyId = null,
        delta = null,
        marketBp = null,
        action = kind;

  final String id;
  final String name;
  final CardCategory category;

  /// Company-move cards only.
  final String? companyId;

  /// Company-move cards only: signed price change.
  final Money? delta;

  /// Market-move cards only: signed percentage (basis points) of each price.
  final int? marketBp;

  /// Action cards only.
  final ActionKind? action;

  final String description;
  final String? quote;

  bool get isPassive => category == CardCategory.passive;
  bool get isAction => category == CardCategory.action;
  bool get isMarketWide => marketBp != null;

  /// True for a passive card that raises prices.
  bool get isPositive => isPassive && (delta?.minor ?? marketBp ?? 0) > 0;

  /// True for a passive card that lowers prices.
  bool get isNegative => isPassive && (delta?.minor ?? marketBp ?? 0) < 0;

  /// The price change this card causes for [company] (zero if unaffected).
  Money effectOn(Company company, RoundingMode mode) {
    if (!isPassive) return Money.zero;
    final int? bp = marketBp;
    if (bp != null) return company.price.percentBp(bp, mode);
    if (companyId == company.id) return delta ?? Money.zero;
    return Money.zero;
  }
}

/// An action card that was played and takes effect when the round ends
/// (fraud and circuit filters). This is public information.
class PendingAction {
  const PendingAction({
    required this.cardId,
    required this.kind,
    required this.playerId,
    required this.companyId,
  });

  final String cardId;
  final ActionKind kind;
  final String playerId;
  final String companyId;
}
