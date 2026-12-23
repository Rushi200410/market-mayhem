import 'money.dart';

/// Steps of the end-of-round price calculation that can be re-ordered.
/// Summing cards always happens first and the company min/max limits always
/// happen last, so they are not listed here.
enum RoundStep {
  /// The Chairman cancels one negative card.
  chairmanCancellation,

  /// Fraud cards reduce the company price.
  fraud,

  /// Buyer / seller circuit filters cap or floor the movement.
  circuitFilters,
}

/// Numbers used by action cards. All are basis points (100 bp = 1%) unless
/// stated. They are invented placeholders; change them freely.
class ActionRules {
  const ActionRules({
    this.currencyUpBp = 1000,
    this.currencyDownBp = 1000,
    this.dividendBp = 500,
    this.rightsDiscountBp = 2000,
    this.rightsMaxBp = 10000,
    this.fraudBp = 1000,
    this.buyerCapBp = 2000,
    this.sellerFloorBp = 2000,
    this.loanLtvBp = 5000,
    this.loanInterestBp = 1000,
    this.loanMaxRounds = 3,
    this.strictTiming = false,
  });

  /// Currency +10%: cash gained by the player who plays it.
  final int currencyUpBp;

  /// Currency -10%: cash lost by each target.
  final int currencyDownBp;

  /// Dividend: paid per holder as a percentage of the value of their shares.
  final int dividendBp;

  /// Rights issue: discount on the current price.
  final int rightsDiscountBp;

  /// Rights issue: most new shares allowed, as a percentage of current holding.
  final int rightsMaxBp;

  /// Fraud: price drop for the company.
  final int fraudBp;

  /// Buyer circuit filter: largest allowed rise for the round.
  final int buyerCapBp;

  /// Seller circuit filter: largest allowed fall for the round.
  final int sellerFloorBp;

  /// Loan: money lent as a percentage of the value of the pledged shares.
  final int loanLtvBp;

  /// Loan: interest added to the amount owed at the end of every round.
  final int loanInterestBp;

  /// Loan: rounds after which an unpaid loan defaults.
  final int loanMaxRounds;

  /// When true, round-end cards (fraud, filters, currency, rewind) can only
  /// be played in the round-end window, and turn cards only on your turn.
  /// Off by default so older code and tests behave as before; the app turns
  /// it on.
  final bool strictTiming;

  List<String> validate() {
    final List<String> problems = <String>[];
    void bp(String name, int value, {int max = 10000}) {
      if (value < 0 || value > max) {
        problems.add('$name must be between 0 and $max.');
      }
    }

    bp('currencyUpBp', currencyUpBp, max: 100000);
    bp('currencyDownBp', currencyDownBp);
    bp('dividendBp', dividendBp, max: 100000);
    bp('rightsDiscountBp', rightsDiscountBp);
    bp('rightsMaxBp', rightsMaxBp, max: 100000);
    bp('fraudBp', fraudBp);
    bp('buyerCapBp', buyerCapBp, max: 100000);
    bp('sellerFloorBp', sellerFloorBp);
    bp('loanLtvBp', loanLtvBp);
    bp('loanInterestBp', loanInterestBp, max: 100000);
    if (loanMaxRounds < 1) problems.add('loanMaxRounds must be at least 1.');
    return problems;
  }
}

/// Host-configurable rules. All values here are proposed defaults, not fixed
/// rules (see docs/RULES_DEFAULTS.md).
class GameConfig {
  const GameConfig({
    this.startingCash = const Money(10000000), // ₹1,00,000
    this.tradesPerRound = 3,
    this.cardsPerPlayer = 8,
    this.chairmanMinPercent = 51,
    this.maxRounds,
    this.roundingMode = RoundingMode.halfAwayFromZero,
    this.rules = const ActionRules(),
    this.roundSteps = const <RoundStep>[
      RoundStep.chairmanCancellation,
      RoundStep.fraud,
      RoundStep.circuitFilters,
    ],
    this.endVotePercent = 50,
    this.finalizationHaircutBp = 0,
    this.turnSeconds = 0,
  });

  /// Cash every player starts with.
  final Money startingCash;

  /// Trading opportunities per player per round.
  final int tradesPerRound;

  /// Cards each player holds after dealing.
  final int cardsPerPlayer;

  /// A player is Chairman at or above this share of a company's total shares.
  /// Must be above 50 so that two Chairmen can never exist at once.
  final int chairmanMinPercent;

  /// Number of rounds, or null for unlimited.
  final int? maxRounds;

  /// How fractions of a paisa are rounded in every percentage calculation.
  final RoundingMode roundingMode;

  /// Action card numbers.
  final ActionRules rules;

  /// Order of the re-orderable end-of-round steps.
  final List<RoundStep> roundSteps;

  /// The game ends when MORE than this percentage of the active players have
  /// voted to end it (default 50, so a strict majority).
  final int endVotePercent;

  /// When the game ends, remaining shares are valued at the final price minus
  /// this haircut (basis points; 0 = full value, 1000 = 10% less).
  final int finalizationHaircutBp;

  /// Seconds a person has for one turn; 0 means no limit. The engine does not
  /// enforce it (it has no clock): the host app passes the player's turn when
  /// time runs out. It lives here so every phone in a LAN game shows the same
  /// countdown.
  final int turnSeconds;

  /// Returns a list of problems; empty means the config is valid.
  List<String> validate() {
    final List<String> problems = <String>[];
    if (startingCash.minor <= 0) {
      problems.add('startingCash must be greater than zero.');
    }
    if (tradesPerRound < 1) {
      problems.add('tradesPerRound must be at least 1.');
    }
    if (cardsPerPlayer < 0) {
      problems.add('cardsPerPlayer cannot be negative.');
    }
    if (chairmanMinPercent <= 50 || chairmanMinPercent > 100) {
      problems.add('chairmanMinPercent must be between 51 and 100.');
    }
    final int? rounds = maxRounds;
    if (rounds != null && rounds < 1) {
      problems.add('maxRounds must be at least 1 when set.');
    }
    if (turnSeconds < 0 || turnSeconds > 600) {
      problems.add('turnSeconds must be between 0 and 600.');
    }
    problems.addAll(rules.validate());
    if (endVotePercent < 0 || endVotePercent > 99) {
      problems.add('endVotePercent must be between 0 and 99.');
    }
    if (finalizationHaircutBp < 0 || finalizationHaircutBp > 10000) {
      problems.add('finalizationHaircutBp must be between 0 and 10000.');
    }

    if (roundSteps.length != RoundStep.values.length ||
        roundSteps.toSet().length != RoundStep.values.length) {
      problems.add('roundSteps must list every step exactly once.');
    } else if (roundSteps.indexOf(RoundStep.chairmanCancellation) >
        roundSteps.indexOf(RoundStep.circuitFilters)) {
      problems.add(
        'chairmanCancellation must come before circuitFilters in roundSteps.',
      );
    }
    return problems;
  }
}
