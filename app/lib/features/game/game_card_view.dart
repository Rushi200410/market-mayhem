import 'package:flutter/material.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import 'game_helpers.dart';

/// A tactile, board-game style card: thick border, a coloured company band,
/// a big +/- badge and bold type. [faceDown] draws the card back instead, so
/// hidden cards look like real cards lying on the table.
class GameCardView extends StatelessWidget {
  const GameCardView({
    super.key,
    required this.game,
    required this.card,
    this.faceDown = false,
    this.cancelled = false,
    this.width = 128,
  });

  final GameState game;
  final GameCard card;
  final bool faceDown;

  /// A Chairman cancelled this card: it is drawn faded and crossed out.
  final bool cancelled;
  final double width;

  double get _height => width * 1.4;

  @override
  Widget build(BuildContext context) {
    if (faceDown) return CardBack(width: width, height: _height);

    final Color border = card.isAction
        ? AppColors.gold
        : (card.isPositive ? AppColors.bull : AppColors.bear);
    final (Color, String) band = _band();

    return Opacity(
      opacity: cancelled ? 0.45 : 1,
      child: Container(
        width: width,
        height: _height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border, width: 3.5),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[AppColors.navy700, AppColors.navy900],
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Colors.black54,
              blurRadius: 6,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Column(
            children: <Widget>[
              Container(
                width: double.infinity,
                color: band.$1,
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text(
                  band.$2,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.navy900,
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                    letterSpacing: 1,
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: card.isAction ? _actionBody() : _impactBody(border),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                child: Text(
                  card.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                    decoration:
                        cancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  (Color, String) _band() {
    if (card.isAction) return (AppColors.gold, 'ACTION');
    if (card.isMarketWide) return (const Color(0xFF7A8CFF), 'MARKET');
    final String id = card.companyId ?? '';
    final Company? c = game.findCompany(id);
    return (companyColor(id), shortCode(c?.name ?? id));
  }

  Widget _impactBody(Color color) {
    final String text;
    if (card.isMarketWide) {
      final double pct = card.marketBp! / 100;
      text = '${pct > 0 ? '+' : ''}${trimNumber(pct)}%';
    } else {
      text = rupees(card.delta ?? Money.zero, plus: true);
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Icon(
          card.isPositive ? Icons.trending_up : Icons.trending_down,
          color: color,
          size: width * 0.28,
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: width * 0.26,
              decoration: cancelled ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _actionBody() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Icon(Icons.bolt, color: AppColors.gold, size: width * 0.3),
        const SizedBox(height: 2),
        Text(
          card.description,
          textAlign: TextAlign.center,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 9),
        ),
      ],
    );
  }
}

/// The back of a card: navy with gold diagonal stripes and a monogram.
class CardBack extends StatelessWidget {
  const CardBack({super.key, required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.goldDark, width: 3.5),
        color: AppColors.navy800,
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 3)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: CustomPaint(
          painter: _StripePainter(),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.navy900,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.gold),
              ),
              child: Text(
                'MM',
                style: TextStyle(
                  color: AppColors.gold,
                  fontWeight: FontWeight.w900,
                  fontSize: width * 0.22,
                  letterSpacing: 2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StripePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = AppColors.gold.withValues(alpha: 0.18)
      ..strokeWidth = 5;
    for (double x = -size.height; x < size.width; x += 16) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A card as it is revealed at round end: who played it and what it did.
/// Built from a [CardEffect] (the summary of a resolved round).
class EffectCardView extends StatelessWidget {
  const EffectCardView({
    super.key,
    required this.effect,
    required this.playerName,
    this.faceDown = false,
    this.width = 96,
  });

  final CardEffect effect;
  final String playerName;
  final bool faceDown;
  final double width;

  @override
  Widget build(BuildContext context) {
    final double height = width * 1.38;
    if (faceDown) return CardBack(width: width, height: height);

    final bool positive = !effect.amount.isNegative;
    final Color color = positive ? AppColors.bull : AppColors.bear;

    return Opacity(
      opacity: effect.cancelled ? 0.45 : 1,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color, width: 3),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[AppColors.navy700, AppColors.navy900],
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(color: Colors.black54, blurRadius: 5, offset: Offset(0, 2)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Column(
            children: <Widget>[
              Container(
                width: double.infinity,
                color: AppColors.gold,
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  playerName,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.navy900,
                    fontWeight: FontWeight.w900,
                    fontSize: 10,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(
                      positive ? Icons.trending_up : Icons.trending_down,
                      color: color,
                      size: width * 0.28,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          rupees(effect.amount, plus: true),
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w900,
                            fontSize: width * 0.2,
                            decoration: effect.cancelled
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                child: Text(
                  effect.cancelled ? 'CANCELLED' : effect.cardName,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: effect.cancelled
                        ? AppColors.bear
                        : AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 9,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
