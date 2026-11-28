import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/sparkline.dart';
import '../../core/widgets/trend_badge.dart';
import '../../game/game_controller.dart';
import 'cards_sheet.dart';
import 'game_helpers.dart';
import 'players_sheet.dart';
import 'trade_sheet.dart';

/// The trading screen for the player whose turn it is.
class MarketBoard extends ConsumerWidget {
  const MarketBoard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameUiState ui = ref.watch(gameControllerProvider);
    final GameState? game = ui.game;
    final String? viewer = ui.viewerId;
    final Player? me = viewer == null ? null : game?.findPlayer(viewer);
    if (game == null || me == null) return const SizedBox.shrink();

    final bool myTurn = game.currentPlayerId == me.id;

    return Column(
      children: <Widget>[
        _PlayerPanel(game: game, me: me),
        if (ui.message != null)
          Container(
            width: double.infinity,
            color: AppColors.bear.withValues(alpha: 0.18),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(ui.message!,
                style: const TextStyle(color: AppColors.textPrimary)),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: <Widget>[
              for (final Company c in game.companies)
                _CompanyTile(
                  game: game,
                  company: c,
                  me: me,
                  enabled: myTurn,
                ),
            ],
          ),
        ),
        _ActionBar(game: game, me: me, myTurn: myTurn),
      ],
    );
  }
}

class _PlayerPanel extends ConsumerWidget {
  const _PlayerPanel({required this.game, required this.me});

  final GameState game;
  final Player me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Company> chair = chairmanships(game, me.id);
    return Container(
      padding: const EdgeInsets.all(12),
      color: AppColors.navy700,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(me.name,
                    style: const TextStyle(
                        color: AppColors.gold, fontWeight: FontWeight.w800)),
                Text('Cash ${rupees(me.cash)}',
                    style: const TextStyle(color: AppColors.textPrimary)),
                Text(
                  'Net worth ${rupees(netWorthOf(game, me))}  ·  '
                  'Rank ${rankOf(game, me.id)}',
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 12),
                ),
                if (chair.isNotEmpty)
                  Text('Chairman: ${chair.map((Company c) => c.name).join(', ')}',
                      style: const TextStyle(
                          color: AppColors.gold, fontSize: 12)),
                if (me.loans.isNotEmpty)
                  Text(
                    'Loans: ${rupees(me.loans.fold<Money>(Money.zero, (Money a, Loan l) => a + l.outstanding))} owed',
                    style:
                        const TextStyle(color: AppColors.bear, fontSize: 12),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompanyTile extends ConsumerWidget {
  const _CompanyTile({
    required this.game,
    required this.company,
    required this.me,
    required this.enabled,
  });

  final GameState game;
  final Company company;
  final Player me;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Money change = lastChange(company);
    final int owned = me.holdings[company.id] ?? 0;
    final int available = game.availableShares(company.id);
    final bool chairman = chairmanOf(game, company.id) == me.id;
    final bool canTrade = enabled && !company.bankrupt;

    return Card(
      color: AppColors.navy800,
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => _showDetail(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      company.name + (company.bankrupt ? ' (bankrupt)' : ''),
                      style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 16),
                    ),
                  ),
                  if (chairman)
                    const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: Icon(Icons.workspace_premium,
                          color: AppColors.gold, size: 18),
                    ),
                  if (change.minor != 0)
                    TrendBadge(
                      text: rupees(change, plus: true),
                      isPositive: change.minor > 0,
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: <Widget>[
                  Text(rupees(company.price),
                      style: const TextStyle(
                          color: AppColors.gold,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                  const Spacer(),
                  Text('You own $owned · Bank has $available',
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: canTrade && available > 0
                          ? () => showTradeSheet(context, company.id, true)
                          : null,
                      child: const Text('Buy'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: canTrade && owned > 0
                          ? () => showTradeSheet(context, company.id, false)
                          : null,
                      child: const Text('Sell'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetail(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.navy800,
      builder: (BuildContext ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(company.name,
                style: const TextStyle(
                    color: AppColors.gold,
                    fontSize: 20,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Sparkline(
              values: <int>[for (final Money m in company.priceHistory) m.minor],
            ),
            const SizedBox(height: 8),
            Text('Price ${rupees(company.price)}  ·  '
                'Min ${rupees(company.minPrice)}  ·  Max ${rupees(company.maxPrice)}',
                style: const TextStyle(color: AppColors.textMuted)),
            Text('Total shares ${company.totalShares}',
                style: const TextStyle(color: AppColors.textMuted)),
            Text(
              'Chairman: ${nameOf(game, chairmanOf(game, company.id))} '
              '(needs ${game.config.chairmanMinPercent}% of shares)',
              style: const TextStyle(color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionBar extends ConsumerWidget {
  const _ActionBar({
    required this.game,
    required this.me,
    required this.myTurn,
  });

  final GameState game;
  final Player me;
  final bool myTurn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameController ctl = ref.read(gameControllerProvider.notifier);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.all(12),
        color: AppColors.navy800,
        child: Row(
          children: <Widget>[
            Expanded(
              child: GoldButton(
                label: 'Pass',
                icon: Icons.skip_next,
                onPressed: myTurn ? ctl.pass : null,
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'My cards',
              icon: const Icon(Icons.style, color: AppColors.gold),
              onPressed: () => showCardsSheet(context),
            ),
            IconButton(
              tooltip: 'Players',
              icon: const Icon(Icons.leaderboard, color: AppColors.gold),
              onPressed: () => showPlayersSheet(context),
            ),
            IconButton(
              tooltip: 'Loans',
              icon: const Icon(Icons.account_balance, color: AppColors.gold),
              onPressed: me.loans.isEmpty
                  ? null
                  : () => showLoansSheet(context),
            ),
          ],
        ),
      ),
    );
  }
}
