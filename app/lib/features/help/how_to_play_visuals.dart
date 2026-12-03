import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// A numbered gold dot used to point at parts of a picture.
class Callout extends StatelessWidget {
  const Callout(this.n, {super.key});

  final int n;

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration:
            const BoxDecoration(color: AppColors.gold, shape: BoxShape.circle),
        child: Text('$n',
            style: const TextStyle(
                color: AppColors.navy800,
                fontWeight: FontWeight.w900,
                fontSize: 12)),
      );
}

/// A drawn (not photographed) copy of a company card, with numbered callouts.
class MockTile extends StatelessWidget {
  const MockTile({super.key, this.highlight});

  /// 'buy', 'sell' or null: which button to ring.
  final String? highlight;

  @override
  Widget build(BuildContext context) {
    Widget btn(String label, bool ring) => Expanded(
          child: Container(
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: ring ? AppColors.gold : AppColors.textMuted,
                  width: ring ? 3 : 1),
            ),
            child: Text(label,
                style: const TextStyle(color: AppColors.textPrimary)),
          ),
        );
    return Container(
      width: 200,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.navy800,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.navy700),
      ),
      child: Row(
        children: <Widget>[
          Container(width: 5, height: 120, color: AppColors.bull),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Row(children: <Widget>[
                    Flexible(child: Text('Reliance',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w700))),
                    SizedBox(width: 6),
                    Callout(1),
                  ]),
                  const SizedBox(height: 4),
                  const Row(children: <Widget>[
                    Flexible(child: Text('₹120',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: AppColors.gold,
                            fontWeight: FontWeight.w800,
                            fontSize: 16))),
                    SizedBox(width: 6),
                    Text('▲8%', style: TextStyle(color: AppColors.bull)),
                    SizedBox(width: 6),
                    Callout(2),
                  ]),
                  const SizedBox(height: 4),
                  const Row(children: <Widget>[
                    Flexible(child: Text('You own 2 · Bank 5',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: AppColors.textMuted, fontSize: 11))),
                    SizedBox(width: 6),
                    Callout(3),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: <Widget>[
                    btn('Buy', highlight == 'buy'),
                    const SizedBox(width: 6),
                    btn('Sell', highlight == 'sell'),
                  ]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A drawn copy of the bottom bar.
class MockActionBar extends StatelessWidget {
  const MockActionBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
          color: AppColors.navy800, borderRadius: BorderRadius.circular(12)),
      child: Row(children: <Widget>[
        Expanded(
          child: Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: BorderRadius.circular(20)),
            child: const Text('Pass',
                style: TextStyle(
                    color: AppColors.navy800, fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(width: 6),
        const Callout(1),
        const SizedBox(width: 6),
        const Icon(Icons.style, color: AppColors.gold),
        const Callout(2),
        const SizedBox(width: 8),
        const Icon(Icons.leaderboard, color: AppColors.gold),
        const Callout(3),
        const SizedBox(width: 8),
        const Icon(Icons.account_balance, color: AppColors.gold),
        const Callout(4),
      ]),
    );
  }
}

/// One numbered lesson: a picture and the explanation beside or below it.
class LessonCard extends StatelessWidget {
  const LessonCard({
    super.key,
    required this.number,
    required this.title,
    required this.picture,
    required this.points,
    this.dont,
  });

  final int number;
  final String title;
  final Widget picture;
  final List<String> points;
  final String? dont;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.navy700.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.navy700),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(children: <Widget>[
            Callout(number),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 17,
                      fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 10),
          Center(child: picture),
          const SizedBox(height: 10),
          for (final String p in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(p,
                  style: const TextStyle(
                      color: AppColors.textPrimary, height: 1.35)),
            ),
          if (dont != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.warning_amber_rounded,
                      size: 18, color: AppColors.bear),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(dont!,
                        style: const TextStyle(
                            color: AppColors.bear, fontSize: 13)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
