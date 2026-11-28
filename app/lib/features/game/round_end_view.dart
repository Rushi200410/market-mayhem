import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/trend_badge.dart';
import '../../game/game_controller.dart';
import 'game_helpers.dart';

/// Round end: first all cards are revealed (and Chairmen may cancel one
/// negative card), then the calculated summary is shown.
class RoundEndView extends ConsumerWidget {
  const RoundEndView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameUiState ui = ref.watch(gameControllerProvider);
    final GameState? game = ui.game;
    if (game == null) return const SizedBox.shrink();
    return game.roundResolved
        ? _SummaryView(game: game)
        : _RevealView(game: game, ui: ui);
  }
}

class _RevealView extends ConsumerWidget {
  const _RevealView({required this.game, required this.ui});

  final GameState game;
  final GameUiState ui;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GameController ctl = ref.read(gameControllerProvider.notifier);
    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: <Widget>[
              const Text(
                'All cards are revealed. Chairmen may cancel the greatest '
                'negative card of their company. In a LAN game, Chairmen should choose '
                'before the host calculates prices.',
                style: TextStyle(color: AppColors.textMuted),
              ),
              if (ui.message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(ui.message!,
                      style: const TextStyle(color: AppColors.bear)),
                ),
              const SizedBox(height: 8),
              for (final Company company in game.companies)
                _CompanyReveal(game: game, ui: ui, company: company),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: ui.canControlRound
                ? GoldButton(
                    label: 'Calculate prices',
                    icon: Icons.calculate,
                    onPressed: ctl.calculatePrices,
                  )
                : const _WaitingForHost(),
          ),
        ),
      ],
    );
  }
}

class _CompanyReveal extends ConsumerWidget {
  const _CompanyReveal({
    required this.game,
    required this.ui,
    required this.company,
  });

  final GameState game;
  final GameUiState ui;
  final Company company;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<CardEffect> effects = RoundResolver.effectsFor(game, company);
    final String? chairman = chairmanOf(game, company.id);
    final String? cancelled = game.cancellations[company.id];
    final CardEffect? worst =
        RoundResolver.greatestNegativeEffect(game, company.id);
    final bool humanChairman = chairman != null &&
        ui.humanIds.contains(chairman) &&
        (ui.mode == LocalMode.passAndPlay || chairman == ui.viewerId);

    return Card(
      color: AppColors.navy800,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('${company.name} · ${rupees(company.price)}',
                style: const TextStyle(
                    color: AppColors.gold, fontWeight: FontWeight.w800)),
            if (chairman != null)
              Text('Chairman: ${nameOf(game, chairman)}',
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 12)),
            if (effects.isEmpty)
              const Text('No cards played',
                  style: TextStyle(color: AppColors.textMuted)),
            for (final CardEffect e in effects)
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${nameOf(game, e.playerId)}: ${e.cardName}'
                      '${e.cardId == cancelled ? ' (cancelled)' : ''}'
                      '${worst != null && e.cardId == worst.cardId ? ' ★' : ''}',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        decoration: e.cardId == cancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                  Text(rupees(e.amount, plus: true),
                      style: TextStyle(
                          color: e.amount.minor >= 0
                              ? AppColors.bull
                              : AppColors.bear,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            if (humanChairman && worst != null && cancelled == null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => ref
                      .read(gameControllerProvider.notifier)
                      .cancelCard(chairman, company.id, worst.cardId),
                  child: Text('Cancel ${worst.cardName}'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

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
    final String name = game.findCompany(result.companyId)?.name ?? result.companyId;
    final Money change = result.change;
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
