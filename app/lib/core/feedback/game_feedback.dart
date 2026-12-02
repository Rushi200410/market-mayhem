import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';

/// Moments in the game that can buzz or click.
enum Cue {
  /// A button press that worked (a buy, a sell, a pass).
  tap,

  /// It just became your turn.
  turn,

  /// The game ended.
  success,

  /// Something was refused.
  warning,
}

/// Vibration and click sounds, using only what the phone already has (no
/// audio files, no packages). Both can be switched off in Settings. Failures
/// are ignored: feedback must never break the game.
class GameFeedback {
  GameFeedback(this._ref);

  final Ref _ref;

  void play(Cue cue) {
    final AppSettings settings = _ref.read(settingsProvider);
    if (settings.haptics) {
      unawaited(_safe(() => switch (cue) {
            Cue.tap => HapticFeedback.selectionClick(),
            Cue.turn => HapticFeedback.mediumImpact(),
            Cue.success => HapticFeedback.heavyImpact(),
            Cue.warning => HapticFeedback.vibrate(),
          }));
    }
    if (settings.sound && cue != Cue.warning) {
      unawaited(_safe(() => SystemSound.play(SystemSoundType.click)));
    }
  }

  Future<void> _safe(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {}
  }
}

final Provider<GameFeedback> feedbackProvider =
    Provider<GameFeedback>(GameFeedback.new);
