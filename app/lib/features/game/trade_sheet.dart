import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  late final TextEditingController _field = TextEditingController(text: '1');

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  /// Sets the quantity from a button or the slider and mirrors it in the box.
  void _set(int value) {
    setState(() => _qty = value);
    final String text = '$value';
    if (_field.text != text) {
      _field.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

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
    final int qty = _qty > max ? (max < 1 ? 1 : max) : (_qty < 1 ? 1 : _qty);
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
                onPressed: qty > 1 ? () => _set(qty - 1) : null,
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 120,
                child: TextField(
                  key: const Key('qtyField'),
                  controller: _field,
                  enabled: max > 0,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(7),
                  ],
                  style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 28,
                      fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Shares',
                  ),
                  onChanged: (String t) {
                    // Typing is free; the number is kept inside 1..max.
                    final int? n = int.tryParse(t);
                    if (n == null) return;
                    final int fixed = n > max ? max : (n < 1 ? 1 : n);
                    setState(() => _qty = fixed);
                    if (fixed != n) _set(fixed);
                  },
                ),
              ),
              IconButton.filledTonal(
                onPressed: qty < max ? () => _set(qty + 1) : null,
                icon: const Icon(Icons.add),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: max > 0 ? () => _set(max) : null,
                child: const Text('Max'),
              ),
            ],
          ),
          if (max > 1)
            Slider(
              key: const Key('qtySlider'),
              min: 1,
              max: max.toDouble(),
              divisions: max > 1 && max <= 1000 ? max - 1 : null,
              value: qty.toDouble().clamp(1.0, max.toDouble()).toDouble(),
              label: '$qty',
              onChanged: (double v) => _set(v.round()),
            ),
          if (max > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                const Text('1',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                Wrap(spacing: 6, children: <Widget>[
                  for (final int pct in <int>[25, 50, 75])
                    ActionChip(
                      key: Key('pct$pct'),
                      label: Text('$pct%'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        final int v = (max * pct / 100).round();
                        _set(v < 1 ? 1 : v);
                      },
                    ),
                ]),
                Text('$max',
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12)),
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
