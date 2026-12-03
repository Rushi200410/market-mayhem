import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import 'tour_provider.dart';

class _Step {
  const _Step(this.title, this.body, this.target, {this.dont});

  final String title;
  final String body;
  final GlobalKey? Function(TourKeys) target;
  final String? dont;
}

final List<_Step> _steps = <_Step>[
  _Step(
    'Welcome to Market Mayhem',
    'A 30-second tour. Tap Next to move on. Nothing you tap during the '
        'tour changes the game.',
    (TourKeys k) => null,
  ),
  _Step(
    'These are the companies',
    'Each card is one company: its share price, how it moved last round, '
        'how many shares you own, and how many the bank still has.',
    (TourKeys k) => k.tile,
  ),
  _Step(
    'To BUY shares',
    'Tap Buy on a company, pick how many shares, then confirm. You pay the '
        'current price from your cash.',
    (TourKeys k) => k.buy,
    dont: 'Buy is greyed out when it is not your turn or the bank has none left.',
  ),
  _Step(
    'To SELL shares',
    'Tap Sell, pick how many, confirm. You get cash at the current price. '
        'Sell is greyed out until you own that company.',
    (TourKeys k) => k.sell,
  ),
  _Step(
    'This is you',
    'Your cash and your shares. Your worth = cash + shares - loans. '
        'The richest player at the end wins.',
    (TourKeys k) => k.mySeat,
  ),
  _Step(
    'PASS ends your turn',
    'You get ONE action per turn: buy, sell, play a card, or Pass.',
    (TourKeys k) => k.pass,
    dont: 'Do not tap Pass if you still want to trade. It cannot be undone.',
  ),
  _Step(
    'Your secret cards',
    'Open My cards to see price cards and action cards. Only you can see '
        'them until the round ends.',
    (TourKeys k) => k.cards,
  ),
  _Step(
    'Players and loans',
    'Players shows everyone\'s worth and lets you vote to end the game. '
        'The bank icon next to it shows your loans.',
    (TourKeys k) => k.players,
  ),
  _Step(
    'You are ready',
    'Watch the opponent seats: a glowing seat is whose turn it is. Careful '
        'with the pause and quit buttons at the top. Quitting loses the '
        'game. You can replay this tour from How to play.',
    (TourKeys k) => null,
  ),
];

/// Dims the board, cuts a hole around the thing being explained, and shows
/// a card with Back / Next / Skip. If a target is not on screen, the card is
/// simply shown in the middle.
class TourOverlay extends ConsumerStatefulWidget {
  const TourOverlay({super.key});

  @override
  ConsumerState<TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends ConsumerState<TourOverlay> {
  int _i = 0;
  Rect? _hole;

  @override
  void initState() {
    super.initState();
    _measure();
  }

  void _measure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final GlobalKey? key = _steps[_i].target(ref.read(tourKeysProvider));
      Rect? hole;
      final BuildContext? ctx = key?.currentContext;
      final RenderObject? ro = ctx?.findRenderObject();
      final RenderObject? me = context.findRenderObject();
      if (ro is RenderBox &&
          ro.attached &&
          ro.hasSize &&
          me is RenderBox &&
          me.hasSize) {
        hole = (me.globalToLocal(ro.localToGlobal(Offset.zero)) & ro.size)
            .inflate(6);
      }
      setState(() => _hole = hole);
    });
  }

  void _go(int to) {
    setState(() {
      _i = to;
      _hole = null;
    });
    _measure();
  }

  void _finish() => ref.read(tourSeenProvider.notifier).markSeen();

  @override
  Widget build(BuildContext context) {
    final _Step step = _steps[_i];
    final bool last = _i == _steps.length - 1;
    final Rect? hole = _hole;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final bool cardOnTop = hole != null && hole.center.dy > c.maxHeight / 2;
        final Widget card = Material(
          color: AppColors.navy800,
          elevation: 8,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            key: const Key('tourCard'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.gold),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Step ${_i + 1} of ${_steps.length}',
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12)),
                const SizedBox(height: 4),
                Text(step.title,
                    style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 18,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(step.body,
                    style: const TextStyle(
                        color: AppColors.textPrimary, height: 1.35)),
                if (step.dont != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Icon(Icons.warning_amber_rounded,
                          size: 18, color: AppColors.bear),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(step.dont!,
                            style: const TextStyle(
                                color: AppColors.bear, fontSize: 13)),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    if (!last)
                      TextButton(
                          key: const Key('tourSkip'),
                          onPressed: _finish,
                          child: const Text('Skip')),
                    const Spacer(),
                    if (_i > 0)
                      TextButton(
                          key: const Key('tourBack'),
                          onPressed: () => _go(_i - 1),
                          child: const Text('Back')),
                    FilledButton(
                      key: const Key('tourNext'),
                      onPressed: last ? _finish : () => _go(_i + 1),
                      child: Text(last ? 'Start playing' : 'Next'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );

        return Stack(
          children: <Widget>[
            Positioned.fill(
              // Absorbs every tap so the board underneath is untouched.
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: CustomPaint(painter: _DimPainter(hole)),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              top: hole == null ? null : (cardOnTop ? 16 : null),
              bottom: hole == null ? null : (cardOnTop ? null : 16),
              child: hole == null
                  ? Center(child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: card))
                  : Align(
                      alignment: cardOnTop
                          ? Alignment.topCenter
                          : Alignment.bottomCenter,
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: card),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _DimPainter extends CustomPainter {
  _DimPainter(this.hole);

  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final Path full = Path()..addRect(Offset.zero & size);
    Path path = full;
    if (hole != null) {
      final RRect r = RRect.fromRectAndRadius(hole!, const Radius.circular(14));
      path = Path.combine(PathOperation.difference, full, Path()..addRRect(r));
      canvas.drawPath(path, Paint()..color = const Color(0xCC000000));
      canvas.drawRRect(
          r,
          Paint()
            ..color = AppColors.gold
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
    } else {
      canvas.drawPath(path, Paint()..color = const Color(0xCC000000));
    }
  }

  @override
  bool shouldRepaint(_DimPainter old) => old.hole != hole;
}
