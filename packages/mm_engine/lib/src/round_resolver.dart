import 'dart:math';

import 'cards.dart';
import 'chairman.dart';
import 'commands.dart';
import 'company.dart';
import 'config.dart';
import 'events.dart';
import 'game_state.dart';
import 'loan.dart';
import 'money.dart';
import 'player.dart';
import 'round_summary.dart';
import 'valuation.dart';

/// Working data for one company while its new price is being calculated.
class _Work {
  _Work(this.company, List<CardEffect> found)
      : effects = List<CardEffect>.of(found);

  final Company company;
  final List<CardEffect> effects;
  String? cancelledCardId;
  Money fraudAdjustment = Money.zero;
  Money circuitAdjustment = Money.zero;
  String? circuitNote;
  Money limitAdjustment = Money.zero;
  bool hitMax = false;
  bool hitMin = false;
  bool bankrupt = false;
  Money? newPrice;

  /// Sum of the effects that were not cancelled.
  Money get cardTotal {
    Money total = Money.zero;
    for (final CardEffect e in effects) {
      if (!e.cancelled) total = total + e.amount;
    }
    return total;
  }
}

/// The end-of-round calculation. Pure and deterministic.
///
/// Order of work (also documented in docs/ROUND_CALCULATION.md):
///  1. Reveal every passive card held by every player.
///  2. Group the cards by company and add them up.
///  3. Run the re-orderable steps in `config.roundSteps`
///     (Chairman cancellation, fraud, circuit filters; default order).
///  4. Apply each company's min and max price (and bankruptcy at zero).
///  5. Add interest to open loans; default the ones that are too old.
///  6. Discard the revealed cards and clear the queued action cards.
///  7. Record the summary with every player's new net worth.
class RoundResolver {
  RoundResolver._();

  /// Passive cards currently held, grouped by player (seating order).
  static Map<String, List<GameCard>> revealedCards(GameState state) {
    final Map<String, List<GameCard>> result = <String, List<GameCard>>{};
    for (final Player p in state.players) {
      final List<GameCard>? hand = state.hands[p.id];
      if (hand == null) continue;
      final List<GameCard> passive =
          hand.where((GameCard c) => c.isPassive).toList();
      if (passive.isNotEmpty) result[p.id] = passive;
    }
    return result;
  }

  /// Every revealed card that changes [company]'s price, in a fixed order
  /// (seating order, then hand order).
  static List<CardEffect> effectsFor(GameState state, Company company) {
    final RoundingMode mode = state.config.roundingMode;
    final List<CardEffect> effects = <CardEffect>[];
    revealedCards(state).forEach((String playerId, List<GameCard> cards) {
      for (final GameCard card in cards) {
        final Money amount = card.effectOn(company, mode);
        if (amount.isZero) continue;
        effects.add(CardEffect(
          cardId: card.id,
          cardName: card.name,
          playerId: playerId,
          amount: amount,
        ));
      }
    });
    return effects;
  }

  /// The negative effect with the biggest rupee impact on a company, which
  /// the Chairman screen highlights. Ties go to the first card.
  static CardEffect? greatestNegativeEffect(GameState state, String companyId) {
    final Company? company = state.findCompany(companyId);
    if (company == null) return null;
    CardEffect? worst;
    for (final CardEffect e in effectsFor(state, company)) {
      if (e.amount.isNegative && (worst == null || e.amount < worst.amount)) {
        worst = e;
      }
    }
    return worst;
  }

