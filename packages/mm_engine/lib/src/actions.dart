import 'cards.dart';
import 'commands.dart';
import 'company.dart';
import 'config.dart';
import 'game_state.dart';
import 'loan.dart';
import 'money.dart';
import 'player.dart';

/// The result of trying to play an action card: either a new state or a
/// rejection.
class ActionOutcome {
  const ActionOutcome.ok(
    this.state, {
    this.companyId,
    this.quantity = 0,
    this.cash = Money.zero,
  }) : rejection = null;

  const ActionOutcome.rejected(this.rejection)
      : state = null,
        companyId = null,
        quantity = 0,
        cash = Money.zero;

  final GameState? state;
  final Rejected? rejection;

  /// Company the card was aimed at, for the history.
  final String? companyId;
  final int quantity;

  /// Cash the player paid (positive) or received, for the history.
  final Money cash;
}

/// What each action card does when played. To add a new card kind: add it to
/// [ActionKind] and add one case to [apply] with a method below.
class ActionEffects {
  ActionEffects._();

  static ActionOutcome apply(
    GameState state,
    Player player,
    GameCard card,
    PlayActionCard command,
  ) {
    final ActionKind? kind = card.action;
    if (kind == null) {
      return _reject(RejectionCode.notActionCard, 'This is not an action card.');
    }
    switch (kind) {
      case ActionKind.currencyUp:
        return _currencyUp(state, player);
      case ActionKind.currencyDown:
        return _currencyDown(state, player, command);
      case ActionKind.dividend:
        return _dividend(state, player, command);
      case ActionKind.rightsIssue:
        return _rightsIssue(state, player, command);
      case ActionKind.loanOnStock:
        return _loan(state, player, card, command);
      case ActionKind.fraud:
      case ActionKind.buyerCircuitFilter:
      case ActionKind.sellerCircuitFilter:
      case ActionKind.priceRewind:
        return _queue(state, player, card, kind, command);
    }
  }

  static ActionOutcome _reject(RejectionCode code, String message) =>
      ActionOutcome.rejected(Rejected(code, message));

  /// Returns a rejection if [companyId] is missing, unknown or not tradable.
  static Rejected? _companyProblem(GameState state, String? companyId) {
    if (companyId == null) {
      return const Rejected(
        RejectionCode.missingParameter,
        'Choose a company for this card.',
      );
    }
    final Company? company = state.findCompany(companyId);
    if (company == null) {
      return const Rejected(RejectionCode.unknownCompany, 'Unknown company.');
    }
    if (company.bankrupt || company.price.minor <= 0) {
      return const Rejected(
        RejectionCode.companyNotTradable,
        'This company cannot be targeted at its current price.',
      );
    }
    return null;
  }

  // -------------------------------------------------------------- currency

  static ActionOutcome _currencyUp(GameState state, Player player) {
    final ActionRules rules = state.config.rules;
    final Money gain =
        player.cash.percentBp(rules.currencyUpBp, state.config.roundingMode);
    final GameState next =
        state.withPlayer(player.copyWith(cash: player.cash + gain));
    return ActionOutcome.ok(next, cash: gain);
  }

  static ActionOutcome _currencyDown(
    GameState state,
    Player player,
    PlayActionCard command,
  ) {
    final ActionRules rules = state.config.rules;
    final String? targetId = command.targetPlayerId;
    final List<Player> victims;
    if (targetId != null) {
      final Player? target = state.findPlayer(targetId);
      if (target == null || !target.isActive || target.id == player.id) {
        return _reject(
          RejectionCode.invalidTarget,
          'Choose another active player as the target.',
        );
      }
      victims = <Player>[target];
    } else {
      victims = state.activePlayers
          .where((Player p) => p.id != player.id)
          .toList();
    }

    GameState next = state;
    Money total = Money.zero;
    for (final Player victim in victims) {
      final Money loss = victim.cash
          .percentBp(rules.currencyDownBp, state.config.roundingMode);
      next = next.withPlayer(victim.copyWith(cash: victim.cash - loss));
      total = total + loss;
    }
    return ActionOutcome.ok(next, cash: total);
  }

  // -------------------------------------------------------------- dividend

