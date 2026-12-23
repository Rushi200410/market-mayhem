import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../game/reactions.dart';

/// Shows a floating emoji bubble on a seat while that player has one active.
class ReactionBubble extends ConsumerWidget {
  const ReactionBubble({super.key, required this.playerId, required this.child});

  final String playerId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Reaction? r = ref.watch(
        reactionsProvider.select((Map<String, Reaction> m) => m[playerId]));
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        child,
        if (r != null)
          Positioned(
            right: 6,
            top: -2,
            child: TweenAnimationBuilder<double>(
              key: ValueKey<int>(r.serial),
              tween: Tween<double>(begin: 0.2, end: 1),
              duration: const Duration(milliseconds: 350),
              curve: Curves.elasticOut,
              builder: (BuildContext context, double scale, Widget? w) =>
                  Transform.scale(scale: scale, child: w),
              child: Container(
                key: Key('reaction-$playerId'),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.navy800,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.gold),
                ),
                child: Text(r.emoji, style: const TextStyle(fontSize: 24)),
              ),
            ),
          ),
      ],
    );
  }
}

/// The button next to your own seat that opens the emoji picker.
class EmojiButton extends ConsumerWidget {
  const EmojiButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      key: const Key('emojiButton'),
      tooltip: 'Send an emoji',
      visualDensity: VisualDensity.compact,
      icon: const Icon(Icons.emoji_emotions_outlined, color: AppColors.gold),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppColors.navy800,
        builder: (BuildContext ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                for (final String e in reactionEmojis)
                  InkWell(
                    key: Key('emoji-$e'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      ref.read(reactionsProvider.notifier).send(e);
                      Navigator.of(ctx).pop();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(e, style: const TextStyle(fontSize: 34)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
