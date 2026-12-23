import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/trend_badge.dart';
import '../../game/game_controller.dart';
import 'card_guide.dart';
import 'cards_sheet.dart';
import 'game_card_view.dart';
import 'game_helpers.dart';

/// Round end. Step 1 (before prices are calculated): Chairmen may cancel a
/// card, everything else stays face down. Step 2 (after): a company-by-company
/// reveal with the price jumping or crashing, then the round results.
class RoundEndView extends ConsumerWidget {
  const RoundEndView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameUiState ui = ref.watch(gameControllerProvider);
    final GameState? game = ui.game;
    if (game == null) return const SizedBox.shrink();
    return game.roundResolved
        ? _ResolvedView(key: ValueKey<int>(game.round), game: game)
        : _DecisionView(game: game, ui: ui);
  }
}

// ---------------------------------------------------------------- step 1

class _DecisionView extends ConsumerWidget {
  const _DecisionView({required this.game, required this.ui});

  final GameState game;
  final GameUiState ui;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameController ctl = ref.read(gameControllerProvider.notifier);

    // Companies where a person here is Chairman and may cancel a card.
    final List<Company> decisions = <Company>[
      for (final Company c in game.companies)
        if (_canDecide(c)) c,
    ];

    int cardCount = 0;
    for (final Company c in game.companies) {
      cardCount += RoundResolver.effectsFor(game, c).length;
    }

    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: <Widget>[
              const Text(
                'Trading is over. All cards are in and face down.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: SizedBox(
                  height: 100,
                  width: 200,
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      for (int i = 0; i < 4; i++)
                        Positioned(
                          left: 20.0 + i * 36,
                          child: Transform.rotate(
                            angle: (i - 1.5) * 0.12,
                            child: const CardBack(width: 62, height: 88),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Text(
                '$cardCount cards will be revealed company by company.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted),
              ),
              _RoundEndCards(game: game, ui: ui),
              if (ui.message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(ui.message!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.bear)),
                ),
              if (decisions.isNotEmpty) ...<Widget>[
                const SizedBox(height: 16),
                const Text(
                  'Chairman decisions',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'A Chairman may cancel the greatest negative card of their '
                  'company. In a LAN game, choose before the host reveals.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                for (final Company c in decisions)
                  _DecisionTile(game: game, company: c),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: ui.canControlRound
                ? GoldButton(
                    label: 'Reveal results',
                    icon: Icons.flip,
                    onPressed: ctl.calculatePrices,
                  )
                : const _WaitingForHost(),
          ),
        ),
      ],
    );
  }

  bool _canDecide(Company company) {
    final String? chairman = chairmanOf(game, company.id);
    if (chairman == null || !ui.humanIds.contains(chairman)) return false;
    if (ui.mode != LocalMode.passAndPlay && chairman != ui.viewerId) {
      return false;
    }
    return RoundResolver.greatestNegativeEffect(game, company.id) != null;
  }
}

/// The round-end window: players may play Fraud, circuit filters, Currency
/// and Price Rewind cards now, before the prices are calculated.
class _RoundEndCards extends ConsumerWidget {
  const _RoundEndCards({required this.game, required this.ui});

  final GameState game;
  final GameUiState ui;

  List<GameCard> _endCards(String id) => <GameCard>[
        for (final GameCard c in game.hands[id] ?? const <GameCard>[])
          if (c.isAction && c.action!.timing == ActionTiming.roundEnd) c,
      ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Widget> buttons = <Widget>[];
    if (ui.mode == LocalMode.passAndPlay) {
      for (final Player p in game.activePlayers) {
        if (_endCards(p.id).isEmpty) continue;
        buttons.add(OutlinedButton.icon(
          key: Key('endCards-${p.id}'),
          icon: const Icon(Icons.style),
          label: Text('${p.name}: play a round-end card'),
          onPressed: () async {
            final bool? ok = await showDialog<bool>(
              context: context,
              builder: (BuildContext ctx) => AlertDialog(
                backgroundColor: AppColors.navy800,
                title: Text('Hand the device to ${p.name}'),
                content: const Text('Everyone else look away. Their cards '
                    'will be shown.'),
                actions: <Widget>[
                  TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Cancel')),
                  TextButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('I am ready')),
                ],
              ),
            );
            if (ok == true && context.mounted) {
              showCardsSheet(context, asPlayer: p.id);
            }
          },
        ));
      }
    } else {
      final String? me = ui.viewerId;
      if (me != null && _endCards(me).isNotEmpty) {
        buttons.add(OutlinedButton.icon(
          key: const Key('endCardsMine'),
          icon: const Icon(Icons.style),
          label: Text('Play a round-end card (${_endCards(me).length})'),
          onPressed: () => showCardsSheet(context),
        ));
      }
    }

    final List<Widget> played = <Widget>[
      for (final PendingAction a in game.pendingActions)
        Text(
          '${nameOf(game, a.playerId)} played '
          '${guideFor(a.kind, game.config.rules).title} on '
          '${game.findCompany(a.companyId)?.name ?? a.companyId}',
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
        ),
    ];

