import 'dart:convert';

import 'cards.dart';
import 'commands.dart';
import 'company.dart';
import 'config.dart';
import 'final_results.dart';
import 'game_state.dart';
import 'loan.dart';
import 'money.dart';
import 'player.dart';
import 'round_summary.dart';
import 'trade_record.dart';
import 'view.dart';

/// Turns engine objects into plain JSON maps and back, so a game can be sent
/// over a network or saved to disk. Only what a player may see is ever sent:
/// the host sends each player a [PlayerView], never the full [GameState].
///
/// Decoding throws a [FormatException] for anything malformed, so network
/// code can simply catch it and ignore the message.
class Codec {
  Codec._();

  // ----------------------------------------------------------------- basics

  static T _enum<T extends Enum>(List<T> values, Object? name, String what) {
    for (final T v in values) {
      if (v.name == name) return v;
    }
    throw FormatException('Unknown $what: $name');
  }

  static Map<String, dynamic> _map(Object? v, String what) {
    if (v is Map<String, dynamic>) return v;
    throw FormatException('$what must be an object.');
  }

  static List<dynamic> _list(Object? v, String what) {
    if (v is List<dynamic>) return v;
    throw FormatException('$what must be a list.');
  }

  static int _int(Object? v, String what) {
    if (v is int) return v;
    throw FormatException('$what must be a whole number.');
  }

  static String _str(Object? v, String what) {
    if (v is String) return v;
    throw FormatException('$what must be text.');
  }

  static bool _bool(Object? v, String what) {
    if (v is bool) return v;
    throw FormatException('$what must be true or false.');
  }

  static Money _money(Object? v, String what) => Money(_int(v, what));

  static Money? _moneyOrNull(Object? v, String what) =>
      v == null ? null : _money(v, what);

  // ------------------------------------------------------------------ cards

  static Map<String, dynamic> cardToJson(GameCard c) => <String, dynamic>{
        'id': c.id,
        'name': c.name,
        'category': c.category.name,
        'companyId': c.companyId,
        'delta': c.delta?.minor,
        'marketBp': c.marketBp,
        'action': c.action?.name,
        'description': c.description,
        'quote': c.quote,
      };

