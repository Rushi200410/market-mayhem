import 'package:flutter/material.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';

/// A player's name, or "-" when there is nobody.
String nameOf(GameState game, String? playerId) {
  if (playerId == null) return '-';
  return game.findPlayer(playerId)?.name ?? playerId;
}

/// How the company's price changed in its most recent move.
Money lastChange(Company company) {
  final List<Money> history = company.priceHistory;
  if (history.length < 2) return Money.zero;
  return history[history.length - 1] - history[history.length - 2];
}

/// The viewer's rank on the leaderboard (1 = richest).
int rankOf(GameState game, String playerId) {
  for (final RankEntry entry in leaderboard(game)) {
    if (entry.playerId == playerId) return entry.rank;
  }
  return 0;
}

/// Companies the player is Chairman of.
List<Company> chairmanships(GameState game, String playerId) => <Company>[
      for (final Company c in game.companies)
        if (chairmanOf(game, c.id) == playerId) c,
    ];

/// "5" for 5.0, "2.5" for 2.5.
String trimNumber(double value) =>
    value == value.roundToDouble() ? value.round().toString() : value.toString();

/// A short ticker-style code: "Reliance" -> "RELI", "Tata Motors" -> "TATA".
String shortCode(String name) {
  final String first = name.trim().split(RegExp(r'\s+')).first;
  final String letters = first.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  final String code = (letters.isEmpty ? name : letters).toUpperCase();
  return code.length <= 4 ? code : code.substring(0, 4);
}

const List<Color> _companyColors = <Color>[
  Color(0xFF4DA3FF),
  Color(0xFFFF7A59),
  Color(0xFF9B6BFF),
  Color(0xFF2ECC71),
  Color(0xFFFFB020),
  Color(0xFF1FC7C7),
  Color(0xFFFF5C93),
  Color(0xFFB5D334),
  Color(0xFF7A8CFF),
  Color(0xFFE08A3C),
];

/// A steady accent colour per company (ids look like "co7").
Color companyColor(String companyId) {
  final int n = int.tryParse(companyId.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
  return _companyColors[n % _companyColors.length];
}

/// One line describing a past move, for the table activity feed.
String describeTrade(GameState game, TradeRecord t) {
  final String who = nameOf(game, t.playerId);
  final String company = t.companyId == null
      ? ''
      : (game.findCompany(t.companyId!)?.name ?? t.companyId!);
  switch (t.type) {
    case TradeType.buy:
      return '$who bought ${t.quantity} × $company'
          '${t.unitPrice == null ? '' : ' @ ${rupees(t.unitPrice!)}'}';
    case TradeType.sell:
      return '$who sold ${t.quantity} × $company'
          '${t.unitPrice == null ? '' : ' @ ${rupees(t.unitPrice!)}'}';
    case TradeType.pass:
      return '$who passed';
    case TradeType.action:
      return company.isEmpty
          ? '$who played an action card'
          : '$who played an action card on $company';
    case TradeType.repay:
      return '$who repaid a loan';
  }
}

/// Icon and colour for a move type.
(IconData, Color) tradeStyle(TradeType type, Color bull, Color bear, Color gold, Color muted) {
  switch (type) {
    case TradeType.buy:
      return (Icons.add_shopping_cart, bull);
    case TradeType.sell:
      return (Icons.sell, bear);
    case TradeType.pass:
      return (Icons.skip_next, muted);
    case TradeType.action:
      return (Icons.bolt, gold);
    case TradeType.repay:
      return (Icons.account_balance, gold);
  }
}
