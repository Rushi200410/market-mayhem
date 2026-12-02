import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_mayhem/core/feedback/game_feedback.dart';
import 'package:market_mayhem/core/storage/key_value_store.dart';
import 'package:market_mayhem/features/settings/settings_provider.dart';
import 'package:market_mayhem/game/game_controller.dart';
import 'package:market_mayhem/main.dart';
import 'package:mm_engine/mm_engine.dart';

class _RecordingFeedback extends GameFeedback {
  _RecordingFeedback(super.ref);

  final List<Cue> cues = <Cue>[];

  @override
  void play(Cue cue) => cues.add(cue);
}

ProviderContainer _container() {
  final ProviderContainer c = ProviderContainer(
    overrides: <Override>[
      feedbackProvider.overrideWith((Ref ref) => _RecordingFeedback(ref)),
    ],
  );
  addTearDown(c.dispose);
  c.read(settingsProvider.notifier).setBotSpeed(BotSpeed.instant);
  return c;
}

List<Cue> _cues(ProviderContainer c) =>
    (c.read(feedbackProvider) as _RecordingFeedback).cues;

GameController _ctl(ProviderContainer c) =>
    c.read(gameControllerProvider.notifier);

void main() {
  group('feedback cues', () {
    test('your turn, a good move and a refused move each get a cue', () {
      final ProviderContainer c = _container();
      _ctl(c).startGame(
          const GameSetup(mode: LocalMode.singlePlayer, botCount: 2));
      expect(_cues(c), contains(Cue.turn));

      _cues(c).clear();
      expect(_ctl(c).buy('co1', 1), isNull);
      expect(_cues(c), contains(Cue.tap));

      _cues(c).clear();
      expect(_ctl(c).buy('co1', 1000000), isNotNull);
      expect(_cues(c), <Cue>[Cue.warning]);
    });

    test('the end of the game gets a success cue', () {
      final ProviderContainer c = _container();
      _ctl(c).startGame(
          const GameSetup(mode: LocalMode.singlePlayer, botCount: 2));
      _cues(c).clear();
      expect(_ctl(c).voteEnd('p1'), isNull);
      expect(c.read(gameControllerProvider).game!.phase, GamePhase.finished);
      expect(_cues(c), contains(Cue.success));
    });

    test('real feedback never throws, even when switched off', () {
      final ProviderContainer c = ProviderContainer();
      addTearDown(c.dispose);
      TestWidgetsFlutterBinding.ensureInitialized();
      for (final bool on in <bool>[true, false]) {
        c.read(settingsProvider.notifier)
          ..setSound(on)
          ..setHaptics(on);
        for (final Cue cue in Cue.values) {
          c.read(feedbackProvider).play(cue);
        }
      }
    });

    test('sound and vibration choices are remembered', () {
      final MemoryStore store = MemoryStore();
      ProviderContainer launch() {
        final ProviderContainer c = ProviderContainer(
          overrides: <Override>[keyValueStoreProvider.overrideWithValue(store)],
        );
        addTearDown(c.dispose);
        return c;
      }

      launch().read(settingsProvider.notifier)
        ..setSound(false)
        ..setHaptics(false);
      final AppSettings s = launch().read(settingsProvider);
      expect(s.sound, isFalse);
      expect(s.haptics, isFalse);
    });
  });

  testWidgets('huge system text is limited so the layout stays usable',
      (WidgetTester tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const ProviderScope(child: MarketMayhemApp()));
    final BuildContext context = tester.element(find.text('MARKET MAYHEM'));
    expect(MediaQuery.textScalerOf(context).scale(10), closeTo(13, 0.01));

    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
  });
}