  /// Calculates the new prices. With [autoChairman] true, every Chairman who
  /// has not chosen yet gets their company's greatest negative card cancelled
  /// (useful for AI players and timeouts).
  static ApplyResult resolve(GameState state, {bool autoChairman = false}) {
    if (state.phase != GamePhase.roundEnd) {
      return const Rejected(
        RejectionCode.wrongPhase,
        'The round is not finished yet.',
      );
    }
    if (state.roundResolved) {
      return const Rejected(
        RejectionCode.roundAlreadyResolved,
        'This round has already been calculated.',
      );
    }

    final GameConfig config = state.config;
    final ActionRules rules = config.rules;
    final RoundingMode mode = config.roundingMode;
    final List<GameEvent> events = <GameEvent>[];

    // Chairman choices (plus automatic ones if requested).
    final Map<String, String> cancellations =
        Map<String, String>.of(state.cancellations);
    if (autoChairman) {
      for (final Company company in state.companies) {
        if (cancellations.containsKey(company.id)) continue;
        if (chairmanOf(state, company.id) == null) continue;
        final CardEffect? worst = greatestNegativeEffect(state, company.id);
        if (worst != null) cancellations[company.id] = worst.cardId;
      }
    }

    // Steps 1-2: reveal and group.
    final List<_Work> works = <_Work>[
      for (final Company company in state.companies)
        _Work(
          company,
          company.bankrupt ? const <CardEffect>[] : effectsFor(state, company),
        ),
    ];

    // Step 3: re-orderable steps.
    for (final RoundStep step in config.roundSteps) {
      for (final _Work w in works) {
        if (w.company.bankrupt) continue;
        switch (step) {
          case RoundStep.chairmanCancellation:
            final String? cardId = cancellations[w.company.id];
            if (cardId == null) break;
            final int index = w.effects.indexWhere(
              (CardEffect e) => e.cardId == cardId && e.amount.isNegative,
            );
            if (index == -1) break;
            w.effects[index] = w.effects[index].asCancelled();
            w.cancelledCardId = cardId;
          case RoundStep.fraud:
            for (final PendingAction a in state.pendingActions) {
              if (a.kind == ActionKind.fraud && a.companyId == w.company.id) {
                w.fraudAdjustment = w.fraudAdjustment -
                    w.company.price.percentBp(rules.fraudBp, mode);
              }
            }
          case RoundStep.circuitFilters:
            _applyCircuitFilters(state, w, rules, mode);
        }
      }
    }

    // Price Rewind: undo this round's whole move for the company.
    for (final PendingAction a in state.pendingActions) {
      if (a.kind != ActionKind.priceRewind) continue;
      for (final _Work w in works) {
        if (w.company.id != a.companyId || w.company.bankrupt) continue;
        final Money net = w.cardTotal + w.fraudAdjustment + w.circuitAdjustment;
        w.circuitAdjustment = w.circuitAdjustment - net;
        w.circuitNote = 'Price Rewind: this round\'s move was undone';
      }
    }

    // Step 4: company limits.
    for (final _Work w in works) {
      if (w.company.bankrupt) continue;
      final Company company = w.company;
      final Money net = w.cardTotal + w.fraudAdjustment + w.circuitAdjustment;
      Money target = company.price + net;

      if (target > company.maxPrice) {
        w.limitAdjustment = company.maxPrice - target;
        target = company.maxPrice;
        w.hitMax = true;
      } else if (target.minor <= 0 && company.minPrice.minor <= 0) {
        // Bankruptcy rule: the price reached zero and zero is allowed.
        w.limitAdjustment = Money.zero - target;
        target = Money.zero;
        w.bankrupt = true;
      } else if (target < company.minPrice) {
        w.limitAdjustment = company.minPrice - target;
        target = company.minPrice;
        w.hitMin = true;
      }
      w.newPrice = target;
    }

    // Apply prices and build the per-company results.
    final List<Company> newCompanies = <Company>[];
    final List<CompanyRoundResult> results = <CompanyRoundResult>[];
    for (final _Work w in works) {
      final Company before = w.company;
      Company after = before;
      if (!before.bankrupt) {
        after = w.bankrupt
            ? before.withPrice(Money.zero).markBankrupt()
            : before.withPrice(w.newPrice ?? before.price);
        if (w.bankrupt) {
          events.add(CompanyBankrupt(companyId: before.id));
        }
      }
      newCompanies.add(after);

      Money positive = Money.zero;
      Money negative = Money.zero;
      for (final CardEffect e in w.effects) {
        if (e.cancelled) continue;
        if (e.amount.isNegative) {
          negative = negative + e.amount;
        } else {
          positive = positive + e.amount;
        }
      }
      results.add(CompanyRoundResult(
        companyId: before.id,
        priceBefore: before.price,
        priceAfter: after.price,
        effects: List<CardEffect>.unmodifiable(w.effects),
        positiveTotal: positive,
        negativeTotal: negative,
        cancelledCardId: w.cancelledCardId,
        fraudAdjustment: w.fraudAdjustment,
        circuitAdjustment: w.circuitAdjustment,
        circuitNote: w.circuitNote,
        limitAdjustment: w.limitAdjustment,
        hitMax: w.hitMax,
        hitMin: w.hitMin,
        bankrupt: w.bankrupt,
      ));
    }

    GameState next = state.copyWith(companies: newCompanies);

    // Step 5: loans.
    final List<String> defaulted = <String>[];
    for (final Player original in next.players) {
      if (original.loans.isEmpty) continue;
      Player player = original;
      final List<Loan> remaining = <Loan>[];
      for (final Loan loan in original.loans) {
        final Money interest =
            loan.outstanding.percentBp(loan.interestBp, mode);
        final Loan accrued = loan.withOutstanding(loan.outstanding + interest);

        if (next.round - loan.roundTaken >= rules.loanMaxRounds) {
          final Company? company = next.findCompany(loan.companyId);
          final Money collateralValue = company == null
              ? Money.zero
              : company.price.times(loan.collateralShares);
          final int owned = player.sharesOf(loan.companyId);
          final int seized = min(owned, loan.collateralShares);
          player = player.withShares(loan.companyId, owned - seized);

          final Money shortfall = accrued.outstanding - collateralValue;
          if (shortfall > Money.zero) {
            player = player.copyWith(
              liabilities: player.liabilities + shortfall,
            );
          }
          defaulted.add(loan.id);
          events.add(LoanDefaulted(
            playerId: player.id,
            loanId: loan.id,
            seizedShares: seized,
          ));
        } else {
          remaining.add(accrued);
        }
      }
      player = player.copyWith(loans: remaining);
      next = next.withPlayer(player);
    }

    // Step 6: discard revealed cards; unplayed action cards stay in hand.
    final Map<String, List<GameCard>> revealed = revealedCards(state);
    final List<GameCard> discard = List<GameCard>.of(state.discard);
    final Map<String, List<GameCard>> hands = <String, List<GameCard>>{};
    state.hands.forEach((String playerId, List<GameCard> hand) {
      final List<GameCard> keep = <GameCard>[];
      for (final GameCard card in hand) {
        if (card.isPassive) {
          discard.add(card);
        } else {
          keep.add(card);
        }
      }
      hands[playerId] = keep;
    });

    // Step 7: summary.
    final Map<String, Money> netWorths = <String, Money>{
      for (final Player p in next.players) p.id: netWorthOf(next, p),
    };
    final RoundSummary summary = RoundSummary(
      round: state.round,
      companies: results,
      revealedByPlayer: revealed,
      netWorths: netWorths,
      defaultedLoanIds: defaulted,
    );

    next = next.copyWith(
      hands: hands,
      discard: discard,
      pendingActions: const <PendingAction>[],
      cancellations: const <String, String>{},
      roundResolved: true,
      lastSummary: summary,
    );
    events.insert(0, RoundResolved(summary));
    return Applied(next, events);
  }