    if (buttons.isEmpty && played.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text('Round-end cards',
              style: TextStyle(
                  color: AppColors.gold, fontWeight: FontWeight.w800)),
          const Text(
            'Fraud, circuit filters, Currency and Price Rewind are played '
            'now, before the prices are calculated.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 6),
          ...played,
          for (final Widget b in buttons)
            Padding(padding: const EdgeInsets.only(top: 6), child: b),
        ],
      ),
    );
  }
}

class _DecisionTile extends ConsumerWidget {
  const _DecisionTile({required this.game, required this.company});

  final GameState game;
  final Company company;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String chairman = chairmanOf(game, company.id)!;
    final String? cancelled = game.cancellations[company.id];
    final CardEffect? worst =
        RoundResolver.greatestNegativeEffect(game, company.id);

    return Card(
      color: AppColors.navy800,
      child: ListTile(
        leading: const Icon(Icons.workspace_premium, color: AppColors.gold),
        title: Text('${company.name} · Chairman ${nameOf(game, chairman)}',
            style: const TextStyle(color: AppColors.textPrimary)),
        subtitle: Text(
          cancelled != null
              ? 'A card was cancelled.'
              : (worst == null
                  ? 'Nothing to cancel.'
                  : 'Worst card: ${worst.cardName} (${rupees(worst.amount, plus: true)})'),
          style: const TextStyle(color: AppColors.textMuted),
        ),
        trailing: cancelled == null && worst != null
            ? TextButton(
                onPressed: () => ref
                    .read(gameControllerProvider.notifier)
                    .cancelCard(chairman, company.id, worst.cardId),
                child: const Text('Cancel it'),
              )
            : null,
      ),
    );
  }
}

// ---------------------------------------------------------------- step 2

enum _Stage { cards, result }

class _ResolvedView extends ConsumerStatefulWidget {
  const _ResolvedView({super.key, required this.game});

  final GameState game;

  @override
  ConsumerState<_ResolvedView> createState() => _ResolvedViewState();
}

class _ResolvedViewState extends ConsumerState<_ResolvedView> {
  static const Duration _cardGap = Duration(milliseconds: 700);
  static const Duration _resultHold = Duration(milliseconds: 2200);

  late final List<CompanyRoundResult> _steps;
  int _company = 0;
  int _cards = 0;
  _Stage _stage = _Stage.cards;
  bool _done = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final RoundSummary? summary = widget.game.lastSummary;
    _steps = <CompanyRoundResult>[
      if (summary != null)
        for (final CompanyRoundResult r in summary.companies)
          if (r.effects.isNotEmpty || r.priceBefore != r.priceAfter) r,
    ];
    if (_steps.isEmpty) {
      _done = true;
    } else {
      _timer = Timer(const Duration(milliseconds: 600), _advance);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _advance() {
    if (!mounted || _done) return;
    final CompanyRoundResult r = _steps[_company];
    Duration next = _cardGap;

    setState(() {
      if (_stage == _Stage.cards) {
        if (_cards < r.effects.length) _cards++;
        if (_cards >= r.effects.length) {
          _stage = _Stage.result;
          next = _resultHold;
        }
      } else if (_company + 1 < _steps.length) {
        _company++;
        _cards = 0;
        _stage = _Stage.cards;
      } else {
        _done = true;
      }
    });

    if (!_done) _timer = Timer(next, _advance);
  }

  void _skip() {
    _timer?.cancel();
    setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return _SummaryView(game: widget.game);

    final GameState game = widget.game;
    final CompanyRoundResult r = _steps[_company];
    final Company? company = game.findCompany(r.companyId);

    Money positive = Money.zero;
    Money negative = Money.zero;
    for (int i = 0; i < _cards && i < r.effects.length; i++) {
      final CardEffect e = r.effects[i];
      if (e.cancelled) continue;
      if (e.amount.isNegative) {
        negative = negative + e.amount;
      } else {
        positive = positive + e.amount;
      }
    }

    final bool showResult = _stage == _Stage.result;
    final bool up = r.priceAfter >= r.priceBefore;

    return Column(
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: <Widget>[
                Text(
                  'Company ${_company + 1} of ${_steps.length}',
                  style: const TextStyle(color: AppColors.textMuted),
                ),
                Text(
                  company?.name ?? r.companyId,
                  style: TextStyle(
                    color: companyColor(r.companyId),
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (int i = 0; i < r.effects.length; i++)
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 450),
                        transitionBuilder:
                            (Widget child, Animation<double> a) =>
                                ScaleTransition(scale: a, child: child),
                        child: EffectCardView(
                          key: ValueKey<String>(
                              '${r.companyId}-$i-${i < _cards}'),
                          effect: r.effects[i],
                          playerName: nameOf(game, r.effects[i].playerId),
                          faceDown: i >= _cards,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    _Tally(
                      icon: Icons.arrow_upward,
                      color: AppColors.bull,
                      text: rupees(positive, plus: true),
                    ),
                    const SizedBox(width: 16),
                    _Tally(
                      icon: Icons.arrow_downward,
                      color: AppColors.bear,
                      text: rupees(negative),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (!showResult)
                  Text(
                    'Price now ${rupees(r.priceBefore)}',
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 16),
                  )
                else
                  _PriceReveal(result: r, up: up),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: GoldButton(
              label: 'Skip',
              icon: Icons.fast_forward,
              onPressed: _skip,
            ),
          ),
        ),
      ],
    );
  }
}

class _Tally extends StatelessWidget {
  const _Tally({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 4),
          Text(text,
              style: TextStyle(
                  color: color, fontSize: 20, fontWeight: FontWeight.w900)),
        ],
      );
}

