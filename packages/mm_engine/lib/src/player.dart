import 'loan.dart';
import 'money.dart';

enum PlayerStatus { active, left }

/// Data needed to seat a player at the start of a game.
class PlayerSetup {
  const PlayerSetup({
    required this.id,
    required this.name,
    this.avatarIndex = 0,
  });

  final String id;
  final String name;
  final int avatarIndex;
}

/// A player's money and shares. Immutable: every change returns a new Player.
class Player {
  Player({
    required this.id,
    required this.name,
    required this.cash,
    this.avatarIndex = 0,
    Map<String, int>? holdings,
    this.liabilities = Money.zero,
    this.dividends = Money.zero,
    List<Loan>? loans,
    this.status = PlayerStatus.active,
    this.exitNetWorth,
    this.exitRank,
  })  : holdings = Map<String, int>.unmodifiable(holdings ?? <String, int>{}),
        loans = List<Loan>.unmodifiable(loans ?? const <Loan>[]);

  final String id;
  final String name;
  final int avatarIndex;
  final Money cash;

  /// Company id -> number of shares owned (only entries above zero).
  final Map<String, int> holdings;

  /// Debts other than loans (for example a loan shortfall after a default).
  final Money liabilities;

  /// Total dividends received so far.
  final Money dividends;

  /// Open loans against pledged shares.
  final List<Loan> loans;

  final PlayerStatus status;

  /// Net worth and rank recorded at the moment the player left.
  final Money? exitNetWorth;
  final int? exitRank;

  bool get isActive => status == PlayerStatus.active;

  int sharesOf(String companyId) => holdings[companyId] ?? 0;

  /// Shares of [companyId] locked as loan collateral.
  int pledgedShares(String companyId) {
    int total = 0;
    for (final Loan loan in loans) {
      if (loan.companyId == companyId) total += loan.collateralShares;
    }
    return total;
  }

  /// Everything owed: loans (with interest) plus other liabilities.
  Money get totalLiabilities {
    Money total = liabilities;
    for (final Loan loan in loans) {
      total = total + loan.outstanding;
    }
    return total;
  }

  Player copyWith({
    Money? cash,
    Map<String, int>? holdings,
    Money? liabilities,
    Money? dividends,
    List<Loan>? loans,
    PlayerStatus? status,
    Money? exitNetWorth,
    int? exitRank,
  }) =>
      Player(
        id: id,
        name: name,
        avatarIndex: avatarIndex,
        cash: cash ?? this.cash,
        holdings: holdings ?? this.holdings,
        liabilities: liabilities ?? this.liabilities,
        dividends: dividends ?? this.dividends,
        loans: loans ?? this.loans,
        status: status ?? this.status,
        exitNetWorth: exitNetWorth ?? this.exitNetWorth,
        exitRank: exitRank ?? this.exitRank,
      );

  /// Returns a copy owning exactly [quantity] shares of [companyId].
  Player withShares(String companyId, int quantity) {
    final Map<String, int> updated = Map<String, int>.of(holdings);
    if (quantity <= 0) {
      updated.remove(companyId);
    } else {
      updated[companyId] = quantity;
    }
    return copyWith(holdings: updated);
  }
}
