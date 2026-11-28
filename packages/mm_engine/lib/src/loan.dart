import 'money.dart';

/// A loan taken against pledged shares ("Loan on Stock Sanctioned").
/// The collateral shares stay in the borrower's holdings (so they still count
/// for Chairman and net worth) but cannot be sold until the loan is repaid.
class Loan {
  const Loan({
    required this.id,
    required this.companyId,
    required this.collateralShares,
    required this.principal,
    required this.outstanding,
    required this.interestBp,
    required this.roundTaken,
  });

  final String id;
  final String companyId;
  final int collateralShares;

  /// Amount originally lent.
  final Money principal;

  /// Amount still owed, including interest added so far.
  final Money outstanding;

  /// Interest added to [outstanding] at the end of every round (100 bp = 1%).
  final int interestBp;

  final int roundTaken;

  Loan withOutstanding(Money newOutstanding) => Loan(
        id: id,
        companyId: companyId,
        collateralShares: collateralShares,
        principal: principal,
        outstanding: newOutstanding,
        interestBp: interestBp,
        roundTaken: roundTaken,
      );
}
