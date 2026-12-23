import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../net/lan_lobby.dart';
import 'game_controller.dart';

/// The emojis a player can throw at the table.
const List<String> reactionEmojis = <String>[
  '😂', '😎', '🤑', '😡', '😱', '👏', '🔥', '😴', '🤝', '📉',
];

class Reaction {
  const Reaction(this.emoji, this.serial);

  final String emoji;

  /// Changes every time, so the same emoji twice still animates again.
  final int serial;
}

/// Emojis currently shown over seats, by player id. They disappear by
/// themselves after a few seconds. Nothing here is saved or affects the game.
class ReactionsNotifier extends Notifier<Map<String, Reaction>> {
  final Map<String, Timer> _timers = <String, Timer>{};
  DateTime? _lastSent;
  int _serial = 0;

  @override
  Map<String, Reaction> build() {
    ref.onDispose(() {
      for (final Timer t in _timers.values) {
        t.cancel();
      }
    });
    return <String, Reaction>{};
  }

  /// Shows [emoji] over [playerId]'s seat. Unknown emojis are ignored, so a
  /// rogue message cannot put arbitrary text on screen.
  void show(String playerId, String emoji) {
    if (!reactionEmojis.contains(emoji)) return;
    _timers[playerId]?.cancel();
    state = <String, Reaction>{
      ...state,
      playerId: Reaction(emoji, _serial++),
    };
    _timers[playerId] = Timer(const Duration(seconds: 3), () {
      final Map<String, Reaction> next = <String, Reaction>{...state}
        ..remove(playerId);
      state = next;
    });
  }

  /// This phone's player sends an emoji (at most one per 1.2 seconds).
  void send(String emoji) {
    final DateTime now = DateTime.now();
    final DateTime? last = _lastSent;
    if (last != null && now.difference(last).inMilliseconds < 1200) return;
    _lastSent = now;

    final GameUiState ui = ref.read(gameControllerProvider);
    final String? me = ui.viewerId;
    if (me == null) return;
    if (ui.isNetwork) {
      ref.read(lanLobbyProvider.notifier).sendReaction(emoji);
    } else {
      show(me, emoji);
    }
  }
}

final NotifierProvider<ReactionsNotifier, Map<String, Reaction>>
    reactionsProvider =
    NotifierProvider<ReactionsNotifier, Map<String, Reaction>>(
        ReactionsNotifier.new);
