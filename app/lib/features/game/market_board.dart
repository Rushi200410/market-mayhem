import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/sparkline.dart';
import '../../core/widgets/trend_badge.dart';
import '../../game/game_controller.dart';
import '../tour/tour_provider.dart';
import 'activity_feed.dart';
import 'cards_sheet.dart';
import 'game_helpers.dart';
import 'player_seat.dart';
import 'reaction_widgets.dart';
import 'players_sheet.dart';
import 'trade_sheet.dart';

/// The trading screen, laid out like a table: other players sit around the
/// edges, your own seat is at the bottom, and the market is in the middle.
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
    final List<Player> others = <Player>[
      for (final Player p in game.players)
        if (p.id != me.id) p,
    ];

    Widget seat(Player p, {bool isMe = false}) => PlayerSeat(
          game: game,
          player: p,
          isActive: game.phase == GamePhase.trading &&
              game.currentPlayerId == p.id &&
              ui.handoverFor == null,
          isMe: isMe,
          thinking: ui.thinkingBotId == p.id,
          turnStartedAt: ui.turnStartedAt,
          maxChips: isMe ? 8 : 3,
        );

    final Widget table = _Table(
      game: game,
      ui: ui,
      me: me,
      enabled: myTurn,
    );

    return Column(
      children: <Widget>[
        Expanded(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              final bool wide = c.maxWidth >= 720 && others.length >= 2;
              if (wide) {
                // Seats down both sides of the table.
                final List<Player> left = <Player>[
                  for (int i = 0; i < others.length; i += 2) others[i],
                ];
                final List<Player> right = <Player>[
                  for (int i = 1; i < others.length; i += 2) others[i],
                ];
                Widget column(List<Player> list) => SizedBox(
                      width: 210,
                      child: ListView(
                        padding: const EdgeInsets.all(8),
                        children: <Widget>[
                          for (final Player p in list)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: seat(p),
                            ),
                        ],
                      ),
                    );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    column(left),
                    Expanded(child: table),
                    column(right),
                  ],
                );
              }
              // Phones: seats in a row along the top edge.
              return Column(
                children: <Widget>[
                  if (others.isNotEmpty)
                    SizedBox(
                      height: 116,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                        children: <Widget>[
                          for (final Player p in others)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              // Clipped (not overflowing) if a seat holds many chips.
                              child: SizedBox(
                                width: 168,
                                child: ClipRect(
                                  child: OverflowBox(
                                    alignment: Alignment.topCenter,
                                    maxHeight: double.infinity,
                                    child: seat(p),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Expanded(child: table),
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              KeyedSubtree(
                key: ref.read(tourKeysProvider).mySeat,
                child: seat(me, isMe: true),
              ),
              Row(
                children: <Widget>[
                  Expanded(child: _MyInfo(game: game, me: me)),
                  const EmojiButton(),
                ],
              ),
            ],
          ),
        ),
        if (ui.message != null)
          Container(
            width: double.infinity,
            color: AppColors.bear.withValues(alpha: 0.18),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(ui.message!,
                style: const TextStyle(color: AppColors.textPrimary)),
          ),
        _ActionBar(game: game, me: me, myTurn: myTurn),
      ],
    );
  }
}

/// Net worth, rank and loans for the viewer.
class _MyInfo extends StatelessWidget {
  const _MyInfo({required this.game, required this.me});

  final GameState game;
  final Player me;

  @override
  Widget build(BuildContext context) {
    final Money owed = me.loans.fold<Money>(
      Money.zero,
      (Money a, Loan l) => a + l.outstanding,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 4, left: 4),
      child: Text(
        'Net worth ${rupees(netWorthOf(game, me))} · Rank ${rankOf(game, me.id)}'
        '${owed.minor > 0 ? ' · Loans owed ${rupees(owed)}' : ''}',
        style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),
    );
  }
}

/// The middle of the table: round tracker, newest move, and the companies.
class _Table extends StatelessWidget {
  const _Table({
    required this.game,
    required this.ui,
    required this.me,
    required this.enabled,
  });

  final GameState game;
  final GameUiState ui;
  final Player me;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final String? current = game.currentPlayerId;
    final bool botThinking = ui.thinkingBotId != null;