  /// Caps or floors the company's net movement if circuit filter cards were
  /// played on it this round.
  static void _applyCircuitFilters(
    GameState state,
    _Work w,
    ActionRules rules,
    RoundingMode mode,
  ) {
    bool hasBuyer = false;
    bool hasSeller = false;
    for (final PendingAction a in state.pendingActions) {
      if (a.companyId != w.company.id) continue;
      if (a.kind == ActionKind.buyerCircuitFilter) hasBuyer = true;
      if (a.kind == ActionKind.sellerCircuitFilter) hasSeller = true;
    }
    if (!hasBuyer && !hasSeller) return;

    final Money raw = w.cardTotal + w.fraudAdjustment;
    Money adjusted = raw;
    final List<String> notes = <String>[];

    if (hasBuyer) {
      final Money cap = w.company.price.percentBp(rules.buyerCapBp, mode);
      if (adjusted > cap) {
        adjusted = cap;
        notes.add(
          'Buyer circuit filter: rise capped at +${rules.buyerCapBp ~/ 100}%',
        );
      }
    }
    if (hasSeller) {
      final Money floor = -w.company.price.percentBp(rules.sellerFloorBp, mode);
      if (adjusted < floor) {
        adjusted = floor;
        notes.add(
          'Seller circuit filter: fall limited to -${rules.sellerFloorBp ~/ 100}%',
        );
      }
    }

    w.circuitAdjustment = w.circuitAdjustment + (adjusted - raw);
    if (notes.isNotEmpty) w.circuitNote = notes.join('; ');
  }
}
