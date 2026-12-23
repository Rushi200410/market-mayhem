import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../game/game_controller.dart';
import 'card_guide.dart';
import 'game_card_view.dart';

/// Shows the current viewer's private cards, with a hide toggle.
///
/// [asPlayer] is used at round end in Pass & Play, where nobody's turn is
/// current: it names whose cards to show.
void showCardsSheet(BuildContext context, {String? asPlayer}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.navy800,
    builder: (BuildContext ctx) => _CardsSheet(asPlayer: asPlayer),
  );
}

class _CardsSheet extends ConsumerWidget {
  const _CardsSheet({this.asPlayer});

  final String? asPlayer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameUiState ui = ref.watch(gameControllerProvider);
    final GameState? game = ui.game;
    final String? viewer = asPlayer ?? ui.viewerId;
    if (game == null || viewer == null) return const SizedBox.shrink();
    final PlayerView view = viewFor(game, viewer);
    final bool myTurn = game.currentPlayerId == viewer;
    final bool endWindow =
        game.phase == GamePhase.roundEnd && !game.roundResolved;
    final bool strict = game.config.rules.strictTiming;

    // Which action cards may be played right now.
    bool canPlay(GameCard card) {
      final ActionKind? kind = card.action;
      if (kind == null) return false;
      if (endWindow) return kind.timing == ActionTiming.roundEnd;
      if (!myTurn) return false;
      return !strict || kind.timing == ActionTiming.yourTurn;
    }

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
            child: SingleChildScrollView(
              controller: scroll,
              padding: const EdgeInsets.all(12),
              child: Column(
                children: <Widget>[
                  if (!ui.cardsVisible)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text('Cards are face down. Tap Show to look.',
                          style: TextStyle(color: AppColors.textMuted)),
                    ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 12,
                    children: <Widget>[
                      for (final GameCard card in view.myHand)
                        _CardSlot(
                          game: game,
                          card: card,
                          faceDown: !ui.cardsVisible,
                          canPlay: canPlay(card),
                          asPlayer: viewer,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardSlot extends ConsumerWidget {
  const _CardSlot({
    required this.game,
    required this.card,
    required this.faceDown,
    required this.canPlay,
    required this.asPlayer,
  });

  final GameState game;
  final GameCard card;
  final bool faceDown;
  final bool canPlay;
  final String asPlayer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        GameCardView(game: game, card: card, faceDown: faceDown),
        if (card.isAction && !faceDown) ...<Widget>[
          const SizedBox(height: 4),
          TimingChip(card.action!.timing),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextButton(
                onPressed: () =>
                    showCardGuide(context, card.action!, game.config.rules),
                child: const Text('How it works'),
              ),
              TextButton(
                onPressed: canPlay ? () => _play(context, ref) : null,
                child: const Text('Play'),
              ),
            ],
          ),
          if (!canPlay)
            Text(
              card.action!.timing == ActionTiming.roundEnd
                  ? 'Play when the round ends'
                  : 'Play on your turn',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 10),
            ),
        ],
      ],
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

    // Every card asks for confirmation, with what it does and the result.
    final _ActionChoice? choice = await showDialog<_ActionChoice>(
      context: context,
      builder: (BuildContext ctx) => _ActionDialog(
        game: game,
        me: asPlayer,
        card: card,
        needsCompany: needsCompany,
        needsQty: needsQty,
        needsTarget: needsTarget,
      ),
    );
    if (choice == null) return;

    ctl.playAction(card.id,
        companyId: choice.companyId,
        quantity: choice.quantity,
        targetPlayerId: choice.target,
        asPlayer: asPlayer);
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
    final Player? self = me == null ? null : game.findPlayer(me);
    final String? preview = self == null
        ? null
        : previewFor(
            game,
            self,
            widget.card.action!,
            companyId: _company,
            quantity: widget.needsQty ? int.tryParse(_qty.text.trim()) : null,
            targetId: _target,
          );
    return AlertDialog(
      backgroundColor: AppColors.navy800,
      title: Text(widget.card.name,
          style: const TextStyle(color: AppColors.gold)),
      content: SingleChildScrollView(
       child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          GuideBody(
              guide: guideFor(widget.card.action!, game.config.rules)),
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
              onChanged: (_) => setState(() {}),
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
          if (preview != null) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.gold),
              ),
              child: Text('Result: $preview',
                  key: const Key('cardPreview'),
                  style: const TextStyle(color: AppColors.textPrimary)),
            ),
          ],
        ],
      ),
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
