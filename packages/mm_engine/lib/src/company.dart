import 'money.dart';

/// A fictional company. Who owns its shares is tracked on each Player,
/// so ownership can never get out of sync with the company.
class Company {
  Company({
    required this.id,
    required this.name,
    required this.initialPrice,
    required this.minPrice,
    required this.maxPrice,
    required this.totalShares,
    Money? price,
    List<Money>? priceHistory,
    this.bankrupt = false,
  })  : price = price ?? initialPrice,
        priceHistory = List<Money>.unmodifiable(
          priceHistory ?? <Money>[price ?? initialPrice],
        );

  final String id;
  final String name;
  final Money initialPrice;
  final Money minPrice;
  final Money maxPrice;

  /// Total outstanding shares.
  final int totalShares;

  /// Current share price.
  final Money price;

  /// Every price the company has had, oldest first (includes the current one).
  final List<Money> priceHistory;

  /// A bankrupt company is frozen at price zero: it cannot be traded and its
  /// shares are worthless. Only possible when [minPrice] is zero.
  final bool bankrupt;

  /// Returns a copy with a new current price, recorded in the history.
  /// The caller (round engine) is responsible for applying min/max rules.
  Company withPrice(Money newPrice) => Company(
        id: id,
        name: name,
        initialPrice: initialPrice,
        minPrice: minPrice,
        maxPrice: maxPrice,
        totalShares: totalShares,
        price: newPrice,
        priceHistory: <Money>[...priceHistory, newPrice],
        bankrupt: bankrupt,
      );

  /// Returns a copy flagged as bankrupt (price and history are kept).
  Company markBankrupt() => Company(
        id: id,
        name: name,
        initialPrice: initialPrice,
        minPrice: minPrice,
        maxPrice: maxPrice,
        totalShares: totalShares,
        price: price,
        priceHistory: priceHistory,
        bankrupt: true,
      );
}
