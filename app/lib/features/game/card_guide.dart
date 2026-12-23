import 'package:flutter/material.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import 'game_helpers.dart';

/// Plain-words help for one action card. Numbers come from the game's rules,
/// so the text is always correct for this game.
class CardGuide {
  const CardGuide({
    required this.title,
    required this.what,
    required this.tip,
    required this.timing,
  });

  final String title;
  final String what;
  final String tip;
  final ActionTiming timing;

  String get whenText => timing == ActionTiming.yourTurn
      ? 'Play on your turn (uses your action)'
      : 'Play at round end, when the cards are opened';
}

String _pct(int bp) => '${trimNumber(bp / 100)}%';

CardGuide guideFor(ActionKind kind, ActionRules r) {
  switch (kind) {
    case ActionKind.loanOnStock:
      return CardGuide(
        title: 'Loan on Stock',
        timing: kind.timing,
        what: 'Pledge some of your shares and borrow ${_pct(r.loanLtvBp)} of '
            'their value as cash right now. ${_pct(r.loanInterestBp)} interest '
            'is added every round. If it is not repaid within '
            '${r.loanMaxRounds} rounds the bank takes the pledged shares. '
            'Pledged shares cannot be sold.',
        tip: 'Good when you need cash to buy more. Repay from the Loans button.',
      );
    case ActionKind.dividend:
      return CardGuide(
        title: 'Dividend',
        timing: kind.timing,
        what: 'Choose a company you own. EVERY holder of it, you and your '
            'rivals, gets ${_pct(r.dividendBp)} of the value of their shares '
            'in cash.',
        tip: 'Best when you own most of that company, so you get most of it.',
      );
    case ActionKind.rightsIssue:
      return CardGuide(
        title: 'Rights Issue',
        timing: kind.timing,
        what: 'Buy extra shares of a company you already own, '
            '${_pct(r.rightsDiscountBp)} cheaper than the market price. You '
            'can buy up to ${_pct(r.rightsMaxBp)} of what you already hold.',
        tip: 'A cheap way to grow a stake or reach 51% and become Chairman.',
      );
    case ActionKind.fraud:
      return CardGuide(
        title: 'Fraud',
        timing: kind.timing,
        what: 'Choose a company. Its price falls ${_pct(r.fraudBp)} this '
            'round, on top of whatever the cards do.',
        tip: 'Aim it at a company your rivals own and you do not.',
      );
    case ActionKind.buyerCircuitFilter:
      return CardGuide(
        title: 'Buyer Circuit Filter',
        timing: kind.timing,
        what: 'Choose a company. It cannot rise more than ${_pct(r.buyerCapBp)} '
            'this round, even if the cards say more.',
        tip: 'Stops a rival\'s company from running away.',
      );
    case ActionKind.sellerCircuitFilter:
      return CardGuide(
        title: 'Seller Circuit Filter',
        timing: kind.timing,
        what: 'Choose a company. It cannot fall more than '
            '${_pct(r.sellerFloorBp)} this round, even if the cards say more.',
        tip: 'Protects your shares when you expect a crash.',
      );
    case ActionKind.currencyUp:
      return CardGuide(
        title: 'Currency +${_pct(r.currencyUpBp)}',
        timing: kind.timing,
        what: 'Your cash grows by ${_pct(r.currencyUpBp)} straight away.',
        tip: 'More cash = a bigger result. Better when you hold a lot of cash.',
      );
    case ActionKind.currencyDown:
      return CardGuide(
        title: 'Currency -${_pct(r.currencyDownBp)}',
        timing: kind.timing,
        what: 'A rival you choose (or everyone else) loses '
            '${_pct(r.currencyDownBp)} of their cash.',
        tip: 'Hit the richest rival, or everybody if you are cash-poor.',
      );
    case ActionKind.priceRewind:
      return CardGuide(
        title: 'Price Rewind',
        timing: kind.timing,
        what: 'Choose a company. Everything that happens to its price this '
            'round is undone: it stays at today\'s price.',
        tip: 'Dodge a crash on your company, or block a rival\'s rally.',
      );
  }
}

