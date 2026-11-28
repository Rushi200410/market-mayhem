import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../game/game_controller.dart';
import 'game_helpers.dart';

String _cardLine(GameState game, GameCard card) {
  if (card.isMarketWide) {
    final double pct = card.marketBp! / 100;
    return 'All companies ${pct > 0 ? '+' : ''}${trimNumber(pct)}%';
  }
  if (card.delta != null) {
    final Company? c = game.findCompany(card.companyId ?? '');
    return '${c?.name ?? card.companyId} ${rupees(card.delta!, plus: true)}';
  }
  return card.description;
}

/// Shows the current viewer's private cards, with a hide toggle.
void showCardsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.navy800,
    builder: (BuildContext ctx) => const _CardsSheet(),
  );
}

class _CardsSheet extends ConsumerWidget {
  const _CardsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameUiState ui = ref.watch(gameControllerProvider);
    final GameState? game = ui.game;
    final String? viewer = ui.viewerId;
    if (game == null || viewer == null) return const SizedBox.shrink();
    final PlayerView view = viewFor(game, viewer);
    final bool myTurn = game.currentPlayerId == viewer;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (BuildContext ctx, ScrollController scroll) => Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text('My cards (${view.myHand.length})',
                      style: const TextStyle(
                          color: AppColors.gold,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                ),
                TextButton.icon(
                  onPressed:
                      ref.read(gameControllerProvider.notifier).toggleCards,
                  icon: Icon(ui.cardsVisible
                      ? Icons.visibility_off
                      : Icons.visibility),
                  label: Text(ui.cardsVisible ? 'Hide' : 'Show'),
                ),
              ],
            ),
          ),
          Expanded(
            child: !ui.cardsVisible
                ? const Center(
                    child: Text('Cards hidden',
                        style: TextStyle(color: AppColors.textMuted)))
                : ListView(
                    controller: scroll,
                    padding: const EdgeInsets.all(12),
                    children: <Widget>[
                      for (final GameCard card in view.myHand)
                        _CardTile(
                          game: game,
                          card: card,
                          canPlay: myTurn && card.isAction,
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _CardTile extends ConsumerWidget {
  const _CardTile({
    required this.game,
    required this.card,
    required this.canPlay,
  });

  final GameState game;
  final GameCard card;
  final bool canPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Color color = card.isAction
        ? AppColors.gold
        : (card.isPositive ? AppColors.bull : AppColors.bear);
    return Card(
      color: AppColors.navy700,
      child: ListTile(
        leading: Icon(card.isAction ? Icons.bolt : Icons.style, color: color),
        title: Text(card.name,
            style: TextStyle(color: color, fontWeight: FontWeight.w700)),
        subtitle: Text(
          card.isAction ? card.description : _cardLine(game, card),
          style: const TextStyle(color: AppColors.textMuted),
        ),
        trailing: card.isAction
            ? TextButton(
                onPressed: canPlay ? () => _play(context, ref) : null,
                child: const Text('Play'),
              )
            : null,
      ),
    );
  }

  Future<void> _play(BuildContext context, WidgetRef ref) async {
    final GameController ctl = ref.read(gameControllerProvider.notifier);
    final ActionKind kind = card.action!;
    final bool needsCompany = kind != ActionKind.currencyUp &&
        kind != ActionKind.currencyDown;
    final bool needsQty =
        kind == ActionKind.rightsIssue || kind == ActionKind.loanOnStock;
    final bool needsTarget = kind == ActionKind.currencyDown;

    String? companyId;
    String? target;
    int? qty;

    if (needsCompany || needsQty || needsTarget) {
      final _ActionChoice? choice = await showDialog<_ActionChoice>(
        context: context,
        builder: (BuildContext ctx) => _ActionDialog(
          game: game,
          me: ref.read(gameControllerProvider).viewerId,
          card: card,
          needsCompany: needsCompany,
          needsQty: needsQty,
          needsTarget: needsTarget,
        ),
      );
      if (choice == null) return;
      companyId = choice.companyId;
      target = choice.target;
      qty = choice.quantity;
    }

    ctl.playAction(card.id,
        companyId: companyId, quantity: qty, targetPlayerId: target);
    if (context.mounted) {
      Navigator.of(context).popUntil(ModalRoute.withName('/game'));
    }
  }
}

class _ActionChoice {
  const _ActionChoice(this.companyId, this.quantity, this.target);
  final String? companyId;
  final int? quantity;
  final String? target;
}

class _ActionDialog extends StatefulWidget {
  const _ActionDialog({
    required this.game,
    required this.me,
    required this.card,
    required this.needsCompany,
    required this.needsQty,
    required this.needsTarget,
  });

  final GameState game;
  final String? me;
  final GameCard card;
  final bool needsCompany;
  final bool needsQty;
  final bool needsTarget;

  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> {
  String? _company;
  String? _target; // null = everyone else (Currency -10%)
  final TextEditingController _qty = TextEditingController(text: '10');

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final GameState game = widget.game;
    final String? me = widget.me;
    return AlertDialog(
      backgroundColor: AppColors.navy800,
      title: Text(widget.card.name,
          style: const TextStyle(color: AppColors.gold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(widget.card.description,
              style: const TextStyle(color: AppColors.textMuted)),
          const SizedBox(height: 12),
          if (widget.needsCompany)
            DropdownButtonFormField<String>(
              value: _company,
              hint: const Text('Company'),
              items: <DropdownMenuItem<String>>[
                for (final Company c in game.companies)
                  DropdownMenuItem<String>(value: c.id, child: Text(c.name)),
              ],
              onChanged: (String? v) => setState(() => _company = v),
            ),
          if (widget.needsQty)
            TextField(
              controller: _qty,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Shares'),
            ),
          if (widget.needsTarget)
            DropdownButtonFormField<String?>(
              value: _target,
              items: <DropdownMenuItem<String?>>[
                const DropdownMenuItem<String?>(
                    value: null, child: Text('Everyone else')),
                for (final Player p in game.activePlayers)
                  if (p.id != me)
                    DropdownMenuItem<String?>(value: p.id, child: Text(p.name)),
              ],
              onChanged: (String? v) => setState(() => _target = v),
            ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            if (widget.needsCompany && _company == null) return;
            Navigator.of(context).pop(_ActionChoice(
              _company,
              widget.needsQty ? int.tryParse(_qty.text.trim()) : null,
              _target,
            ));
          },
          child: const Text('Play card'),
        ),
      ],
    );
  }
}

/// Loan list with a repay dialog.
void showLoansSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.navy800,
    builder: (BuildContext ctx) => const _LoansSheet(),
  );
}

class _LoansSheet extends ConsumerWidget {
  const _LoansSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameUiState ui = ref.watch(gameControllerProvider);
    final GameState? game = ui.game;
    final String? id = ui.viewerId;
    final Player? me = id == null ? null : game?.findPlayer(id);
    if (game == null || me == null) return const SizedBox.shrink();

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        const Text('My loans',
            style: TextStyle(
                color: AppColors.gold,
                fontSize: 20,
                fontWeight: FontWeight.w800)),
        for (final Loan loan in me.loans)
          ListTile(
            title: Text(
              '${game.findCompany(loan.companyId)?.name ?? loan.companyId} · '
              '${loan.collateralShares} shares pledged',
              style: const TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: Text(
              'Owe ${rupees(loan.outstanding)} · taken in round ${loan.roundTaken}',
              style: const TextStyle(color: AppColors.textMuted),
            ),
            trailing: TextButton(
              onPressed: () => _repay(context, ref, loan),
              child: const Text('Repay'),
            ),
          ),
      ],
    );
  }

  Future<void> _repay(BuildContext context, WidgetRef ref, Loan loan) async {
    final TextEditingController input =
        TextEditingController(text: '${loan.outstanding.minor ~/ 100}');
    final Money? amount = await showDialog<Money>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: AppColors.navy800,
        title: const Text('Repay loan'),
        content: TextField(
          controller: input,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Amount (₹)'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(parseRupees(input.text)),
            child: const Text('Repay'),
          ),
        ],
      ),
    );
    input.dispose();
    if (amount == null) return;
    ref.read(gameControllerProvider.notifier).repay(loan.id, amount);
    if (context.mounted) {
      Navigator.of(context).popUntil(ModalRoute.withName('/game'));
    }
  }
}