    return Container(
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.goldDark, width: 2),
        gradient: const RadialGradient(
          radius: 1.1,
          colors: <Color>[AppColors.navy700, AppColors.navy900],
        ),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              _Pill(text: 'Round ${game.round}'),
              const SizedBox(width: 6),
              _Pill(
                text: 'Trade ${game.opportunity}/${game.config.tradesPerRound}',
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  botThinking
                      ? '${nameOf(game, ui.thinkingBotId)} is thinking…'
                      : (current == me.id
                          ? 'Your turn'
                          : "${nameOf(game, current)}'s turn"),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: current == me.id ? AppColors.gold : AppColors.textMuted,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LastMoveBanner(game: game),
          const SizedBox(height: 8),
          Expanded(
            child: GridView.builder(
              itemCount: game.companies.length,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 210,
                mainAxisExtent: 188,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemBuilder: (BuildContext context, int i) => _CompanyTile(
                isFirst: i == 0,
                game: game,
                company: game.companies[i],
                me: me,
                enabled: enabled,
              ),
            ),
          ),
          ActivityFeed(game: game),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.navy900,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.gold),
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: AppColors.gold,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
}

class _CompanyTile extends ConsumerWidget {
  const _CompanyTile({
    this.isFirst = false,
    required this.game,
    required this.company,
    required this.me,
    required this.enabled,
  });

  final bool isFirst;
  final GameState game;
  final Company company;
  final Player me;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Money change = lastChange(company);
    final int owned = me.holdings[company.id] ?? 0;
    final int available = game.availableShares(company.id);
    final String? chairman = chairmanOf(game, company.id);
    final bool canTrade = enabled && !company.bankrupt;
    final Color accent = companyColor(company.id);
    final TourKeys tk = ref.read(tourKeysProvider);

    return InkWell(
      key: isFirst ? tk.tile : null,
      borderRadius: BorderRadius.circular(14),
      onTap: () => _showDetail(context),
      // Flutter cannot draw rounded corners with a border whose sides differ,
      // so the coloured edge is a separate bar inside a clipped, evenly
      // bordered box.
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.navy800,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.navy700),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(width: 5, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: _body(context, change, owned, available, chairman, canTrade,
                  accent, isFirst ? tk.buy : null, isFirst ? tk.sell : null),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    Money change,
    int owned,
    int available,
    String? chairman,
    bool canTrade,
    Color accent,
    GlobalKey? buyKey,
    GlobalKey? sellKey,
  ) {
    return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    company.bankrupt ? '${company.name} (bankrupt)' : company.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (chairman == me.id)
                  const Icon(Icons.workspace_premium,
                      color: AppColors.gold, size: 16),
              ],
            ),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    rupees(company.price),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if (change.minor != 0)
                  TrendBadge(
                    text: rupees(change, plus: true),
                    isPositive: change.minor > 0,
                  ),
              ],
            ),
            Sparkline(
              values: <int>[for (final Money m in company.priceHistory) m.minor],
              height: 22,
              color: accent,
            ),
            const SizedBox(height: 2),
            if (chairman != null)
              Text(
                'Chairman: ${nameOf(game, chairman)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.gold, fontSize: 10),
              ),
            Text(
              'You own $owned · Bank $available',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 10),
            ),
            const Spacer(),
            Row(
              children: <Widget>[
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: OutlinedButton(
                      key: buyKey,
                      style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero),
                      onPressed: canTrade && available > 0
                          ? () => showTradeSheet(context, company.id, true)
                          : null,
                      child: const Text('Buy'),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: OutlinedButton(
                      key: sellKey,
                      style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero),
                      onPressed: canTrade && owned > 0
                          ? () => showTradeSheet(context, company.id, false)
                          : null,
                      child: const Text('Sell'),
                    ),
                  ),
                ),
              ],
            ),
          ],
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
              color: companyColor(company.id),
            ),
            const SizedBox(height: 8),
            Text(
                'Price ${rupees(company.price)}  ·  '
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
    final TourKeys tk = ref.read(tourKeysProvider);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.all(12),
        color: AppColors.navy800,
        child: Row(
          children: <Widget>[
            Expanded(
              child: KeyedSubtree(
                key: tk.pass,
                child: GoldButton(
                label: 'Pass',
                icon: Icons.skip_next,
                onPressed: myTurn ? ctl.pass : null,
              ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              key: tk.cards,
              tooltip: 'My cards',
              icon: const Icon(Icons.style, color: AppColors.gold),
              onPressed: () => showCardsSheet(context),
            ),
            IconButton(
              key: tk.players,
              tooltip: 'Players',
              icon: const Icon(Icons.leaderboard, color: AppColors.gold),
              onPressed: () => showPlayersSheet(context),
            ),
            IconButton(
              tooltip: 'Loans',
              icon: const Icon(Icons.account_balance, color: AppColors.gold),
              onPressed:
                  me.loans.isEmpty ? null : () => showLoansSheet(context),
            ),
          ],
        ),
      ),
    );
  }
}
