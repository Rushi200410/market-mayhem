import 'cards.dart';
import 'company.dart';
import 'money.dart';

const List<String> _positiveNames = <String>[
  'Steady Gains',
  'Strong Quarter',
  'Big Rally',
  'Record Surge',
];

const List<String> _negativeNames = <String>[
  'Minor Dip',
  'Weak Quarter',
  'Sharp Fall',
  'Market Rout',
];

/// Basis points of the company's initial price used by the company cards.
const List<int> _moveBp = <int>[500, 1000, 1500, 2000];

const Map<ActionKind, String> _actionNames = <ActionKind, String>{
  ActionKind.loanOnStock: 'Loan on Stock Sanctioned',
  ActionKind.dividend: 'Dividend',
  ActionKind.rightsIssue: 'Rights Issue',
  ActionKind.fraud: 'Fraud',
  ActionKind.buyerCircuitFilter: 'Buyer Circuit Filter',
  ActionKind.sellerCircuitFilter: 'Seller Circuit Filter',
  ActionKind.currencyUp: 'Currency +10%',
  ActionKind.currencyDown: 'Currency -10%',
  ActionKind.priceRewind: 'Price Rewind',
};

const Map<ActionKind, String> _actionDescriptions = <ActionKind, String>{
  ActionKind.loanOnStock: 'Pledge shares to borrow cash. Repay before it defaults.',
  ActionKind.dividend: 'Every holder of a company receives a payout per share.',
  ActionKind.rightsIssue: 'Buy extra shares of a company you own at a discount.',
  ActionKind.fraud: 'A company loses value at the end of the round.',
  ActionKind.buyerCircuitFilter: 'Caps how far a company can rise this round.',
  ActionKind.sellerCircuitFilter: 'Limits how far a company can fall this round.',
  ActionKind.currencyUp: 'Your cash grows.',
  ActionKind.currencyDown: 'Opponents lose part of their cash.',
  ActionKind.priceRewind: 'Undo this round\'s price move for one company.',
};

/// Builds a ready-made deck. Per set it contains, for every company, four
/// positive and four negative cards (5%, 10%, 15% and 20% of the company's
/// initial price), four market-wide cards (+5%, +10%, -5%, -10%) and one card
/// of every action kind in [actions] (all kinds by default).
///
/// With many companies the action cards make up about 5% of the deck, as in
/// the design. With few companies the share is higher; use more [sets] or a
/// shorter [actions] list to tune it. Card ids are unique across sets.
List<GameCard> buildStandardDeck(
  List<Company> companies, {
  int sets = 1,
  List<ActionKind>? actions,
}) {
  final List<ActionKind> kinds = actions ?? ActionKind.values;
  final List<GameCard> cards = <GameCard>[];

  for (int set = 1; set <= sets; set++) {
    for (final Company company in companies) {
      for (int i = 0; i < _moveBp.length; i++) {
        final Money amount = company.initialPrice
            .percentBp(_moveBp[i], RoundingMode.halfAwayFromZero);
        cards.add(GameCard.companyMove(
          id: 's$set-${company.id}-up-${_moveBp[i]}',
          name: '${company.name}: ${_positiveNames[i]}',
          companyId: company.id,
          delta: amount,
          description: '${company.name} shares climb.',
          quote: 'The bulls are charging.',
        ));
        cards.add(GameCard.companyMove(
          id: 's$set-${company.id}-down-${_moveBp[i]}',
          name: '${company.name}: ${_negativeNames[i]}',
          companyId: company.id,
          delta: -amount,
          description: '${company.name} shares slide.',
          quote: 'The bears have arrived.',
        ));
      }
    }

    for (final int bp in <int>[500, 1000]) {
      cards.add(GameCard.marketMove(
        id: 's$set-market-bull-$bp',
        name: 'Bullish Market',
        basisPoints: bp,
        description: 'Every company rises ${bp ~/ 100}%.',
        quote: 'A rising tide lifts all boats.',
      ));
      cards.add(GameCard.marketMove(
        id: 's$set-market-bear-$bp',
        name: 'Bearish Market',
        basisPoints: -bp,
        description: 'Every company falls ${bp ~/ 100}%.',
        quote: 'Winter is coming to the trading floor.',
      ));
    }

    for (final ActionKind kind in kinds) {
      cards.add(GameCard.action(
        id: 's$set-act-${kind.name}',
        name: _actionNames[kind] ?? kind.name,
        kind: kind,
        description: _actionDescriptions[kind] ?? '',
      ));
    }
  }
  return cards;
}
