import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../game/game_controller.dart';

/// Opens the buy/sell sheet for one company.
void showTradeSheet(BuildContext context, String companyId, bool buying) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.navy800,
    builder: (BuildContext ctx) =>
        _TradeSheet(companyId: companyId, buying: buying),
  );
}

class _TradeSheet extends ConsumerStatefulWidget {
  const _TradeSheet({required this.companyId, required this.buying});

  final String companyId;
  final bool buying;

  @override
  ConsumerState<_TradeSheet> createState() => _TradeSheetState();
}

class _TradeSheetState extends ConsumerState<_TradeSheet> {
  int _qty = 1;

  @override
  Widget build(BuildContext context) {
    final GameUiState ui = ref.watch(gameControllerProvider);
    final GameState? game = ui.game;
    final String? id = ui.viewerId;
    final Player? me = id == null ? null : game?.findPlayer(id);
    final Company? company = game?.findCompany(widget.companyId);
    if (game == null || me == null || company == null) {
      return const SizedBox.shrink();
    }

    final int price = company.price.minor;
    int max;
    if (widget.buying) {
      final int affordable = price <= 0 ? 0 : me.cash.minor ~/ price;
      final int bank = game.availableShares(company.id);
      max = affordable < bank ? affordable : bank;
    } else {
      max = (me.holdings[company.id] ?? 0) - me.pledgedShares(company.id);
    }
    if (max < 0) max = 0;
    final int qty = _qty > max ? (max < 1 ? 1 : max) : _qty;
    final Money total = company.price.times(qty);

    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '${widget.buying ? 'Buy' : 'Sell'} ${company.name}',
            style: const TextStyle(
                color: AppColors.gold,
                fontSize: 20,
                fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text('Price ${rupees(company.price)} · you can ${widget.buying ? 'buy' : 'sell'} up to $max',
              style: const TextStyle(color: AppColors.textMuted)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              IconButton.filledTonal(
                onPressed: qty > 1 ? () => setState(() => _qty = qty - 1) : null,
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 90,
                child: Text('$qty',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 28,
                        fontWeight: FontWeight.w800)),
              ),
              IconButton.filledTonal(
                onPressed: qty < max ? () => setState(() => _qty = qty + 1) : null,
                icon: const Icon(Icons.add),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: max > 0 ? () => setState(() => _qty = max) : null,
                child: const Text('Max'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('Total ${rupees(total)}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 16)),
          const SizedBox(height: 16),
          GoldButton(
            label: widget.buying ? 'Confirm buy' : 'Confirm sell',
            onPressed: max == 0
                ? null
                : () {
                    final GameController ctl =
                        ref.read(gameControllerProvider.notifier);
                    if (widget.buying) {
                      ctl.buy(company.id, qty);
                    } else {
                      ctl.sell(company.id, qty);
                    }
                    // Close this sheet (and anything private on top of the
                    // game screen) so the next player never sees it.
                    Navigator.of(context)
                        .popUntil(ModalRoute.withName('/game'));
                  },
          ),
        ],
      ),
    );
  }
}