/// "If you play it now, this happens." Null when more choices are needed.
String? previewFor(
  GameState game,
  Player me,
  ActionKind kind, {
  String? companyId,
  int? quantity,
  String? targetId,
}) {
  final ActionRules r = game.config.rules;
  final RoundingMode mode = game.config.roundingMode;
  final Company? c = companyId == null ? null : game.findCompany(companyId);

  switch (kind) {
    case ActionKind.currencyUp:
      final Money gain = me.cash.percentBp(r.currencyUpBp, mode);
      return 'You gain ${rupees(gain)}: cash ${rupees(me.cash)} '
          'becomes ${rupees(me.cash + gain)}.';
    case ActionKind.currencyDown:
      Money total = Money.zero;
      int count = 0;
      for (final Player p in game.activePlayers) {
        if (p.id == me.id) continue;
        if (targetId != null && p.id != targetId) continue;
        total = total + p.cash.percentBp(r.currencyDownBp, mode);
        count++;
      }
      return count == 0
          ? null
          : 'Rivals lose ${rupees(total)} in total '
              '($count player${count == 1 ? '' : 's'}).';
    case ActionKind.dividend:
      if (c == null) return null;
      final int mine = me.sharesOf(c.id);
      if (mine == 0) return 'You own no ${c.name} shares, so you cannot play this.';
      Money mineGet = Money.zero;
      Money othersGet = Money.zero;
      for (final Player p in game.activePlayers) {
        final Money pay =
            c.price.times(p.sharesOf(c.id)).percentBp(r.dividendBp, mode);
        if (p.id == me.id) {
          mineGet = pay;
        } else {
          othersGet = othersGet + pay;
        }
      }
      return 'You receive ${rupees(mineGet)}. Rivals receive '
          '${rupees(othersGet)} between them.';
    case ActionKind.rightsIssue:
      if (c == null) return null;
      final int owned = me.sharesOf(c.id);
      final int most = owned * r.rightsMaxBp ~/ 10000;
      final Money issue = c.price.percentBp(10000 - r.rightsDiscountBp, mode);
      if (quantity == null || quantity <= 0) {
        return 'You may buy 1 to $most ${c.name} shares at ${rupees(issue)} '
            'each (market ${rupees(c.price)}).';
      }
      return 'Buy $quantity shares at ${rupees(issue)} = '
          '${rupees(issue.times(quantity))} (you save '
          '${rupees((c.price - issue).times(quantity))}). Limit $most.';
    case ActionKind.loanOnStock:
      if (c == null) return null;
      final int free = me.sharesOf(c.id) - me.pledgedShares(c.id);
      if (quantity == null || quantity <= 0) {
        return 'You can pledge up to $free ${c.name} shares.';
      }
      final Money cash =
          c.price.times(quantity).percentBp(r.loanLtvBp, mode);
      return 'You receive ${rupees(cash)} now and owe it back plus '
          '${_pct(r.loanInterestBp)} interest each round.';
    case ActionKind.fraud:
      if (c == null) return null;
      final Money drop = c.price.percentBp(r.fraudBp, mode);
      return '${c.name} loses about ${rupees(drop)} per share '
          '(from ${rupees(c.price)}).';
    case ActionKind.buyerCircuitFilter:
      if (c == null) return null;
      final Money cap = c.price.percentBp(r.buyerCapBp, mode);
      return '${c.name} can rise at most ${rupees(cap)} this round.';
    case ActionKind.sellerCircuitFilter:
      if (c == null) return null;
      final Money floorAmount = c.price.percentBp(r.sellerFloorBp, mode);
      return '${c.name} can fall at most ${rupees(floorAmount)} this round.';
    case ActionKind.priceRewind:
      if (c == null) return null;
      return '${c.name} stays at ${rupees(c.price)} this round.';
  }
}

/// A small "when to play it" badge.
class TimingChip extends StatelessWidget {
  const TimingChip(this.timing, {super.key});

  final ActionTiming timing;

  @override
  Widget build(BuildContext context) {
    final bool turn = timing == ActionTiming.yourTurn;
    final Color color = turn ? AppColors.bull : AppColors.gold;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color),
      ),
      child: Text(
        turn ? 'Your turn' : 'Round end',
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// Opens a card's explanation.
Future<void> showCardGuide(
    BuildContext context, ActionKind kind, ActionRules rules) {
  final CardGuide g = guideFor(kind, rules);
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      backgroundColor: AppColors.navy800,
      title: Text(g.title, style: const TextStyle(color: AppColors.gold)),
      content: GuideBody(guide: g),
      actions: <Widget>[
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(), child: const Text('Got it')),
      ],
    ),
  );
}

class GuideBody extends StatelessWidget {
  const GuideBody({super.key, required this.guide});

  final CardGuide guide;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        TimingChip(guide.timing),
        const SizedBox(height: 4),
        Text(guide.whenText,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        const SizedBox(height: 8),
        Text(guide.what,
            style: const TextStyle(color: AppColors.textPrimary, height: 1.35)),
        const SizedBox(height: 8),
        Text('Tip: ${guide.tip}',
            style: const TextStyle(color: AppColors.gold, fontSize: 12)),
      ],
    );
  }
}