  static ActionOutcome _dividend(
    GameState state,
    Player player,
    PlayActionCard command,
  ) {
    final Rejected? problem = _companyProblem(state, command.companyId);
    if (problem != null) return ActionOutcome.rejected(problem);
    final Company company = state.findCompany(command.companyId!)!;

    if (player.sharesOf(company.id) <= 0) {
      return _reject(
        RejectionCode.insufficientShares,
        'You must own shares to declare a dividend.',
      );
    }

    final ActionRules rules = state.config.rules;
    GameState next = state;
    Money paidToPlayer = Money.zero;
    for (final Player holder in state.activePlayers) {
      final int shares = holder.sharesOf(company.id);
      if (shares == 0) continue;
      final Money payout = company.price
          .times(shares)
          .percentBp(rules.dividendBp, state.config.roundingMode);
      next = next.withPlayer(holder.copyWith(
        cash: holder.cash + payout,
        dividends: holder.dividends + payout,
      ));
      if (holder.id == player.id) paidToPlayer = payout;
    }
    return ActionOutcome.ok(next, companyId: company.id, cash: paidToPlayer);
  }

  // ----------------------------------------------------------- rights issue

  static ActionOutcome _rightsIssue(
    GameState state,
    Player player,
    PlayActionCard command,
  ) {
    final Rejected? problem = _companyProblem(state, command.companyId);
    if (problem != null) return ActionOutcome.rejected(problem);
    final Company company = state.findCompany(command.companyId!)!;

    final ActionRules rules = state.config.rules;
    final int owned = player.sharesOf(company.id);
    final int maxQuantity = owned * rules.rightsMaxBp ~/ 10000;
    final int? quantity = command.quantity;
    if (quantity == null || quantity <= 0 || quantity > maxQuantity) {
      return _reject(
        RejectionCode.invalidQuantity,
        'Choose between 1 and $maxQuantity rights shares.',
      );
    }
    if (quantity > state.availableShares(company.id)) {
      return _reject(
        RejectionCode.sharesUnavailable,
        'Not enough shares are available to issue.',
      );
    }

    final Money issuePrice = company.price.percentBp(
      10000 - rules.rightsDiscountBp,
      state.config.roundingMode,
    );
    final Money cost = issuePrice.times(quantity);
    if (player.cash < cost) {
      return _reject(
        RejectionCode.insufficientCash,
        'Not enough cash for the rights issue.',
      );
    }

    final Player updated = player
        .copyWith(cash: player.cash - cost)
        .withShares(company.id, owned + quantity);
    return ActionOutcome.ok(
      state.withPlayer(updated),
      companyId: company.id,
      quantity: quantity,
      cash: cost,
    );
  }

  // ------------------------------------------------------------------ loan

  static ActionOutcome _loan(
    GameState state,
    Player player,
    GameCard card,
    PlayActionCard command,
  ) {
    final Rejected? problem = _companyProblem(state, command.companyId);
    if (problem != null) return ActionOutcome.rejected(problem);
    final Company company = state.findCompany(command.companyId!)!;

    final ActionRules rules = state.config.rules;
    final int free =
        player.sharesOf(company.id) - player.pledgedShares(company.id);
    final int? quantity = command.quantity;
    if (quantity == null || quantity <= 0) {
      return _reject(
        RejectionCode.invalidQuantity,
        'Choose how many shares to pledge.',
      );
    }
    if (quantity > free) {
      return _reject(
        RejectionCode.insufficientShares,
        'You only have $free unpledged shares of this company.',
      );
    }

    final Money principal = company.price
        .times(quantity)
        .percentBp(rules.loanLtvBp, state.config.roundingMode);
    if (principal <= Money.zero) {
      return _reject(
        RejectionCode.invalidQuantity,
        'These shares would not support a loan.',
      );
    }

    final Loan loan = Loan(
      id: 'loan-${card.id}',
      companyId: company.id,
      collateralShares: quantity,
      principal: principal,
      outstanding: principal,
      interestBp: rules.loanInterestBp,
      roundTaken: state.round,
    );
    final Player updated = player.copyWith(
      cash: player.cash + principal,
      loans: <Loan>[...player.loans, loan],
    );
    return ActionOutcome.ok(
      state.withPlayer(updated),
      companyId: company.id,
      quantity: quantity,
      cash: principal,
    );
  }

  // ------------------------------------------- fraud and circuit filters

  /// These cards take effect when the round ends, so they are only queued.
  static ActionOutcome _queue(
    GameState state,
    Player player,
    GameCard card,
    ActionKind kind,
    PlayActionCard command,
  ) {
    final Rejected? problem = _companyProblem(state, command.companyId);
    if (problem != null) return ActionOutcome.rejected(problem);
    final Company company = state.findCompany(command.companyId!)!;

    final PendingAction pending = PendingAction(
      cardId: card.id,
      kind: kind,
      playerId: player.id,
      companyId: company.id,
    );
    return ActionOutcome.ok(
      state.copyWith(
        pendingActions: <PendingAction>[...state.pendingActions, pending],
      ),
      companyId: company.id,
    );
  }
}