/// The price counting up or crashing down to its new value.
class _PriceReveal extends StatelessWidget {
  const _PriceReveal({required this.result, required this.up});

  final CompanyRoundResult result;
  final bool up;

  @override
  Widget build(BuildContext context) {
    final Color color = up ? AppColors.bull : AppColors.bear;
    final Money change = result.priceAfter - result.priceBefore;
    final List<String> notes = <String>[
      if (result.fraudAdjustment.minor != 0)
        'Fraud ${rupees(result.fraudAdjustment, plus: true)}',
      if (result.circuitNote != null) result.circuitNote!,
      if (result.hitMax) 'Hit the maximum price',
      if (result.hitMin) 'Hit the minimum price',
      if (result.bankrupt) 'BANKRUPT',
    ];

    return Column(
      children: <Widget>[
        TweenAnimationBuilder<double>(
          tween: Tween<double>(
            begin: result.priceBefore.minor.toDouble(),
            end: result.priceAfter.minor.toDouble(),
          ),
          duration: const Duration(milliseconds: 1100),
          curve: up ? Curves.easeOutBack : Curves.bounceOut,
          builder: (BuildContext context, double value, Widget? child) => Text(
            rupees(Money(value.round())),
            style: TextStyle(
              color: color,
              fontSize: 44,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        TrendBadge(text: rupees(change, plus: true), isPositive: up),
        for (final String n in notes)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(n,
                style: const TextStyle(color: AppColors.gold, fontSize: 13)),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- summary

class _SummaryView extends ConsumerWidget {
  const _SummaryView({required this.game});

  final GameState game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final RoundSummary? summary = game.lastSummary;
    final GameController ctl = ref.read(gameControllerProvider.notifier);
    final bool canControl = ref.watch(gameControllerProvider).canControlRound;
    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: <Widget>[
              Text('Round ${summary?.round ?? game.round} results',
                  style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 20,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (summary != null) ...<Widget>[
                for (final CompanyRoundResult r in summary.companies)
                  _ResultTile(game: game, result: r),
                if (summary.defaultedLoanIds.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${summary.defaultedLoanIds.length} loan(s) defaulted: '
                      'collateral was seized.',
                      style: const TextStyle(color: AppColors.bear),
                    ),
                  ),
                const Divider(),
                const Text('Net worth',
                    style: TextStyle(
                        color: AppColors.gold, fontWeight: FontWeight.w800)),
                for (final RankEntry e in leaderboard(game))
                  ListTile(
                    dense: true,
                    title: Text('${e.rank}. ${e.name}',
                        style:
                            const TextStyle(color: AppColors.textPrimary)),
                    trailing: Text(rupees(e.netWorth),
                        style: const TextStyle(color: AppColors.gold)),
                  ),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: canControl
                ? GoldButton(
                    label: game.config.maxRounds != null &&
                            game.round >= game.config.maxRounds!
                        ? 'See final results'
                        : 'Next round',
                    icon: Icons.arrow_forward,
                    onPressed: ctl.nextRound,
                  )
                : const _WaitingForHost(),
          ),
        ),
      ],
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.game, required this.result});

  final GameState game;
  final CompanyRoundResult result;

  @override
  Widget build(BuildContext context) {
    final String name =
        game.findCompany(result.companyId)?.name ?? result.companyId;
    final Money change = result.priceAfter - result.priceBefore;
    final List<String> notes = <String>[
      'Up ${rupees(result.positiveTotal)} · Down ${rupees(result.negativeTotal)}',
      if (result.cancelledCardId != null) 'Chairman cancelled a card',
      if (result.fraudAdjustment.minor != 0)
        'Fraud ${rupees(result.fraudAdjustment, plus: true)}',
      if (result.circuitNote != null) result.circuitNote!,
      if (result.hitMax) 'Hit maximum price',
      if (result.hitMin) 'Hit minimum price',
      if (result.bankrupt) 'BANKRUPT',
    ];
    return Card(
      color: AppColors.navy800,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(name,
                      style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700)),
                ),
                Text(
                    '${rupees(result.priceBefore)} → ${rupees(result.priceAfter)}',
                    style: const TextStyle(color: AppColors.gold)),
                const SizedBox(width: 8),
                TrendBadge(
                    text: rupees(change, plus: true),
                    isPositive: change.minor >= 0),
              ],
            ),
            const SizedBox(height: 4),
            Text(notes.join(' · '),
                style: const TextStyle(
                    color: AppColors.textMuted, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _WaitingForHost extends StatelessWidget {
  const _WaitingForHost();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(12),
        child: Text(
          'Waiting for the host to continue…',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textMuted),
        ),
      );
}
