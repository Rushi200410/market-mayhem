import 'cards.dart';
import 'money.dart';

/// One revealed card's effect on one company.
class CardEffect {
  const CardEffect({
    required this.cardId,
    required this.cardName,
    required this.playerId,
    required this.amount,
    this.cancelled = false,
  });

  final String cardId;
  final String cardName;

  /// The player who held (and so revealed) the card.
  final String playerId;

  /// Signed price change for the company.
  final Money amount;

  /// True when the Chairman cancelled this card.
  final bool cancelled;

  CardEffect asCancelled() => CardEffect(
        cardId: cardId,
        cardName: cardName,
        playerId: playerId,
        amount: amount,
        cancelled: true,
      );
}

/// How one company's price was calculated this round, step by step.
class CompanyRoundResult {
  const CompanyRoundResult({
    required this.companyId,
    required this.priceBefore,
    required this.priceAfter,
    required this.effects,
    required this.positiveTotal,
    required this.negativeTotal,
    required this.fraudAdjustment,
    required this.circuitAdjustment,
    required this.limitAdjustment,
    this.cancelledCardId,
    this.circuitNote,
    this.hitMax = false,
    this.hitMin = false,
    this.bankrupt = false,
  });

  final String companyId;
  final Money priceBefore;
  final Money priceAfter;

  /// Every revealed card that affected the company (cancelled ones included).
  final List<CardEffect> effects;

  /// Sum of positive effects that were not cancelled.
  final Money positiveTotal;

  /// Sum of negative effects that were not cancelled (zero or negative).
  final Money negativeTotal;

  final String? cancelledCardId;

  /// Price change from fraud cards (zero or negative).
  final Money fraudAdjustment;

  /// Change added by circuit filters to bring the movement within the cap/floor.
  final Money circuitAdjustment;
  final String? circuitNote;

  /// Change added to keep the price within the company's min/max.
  final Money limitAdjustment;

  final bool hitMax;
  final bool hitMin;
  final bool bankrupt;

  Money get change => priceAfter - priceBefore;
}

/// Everything the UI needs for the round summary screen.
class RoundSummary {
  const RoundSummary({
    required this.round,
    required this.companies,
    required this.revealedByPlayer,
    required this.netWorths,
    required this.defaultedLoanIds,
  });

  final int round;
  final List<CompanyRoundResult> companies;

  /// Passive cards revealed this round, grouped by the player who held them.
  final Map<String, List<GameCard>> revealedByPlayer;

  /// Net worth of every player after the new prices (player id -> amount).
  final Map<String, Money> netWorths;

  /// Ids of loans that defaulted this round.
  final List<String> defaultedLoanIds;

  CompanyRoundResult? resultFor(String companyId) {
    for (final CompanyRoundResult r in companies) {
      if (r.companyId == companyId) return r;
    }
    return null;
  }
}
