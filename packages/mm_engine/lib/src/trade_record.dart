import 'money.dart';

enum TradeType {
  buy,
  sell,
  pass,

  /// An action card was played (uses up the opportunity).
  action,

  /// A loan repayment (does not use up the opportunity).
  repay,
}

/// One entry in the transaction history. A pass is recorded too, because it
/// uses up a trading opportunity.
class TradeRecord {
  const TradeRecord({
    required this.sequence,
    required this.round,
    required this.opportunity,
    required this.playerId,
    required this.type,
    this.companyId,
    this.quantity = 0,
    this.unitPrice,
    this.total = Money.zero,
  });

  /// 1-based position in the whole game's history.
  final int sequence;
  final int round;
  final int opportunity;
  final String playerId;
  final TradeType type;
  final String? companyId;
  final int quantity;
  final Money? unitPrice;

  /// Cash paid or received; zero for a pass.
  final Money total;
}
