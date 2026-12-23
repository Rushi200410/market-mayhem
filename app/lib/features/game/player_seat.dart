import 'package:flutter/material.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../profile/profile_provider.dart';
import 'game_helpers.dart';
import 'reaction_widgets.dart';
import 'turn_timer_ring.dart';

/// One player's place at the table: avatar, cash, share chips and Chairman
/// crowns. Everything shown here is public; action cards stay hidden and are
/// only drawn as face-down card backs.
class PlayerSeat extends StatelessWidget {
  const PlayerSeat({
    super.key,
    required this.game,
    required this.player,
    required this.isActive,
    this.isMe = false,
    this.thinking = false,
    this.turnStartedAt,
    this.maxChips = 4,
  });

  final GameState game;
  final Player player;

  /// It is this player's turn.
  final bool isActive;
  final bool isMe;

  /// A computer player waiting to make its move.
  final bool thinking;
  final DateTime? turnStartedAt;

  /// How many share chips to show before "+N".
  final int maxChips;

  @override
  Widget build(BuildContext context) {
    final bool glow = isActive || thinking;
    final int timer = game.config.turnSeconds;
    final bool left = !player.isActive;

    final List<MapEntry<String, int>> holdings = <MapEntry<String, int>>[
      for (final MapEntry<String, int> e in player.holdings.entries)
        if (e.value > 0) e,
    ]..sort((MapEntry<String, int> a, MapEntry<String, int> b) =>
        b.value.compareTo(a.value));

    final Widget avatar = CircleAvatar(
      radius: isMe ? 20 : 16,
      backgroundColor: AppColors.navy700,
      child: Icon(Avatars.at(player.avatarIndex),
          size: isMe ? 22 : 18, color: AppColors.gold),
    );

    final int? cards = game.hands[player.id]?.length;

    return ReactionBubble(
      playerId: player.id,
      child: AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: left ? AppColors.navy900 : AppColors.navy800,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: glow ? AppColors.gold : AppColors.navy700,
          width: glow ? 2.5 : 1,
        ),
        boxShadow: glow
            ? <BoxShadow>[
                BoxShadow(
                  color: AppColors.gold.withValues(alpha: 0.45),
                  blurRadius: 14,
                  spreadRadius: 1,
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: Opacity(
        opacity: left ? 0.5 : 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                if (isActive && timer > 0)
                  TurnTimerRing(
                    startedAt: turnStartedAt,
                    seconds: timer,
                    size: isMe ? 50 : 42,
                    child: avatar,
                  )
                else
                  avatar,
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        isMe ? '${player.name} (you)' : player.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        left ? 'left the game' : rupees(player.cash),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.gold,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (cards != null) _CardBacks(count: cards),
              ],
            ),
            if (thinking)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'thinking…',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            if (holdings.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: <Widget>[
                  for (final MapEntry<String, int> e in holdings.take(maxChips))
                    _ShareChip(
                      code: shortCode(game.findCompany(e.key)?.name ?? e.key),
                      quantity: e.value,
                      color: companyColor(e.key),
                      crown: chairmanOf(game, e.key) == player.id,
                    ),
                  if (holdings.length > maxChips)
                    _MoreChip(count: holdings.length - maxChips),
                ],
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

class _ShareChip extends StatelessWidget {
  const _ShareChip({
    required this.code,
    required this.quantity,
    required this.color,
    required this.crown,
  });

  final String code;
  final int quantity;
  final Color color;
  final bool crown;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: crown ? AppColors.gold : color),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (crown)
            const Padding(
              padding: EdgeInsets.only(right: 2),
              child: Icon(Icons.workspace_premium,
                  size: 12, color: AppColors.gold),
            ),
          Text(
            '$code $quantity',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MoreChip extends StatelessWidget {
  const _MoreChip({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.textMuted),
        ),
        child: Text('+$count',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 10)),
      );
}

/// Little face-down cards with a count.
class _CardBacks extends StatelessWidget {
  const _CardBacks({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.style, size: 14, color: AppColors.textMuted),
          const SizedBox(width: 2),
          Text('$count',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
        ],
      );
}