  static GameCard cardFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'card');
    final String id = _str(j['id'], 'card id');
    final String name = _str(j['name'], 'card name');
    final String description = _str(j['description'] ?? '', 'description');
    final String? quote = j['quote'] as String?;
    final CardCategory category =
        _enum(CardCategory.values, j['category'], 'card category');

    if (category == CardCategory.action) {
      return GameCard.action(
        id: id,
        name: name,
        kind: _enum(ActionKind.values, j['action'], 'action'),
        description: description,
        quote: quote,
      );
    }
    if (j['marketBp'] != null) {
      return GameCard.marketMove(
        id: id,
        name: name,
        basisPoints: _int(j['marketBp'], 'marketBp'),
        description: description,
        quote: quote,
      );
    }
    return GameCard.companyMove(
      id: id,
      name: name,
      companyId: _str(j['companyId'], 'companyId'),
      delta: _money(j['delta'], 'delta'),
      description: description,
      quote: quote,
    );
  }

  static List<GameCard> _cards(Object? raw, String what) =>
      <GameCard>[for (final Object? c in _list(raw, what)) cardFromJson(c)];

  static Map<String, List<GameCard>> _cardMap(Object? raw, String what) {
    final Map<String, dynamic> m = _map(raw, what);
    return <String, List<GameCard>>{
      for (final MapEntry<String, dynamic> e in m.entries)
        e.key: _cards(e.value, what),
    };
  }

  // ----------------------------------------------------------------- config

  static Map<String, dynamic> configToJson(GameConfig c) => <String, dynamic>{
        'startingCash': c.startingCash.minor,
        'tradesPerRound': c.tradesPerRound,
        'cardsPerPlayer': c.cardsPerPlayer,
        'chairmanMinPercent': c.chairmanMinPercent,
        'maxRounds': c.maxRounds,
        'roundingMode': c.roundingMode.name,
        'roundSteps': <String>[for (final RoundStep s in c.roundSteps) s.name],
        'endVotePercent': c.endVotePercent,
        'finalizationHaircutBp': c.finalizationHaircutBp,
        'turnSeconds': c.turnSeconds,
        'rules': <String, dynamic>{
          'currencyUpBp': c.rules.currencyUpBp,
          'currencyDownBp': c.rules.currencyDownBp,
          'dividendBp': c.rules.dividendBp,
          'rightsDiscountBp': c.rules.rightsDiscountBp,
          'rightsMaxBp': c.rules.rightsMaxBp,
          'fraudBp': c.rules.fraudBp,
          'buyerCapBp': c.rules.buyerCapBp,
          'sellerFloorBp': c.rules.sellerFloorBp,
          'loanLtvBp': c.rules.loanLtvBp,
          'loanInterestBp': c.rules.loanInterestBp,
          'loanMaxRounds': c.rules.loanMaxRounds,
          'strictTiming': c.rules.strictTiming,
        },
      };

  static GameConfig configFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'config');
    final Map<String, dynamic> r = _map(j['rules'], 'rules');
    final GameConfig config = GameConfig(
      startingCash: _money(j['startingCash'], 'startingCash'),
      tradesPerRound: _int(j['tradesPerRound'], 'tradesPerRound'),
      cardsPerPlayer: _int(j['cardsPerPlayer'], 'cardsPerPlayer'),
      chairmanMinPercent: _int(j['chairmanMinPercent'], 'chairmanMinPercent'),
      maxRounds: j['maxRounds'] == null ? null : _int(j['maxRounds'], 'maxRounds'),
      roundingMode: _enum(RoundingMode.values, j['roundingMode'], 'rounding'),
      roundSteps: <RoundStep>[
        for (final Object? s in _list(j['roundSteps'], 'roundSteps'))
          _enum(RoundStep.values, s, 'round step'),
      ],
      endVotePercent: _int(j['endVotePercent'], 'endVotePercent'),
      finalizationHaircutBp:
          _int(j['finalizationHaircutBp'], 'finalizationHaircutBp'),
      turnSeconds:
          j['turnSeconds'] == null ? 0 : _int(j['turnSeconds'], 'turnSeconds'),
      rules: ActionRules(
        currencyUpBp: _int(r['currencyUpBp'], 'currencyUpBp'),
        currencyDownBp: _int(r['currencyDownBp'], 'currencyDownBp'),
        dividendBp: _int(r['dividendBp'], 'dividendBp'),
        rightsDiscountBp: _int(r['rightsDiscountBp'], 'rightsDiscountBp'),
        rightsMaxBp: _int(r['rightsMaxBp'], 'rightsMaxBp'),
        fraudBp: _int(r['fraudBp'], 'fraudBp'),
        buyerCapBp: _int(r['buyerCapBp'], 'buyerCapBp'),
        sellerFloorBp: _int(r['sellerFloorBp'], 'sellerFloorBp'),
        loanLtvBp: _int(r['loanLtvBp'], 'loanLtvBp'),
        loanInterestBp: _int(r['loanInterestBp'], 'loanInterestBp'),
        loanMaxRounds: _int(r['loanMaxRounds'], 'loanMaxRounds'),
        strictTiming: r['strictTiming'] == true,
      ),
    );
    final List<String> problems = config.validate();
    if (problems.isNotEmpty) throw FormatException(problems.first);
    return config;
  }

  // --------------------------------------------------- companies and players

  static Map<String, dynamic> companyToJson(Company c) => <String, dynamic>{
        'id': c.id,
        'name': c.name,
        'initialPrice': c.initialPrice.minor,
        'minPrice': c.minPrice.minor,
        'maxPrice': c.maxPrice.minor,
        'totalShares': c.totalShares,
        'price': c.price.minor,
        'priceHistory': <int>[for (final Money m in c.priceHistory) m.minor],
        'bankrupt': c.bankrupt,
      };

  static Company companyFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'company');
    return Company(
      id: _str(j['id'], 'company id'),
      name: _str(j['name'], 'company name'),
      initialPrice: _money(j['initialPrice'], 'initialPrice'),
      minPrice: _money(j['minPrice'], 'minPrice'),
      maxPrice: _money(j['maxPrice'], 'maxPrice'),
      totalShares: _int(j['totalShares'], 'totalShares'),
      price: _money(j['price'], 'price'),
      priceHistory: <Money>[
        for (final Object? m in _list(j['priceHistory'], 'priceHistory'))
          _money(m, 'price history entry'),
      ],
      bankrupt: _bool(j['bankrupt'], 'bankrupt'),
    );
  }

  static Map<String, dynamic> loanToJson(Loan l) => <String, dynamic>{
        'id': l.id,
        'companyId': l.companyId,
        'collateralShares': l.collateralShares,
        'principal': l.principal.minor,
        'outstanding': l.outstanding.minor,
        'interestBp': l.interestBp,
        'roundTaken': l.roundTaken,
      };

  static Loan loanFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'loan');
    return Loan(
      id: _str(j['id'], 'loan id'),
      companyId: _str(j['companyId'], 'companyId'),
      collateralShares: _int(j['collateralShares'], 'collateralShares'),
      principal: _money(j['principal'], 'principal'),
      outstanding: _money(j['outstanding'], 'outstanding'),
      interestBp: _int(j['interestBp'], 'interestBp'),
      roundTaken: _int(j['roundTaken'], 'roundTaken'),
    );
  }

  static Map<String, dynamic> playerToJson(Player p) => <String, dynamic>{
        'id': p.id,
        'name': p.name,
        'avatarIndex': p.avatarIndex,
        'cash': p.cash.minor,
        'holdings': p.holdings,
        'liabilities': p.liabilities.minor,
        'dividends': p.dividends.minor,
        'loans': <Map<String, dynamic>>[
          for (final Loan l in p.loans) loanToJson(l),
        ],
        'status': p.status.name,
        'exitNetWorth': p.exitNetWorth?.minor,
        'exitRank': p.exitRank,
      };

  static Player playerFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'player');
    return Player(
      id: _str(j['id'], 'player id'),
      name: _str(j['name'], 'player name'),
      avatarIndex: _int(j['avatarIndex'], 'avatarIndex'),
      cash: _money(j['cash'], 'cash'),
      holdings: <String, int>{
        for (final MapEntry<String, dynamic> e
            in _map(j['holdings'], 'holdings').entries)
          e.key: _int(e.value, 'holding'),
      },
      liabilities: _money(j['liabilities'], 'liabilities'),
      dividends: _money(j['dividends'], 'dividends'),
      loans: <Loan>[
        for (final Object? l in _list(j['loans'], 'loans')) loanFromJson(l),
      ],
      status: _enum(PlayerStatus.values, j['status'], 'status'),
      exitNetWorth: _moneyOrNull(j['exitNetWorth'], 'exitNetWorth'),
      exitRank: j['exitRank'] == null ? null : _int(j['exitRank'], 'exitRank'),
    );
  }

  // ----------------------------------------------------------- game records

  static Map<String, dynamic> tradeToJson(TradeRecord t) => <String, dynamic>{
        'sequence': t.sequence,
        'round': t.round,
        'opportunity': t.opportunity,
        'playerId': t.playerId,
        'type': t.type.name,
        'companyId': t.companyId,
        'quantity': t.quantity,
        'unitPrice': t.unitPrice?.minor,
        'total': t.total.minor,
      };

  static TradeRecord tradeFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'trade');
    return TradeRecord(
      sequence: _int(j['sequence'], 'sequence'),
      round: _int(j['round'], 'round'),
      opportunity: _int(j['opportunity'], 'opportunity'),
      playerId: _str(j['playerId'], 'playerId'),
      type: _enum(TradeType.values, j['type'], 'trade type'),
      companyId: j['companyId'] as String?,
      quantity: _int(j['quantity'], 'quantity'),
      unitPrice: _moneyOrNull(j['unitPrice'], 'unitPrice'),
      total: _money(j['total'], 'total'),
    );
  }

  static Map<String, dynamic> _effectToJson(CardEffect e) => <String, dynamic>{
        'cardId': e.cardId,
        'cardName': e.cardName,
        'playerId': e.playerId,
        'amount': e.amount.minor,
        'cancelled': e.cancelled,
      };

  static CardEffect _effectFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'effect');
    return CardEffect(
      cardId: _str(j['cardId'], 'cardId'),
      cardName: _str(j['cardName'], 'cardName'),
      playerId: _str(j['playerId'], 'playerId'),
      amount: _money(j['amount'], 'amount'),
      cancelled: _bool(j['cancelled'], 'cancelled'),
    );
  }

  static Map<String, dynamic> _resultToJson(CompanyRoundResult r) =>
      <String, dynamic>{
        'companyId': r.companyId,
        'priceBefore': r.priceBefore.minor,
        'priceAfter': r.priceAfter.minor,
        'effects': <Map<String, dynamic>>[
          for (final CardEffect e in r.effects) _effectToJson(e),
        ],
        'positiveTotal': r.positiveTotal.minor,
        'negativeTotal': r.negativeTotal.minor,
        'fraudAdjustment': r.fraudAdjustment.minor,
        'circuitAdjustment': r.circuitAdjustment.minor,
        'limitAdjustment': r.limitAdjustment.minor,
        'cancelledCardId': r.cancelledCardId,
        'circuitNote': r.circuitNote,
        'hitMax': r.hitMax,
        'hitMin': r.hitMin,
        'bankrupt': r.bankrupt,
      };

  static CompanyRoundResult _resultFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'company result');
    return CompanyRoundResult(
      companyId: _str(j['companyId'], 'companyId'),
      priceBefore: _money(j['priceBefore'], 'priceBefore'),
      priceAfter: _money(j['priceAfter'], 'priceAfter'),
      effects: <CardEffect>[
        for (final Object? e in _list(j['effects'], 'effects'))
          _effectFromJson(e),
      ],
      positiveTotal: _money(j['positiveTotal'], 'positiveTotal'),
      negativeTotal: _money(j['negativeTotal'], 'negativeTotal'),
      fraudAdjustment: _money(j['fraudAdjustment'], 'fraudAdjustment'),
      circuitAdjustment: _money(j['circuitAdjustment'], 'circuitAdjustment'),
      limitAdjustment: _money(j['limitAdjustment'], 'limitAdjustment'),
      cancelledCardId: j['cancelledCardId'] as String?,
      circuitNote: j['circuitNote'] as String?,
      hitMax: _bool(j['hitMax'], 'hitMax'),
      hitMin: _bool(j['hitMin'], 'hitMin'),
      bankrupt: _bool(j['bankrupt'], 'bankrupt'),
    );
  }

  static Map<String, dynamic> summaryToJson(RoundSummary s) =>
      <String, dynamic>{
        'round': s.round,
        'companies': <Map<String, dynamic>>[
          for (final CompanyRoundResult r in s.companies) _resultToJson(r),
        ],
        'revealedByPlayer': <String, dynamic>{
          for (final MapEntry<String, List<GameCard>> e
              in s.revealedByPlayer.entries)
            e.key: <Map<String, dynamic>>[
              for (final GameCard c in e.value) cardToJson(c),
            ],
        },
        'netWorths': <String, int>{
          for (final MapEntry<String, Money> e in s.netWorths.entries)
            e.key: e.value.minor,
        },
        'defaultedLoanIds': s.defaultedLoanIds,
      };

  static RoundSummary summaryFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'summary');
    return RoundSummary(
      round: _int(j['round'], 'round'),
      companies: <CompanyRoundResult>[
        for (final Object? r in _list(j['companies'], 'companies'))
          _resultFromJson(r),
      ],
      revealedByPlayer: _cardMap(j['revealedByPlayer'], 'revealedByPlayer'),
      netWorths: <String, Money>{
        for (final MapEntry<String, dynamic> e
            in _map(j['netWorths'], 'netWorths').entries)
          e.key: _money(e.value, 'net worth'),
      },
      defaultedLoanIds: <String>[
        for (final Object? id in _list(j['defaultedLoanIds'], 'loan ids'))
          _str(id, 'loan id'),
      ],
    );
  }

  static Map<String, dynamic> finalToJson(FinalResults f) => <String, dynamic>{
        'reason': f.reason,
        'round': f.round,
        'standings': <Map<String, dynamic>>[
          for (final FinalStanding s in f.standings)
            <String, dynamic>{
              'playerId': s.playerId,
              'name': s.name,
              'rank': s.rank,
              'status': s.status.name,
              'cash': s.cash.minor,
              'sharesValue': s.sharesValue.minor,
              'liabilities': s.liabilities.minor,
              'dividends': s.dividends.minor,
              'netWorth': s.netWorth.minor,
              'profitLoss': s.profitLoss.minor,
            },
        ],
      };

  static FinalResults finalFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'final results');
    return FinalResults(
      reason: _str(j['reason'], 'reason'),
      round: _int(j['round'], 'round'),
      standings: <FinalStanding>[
        for (final Object? item in _list(j['standings'], 'standings'))
          () {
            final Map<String, dynamic> s = _map(item, 'standing');
            return FinalStanding(
              playerId: _str(s['playerId'], 'playerId'),
              name: _str(s['name'], 'name'),
              rank: _int(s['rank'], 'rank'),
              status: _enum(PlayerStatus.values, s['status'], 'status'),
              cash: _money(s['cash'], 'cash'),
              sharesValue: _money(s['sharesValue'], 'sharesValue'),
              liabilities: _money(s['liabilities'], 'liabilities'),
              dividends: _money(s['dividends'], 'dividends'),
              netWorth: _money(s['netWorth'], 'netWorth'),
              profitLoss: _money(s['profitLoss'], 'profitLoss'),
            );
          }(),
      ],
    );
  }

  // ------------------------------------------------------------- game state

  /// The PUBLIC part of a game: hands, deck and seed are never written.
  static Map<String, dynamic> publicStateToJson(GameState s) =>
      <String, dynamic>{
        'config': configToJson(s.config),
        'companies': <Map<String, dynamic>>[
          for (final Company c in s.companies) companyToJson(c),
        ],
        'players': <Map<String, dynamic>>[
          for (final Player p in s.players) playerToJson(p),
        ],
        'phase': s.phase.name,
        'round': s.round,
        'opportunity': s.opportunity,
        'turnOrder': s.turnOrder,
        'turnIndex': s.turnIndex,
        'starterId': s.starterId,
        'trades': <Map<String, dynamic>>[
          for (final TradeRecord t in s.trades) tradeToJson(t),
        ],
        'processedCommandIds': s.processedCommandIds.toList(),
        'discard': <Map<String, dynamic>>[
          for (final GameCard c in s.discard) cardToJson(c),
        ],
        'pendingActions': <Map<String, dynamic>>[
          for (final PendingAction a in s.pendingActions)
            <String, dynamic>{
              'cardId': a.cardId,
              'kind': a.kind.name,
              'playerId': a.playerId,
              'companyId': a.companyId,
            },
        ],
        'cancellations': s.cancellations,
        'roundResolved': s.roundResolved,
        'lastSummary':
            s.lastSummary == null ? null : summaryToJson(s.lastSummary!),
        'endVotes': s.endVotes.toList(),
        'finalResults':
            s.finalResults == null ? null : finalToJson(s.finalResults!),
      };

  static GameState publicStateFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'game state');
    return GameState(
      config: configFromJson(j['config']),
      companies: <Company>[
        for (final Object? c in _list(j['companies'], 'companies'))
          companyFromJson(c),
      ],
      players: <Player>[
        for (final Object? p in _list(j['players'], 'players'))
          playerFromJson(p),
      ],
      phase: _enum(GamePhase.values, j['phase'], 'phase'),
      round: _int(j['round'], 'round'),
      opportunity: _int(j['opportunity'], 'opportunity'),
      turnOrder: <String>[
        for (final Object? id in _list(j['turnOrder'], 'turnOrder'))
          _str(id, 'player id'),
      ],
      turnIndex: _int(j['turnIndex'], 'turnIndex'),
      starterId: _str(j['starterId'], 'starterId'),
      trades: <TradeRecord>[
        for (final Object? t in _list(j['trades'], 'trades')) tradeFromJson(t),
      ],
      processedCommandIds: <String>{
        for (final Object? id in _list(j['processedCommandIds'], 'ids'))
          _str(id, 'command id'),
      },
      discard: _cards(j['discard'], 'discard'),
      pendingActions: <PendingAction>[
        for (final Object? item in _list(j['pendingActions'], 'pending'))
          () {
            final Map<String, dynamic> a = _map(item, 'pending action');
            return PendingAction(
              cardId: _str(a['cardId'], 'cardId'),
              kind: _enum(ActionKind.values, a['kind'], 'action'),
              playerId: _str(a['playerId'], 'playerId'),
              companyId: _str(a['companyId'], 'companyId'),
            );
          }(),
      ],
      cancellations: <String, String>{
        for (final MapEntry<String, dynamic> e
            in _map(j['cancellations'], 'cancellations').entries)
          e.key: _str(e.value, 'card id'),
      },
      roundResolved: _bool(j['roundResolved'], 'roundResolved'),
      lastSummary:
          j['lastSummary'] == null ? null : summaryFromJson(j['lastSummary']),
      endVotes: <String>{
        for (final Object? id in _list(j['endVotes'], 'endVotes'))
          _str(id, 'player id'),
      },
      finalResults:
          j['finalResults'] == null ? null : finalFromJson(j['finalResults']),
    );
  }

  // -------------------------------------------------------------- save file

  /// The COMPLETE game, including every hand, the deck and the seed, so a
  /// game can be saved on the host's own device and resumed later.
  ///
  /// This is private data. It must only be written to the device's own
  /// storage and must never be sent to another phone.
  static Map<String, dynamic> saveToJson(GameState s) => <String, dynamic>{
        ...publicStateToJson(s),
        'hands': <String, dynamic>{
          for (final MapEntry<String, List<GameCard>> e in s.hands.entries)
            e.key: <Map<String, dynamic>>[
              for (final GameCard c in e.value) cardToJson(c),
            ],
        },
        'deck': <Map<String, dynamic>>[
          for (final GameCard c in s.deck) cardToJson(c),
        ],
        'seed': s.seed,
      };

  static GameState saveFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'saved game');
    final GameState pub = publicStateFromJson(j);
    return pub.copyWith(
      hands: _cardMap(j['hands'], 'hands'),
      deck: _cards(j['deck'], 'deck'),
      seed: _int(j['seed'], 'seed'),
    );
  }

  // ------------------------------------------------------------ player view

  static Map<String, dynamic> viewToJson(PlayerView v) => <String, dynamic>{
        'playerId': v.playerId,
        'state': publicStateToJson(v.publicState),
        'myHand': <Map<String, dynamic>>[
          for (final GameCard c in v.myHand) cardToJson(c),
        ],
        'handSizes': v.handSizes,
        'deckSize': v.deckSize,
        'revealedCards': <String, dynamic>{
          for (final MapEntry<String, List<GameCard>> e
              in v.revealedCards.entries)
            e.key: <Map<String, dynamic>>[
              for (final GameCard c in e.value) cardToJson(c),
            ],
        },
      };

  static PlayerView viewFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'view');
    return PlayerView(
      playerId: _str(j['playerId'], 'playerId'),
      publicState: publicStateFromJson(j['state']),
      myHand: _cards(j['myHand'], 'myHand'),
      handSizes: <String, int>{
        for (final MapEntry<String, dynamic> e
            in _map(j['handSizes'], 'handSizes').entries)
          e.key: _int(e.value, 'hand size'),
      },
      deckSize: _int(j['deckSize'], 'deckSize'),
      revealedCards: _cardMap(j['revealedCards'], 'revealedCards'),
    );
  }

  /// Rebuilds a [GameState] a client can show: the public state plus the
  /// viewer's own cards, plus the other players' revealed passive cards
  /// during the round-end reveal. Nothing hidden is added.
  static GameState stateForViewer(PlayerView v) {
    final Map<String, List<GameCard>> hands = <String, List<GameCard>>{
      ...v.revealedCards,
      v.playerId: v.myHand,
    };
    return v.publicState.copyWith(hands: hands);
  }

  // --------------------------------------------------------------- commands

  static Map<String, dynamic> commandToJson(Command c) {
    final Map<String, dynamic> base = <String, dynamic>{
      'commandId': c.commandId,
      'playerId': c.playerId,
    };
    switch (c) {
      case BuyShares b:
        return <String, dynamic>{
          ...base,
          'type': 'buy',
          'companyId': b.companyId,
          'quantity': b.quantity,
        };
      case SellShares sl:
        return <String, dynamic>{
          ...base,
          'type': 'sell',
          'companyId': sl.companyId,
          'quantity': sl.quantity,
        };
      case PassTurn _:
        return <String, dynamic>{...base, 'type': 'pass'};
      case LeaveGame _:
        return <String, dynamic>{...base, 'type': 'leave'};
      case PlayActionCard ac:
        return <String, dynamic>{
          ...base,
          'type': 'action',
          'cardId': ac.cardId,
          'companyId': ac.companyId,
          'quantity': ac.quantity,
          'targetPlayerId': ac.targetPlayerId,
        };
      case CancelNegativeCard cn:
        return <String, dynamic>{
          ...base,
          'type': 'cancel',
          'companyId': cn.companyId,
          'cardId': cn.cardId,
        };
      case RepayLoan rp:
        return <String, dynamic>{
          ...base,
          'type': 'repay',
          'loanId': rp.loanId,
          'amount': rp.amount.minor,
        };
      case VoteEndGame vt:
        return <String, dynamic>{
          ...base,
          'type': 'voteEnd',
          'inFavour': vt.inFavour,
        };
    }
  }

  static Command commandFromJson(Object? raw) {
    final Map<String, dynamic> j = _map(raw, 'command');
    final String id = _str(j['commandId'], 'commandId');
    final String player = _str(j['playerId'], 'playerId');
    switch (j['type']) {
      case 'buy':
        return BuyShares(
          commandId: id,
          playerId: player,
          companyId: _str(j['companyId'], 'companyId'),
          quantity: _int(j['quantity'], 'quantity'),
        );
      case 'sell':
        return SellShares(
          commandId: id,
          playerId: player,
          companyId: _str(j['companyId'], 'companyId'),
          quantity: _int(j['quantity'], 'quantity'),
        );
      case 'pass':
        return PassTurn(commandId: id, playerId: player);
      case 'leave':
        return LeaveGame(commandId: id, playerId: player);
      case 'action':
        return PlayActionCard(
          commandId: id,
          playerId: player,
          cardId: _str(j['cardId'], 'cardId'),
          companyId: j['companyId'] as String?,
          quantity: j['quantity'] == null ? null : _int(j['quantity'], 'quantity'),
          targetPlayerId: j['targetPlayerId'] as String?,
        );
      case 'cancel':
        return CancelNegativeCard(
          commandId: id,
          playerId: player,
          companyId: _str(j['companyId'], 'companyId'),
          cardId: _str(j['cardId'], 'cardId'),
        );
      case 'repay':
        return RepayLoan(
          commandId: id,
          playerId: player,
          loanId: _str(j['loanId'], 'loanId'),
          amount: _money(j['amount'], 'amount'),
        );
      case 'voteEnd':
        return VoteEndGame(
          commandId: id,
          playerId: player,
          inFavour: j['inFavour'] == null ? true : _bool(j['inFavour'], 'inFavour'),
        );
      default:
        throw FormatException('Unknown command type: ${j['type']}');
    }
  }

  // ------------------------------------------------------------ text helpers

  /// Encodes a message as one line of JSON text.
  static String encode(Map<String, dynamic> message) => jsonEncode(message);

  /// Decodes one line of JSON text into a map, or throws a [FormatException].
  static Map<String, dynamic> decode(String text) {
    final Object? value = jsonDecode(text);
    return _map(value, 'message');
  }
}
