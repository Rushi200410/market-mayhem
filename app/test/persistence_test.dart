import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_mayhem/core/storage/key_value_store.dart';
import 'package:market_mayhem/features/profile/profile_provider.dart';
import 'package:market_mayhem/features/settings/settings_provider.dart';
import 'package:market_mayhem/game/companies_data.dart';
import 'package:market_mayhem/game/game_controller.dart';
import 'package:market_mayhem/game/save_store.dart';
import 'package:mm_engine/mm_engine.dart';

/// A fresh "app launch" that shares [store] with earlier launches, like the
/// phone's storage does between two runs of the app.
ProviderContainer _launch(MemoryStore store) {
  final ProviderContainer c = ProviderContainer(
    overrides: <Override>[keyValueStoreProvider.overrideWithValue(store)],
  );
  addTearDown(c.dispose);
  return c;
}

GameController _ctl(ProviderContainer c) =>
    c.read(gameControllerProvider.notifier);
GameUiState _ui(ProviderContainer c) => c.read(gameControllerProvider);

void _passToRoundEnd(ProviderContainer c) {
  int guard = 0;
  while (_ui(c).game!.phase == GamePhase.trading && guard++ < 200) {
    if (_ui(c).handoverFor != null) _ctl(c).confirmHandover();
    _ctl(c).pass();
  }
}

void main() {
  group('settings and profile', () {
    test('are remembered by the next launch', () {
      final MemoryStore store = MemoryStore();
      final ProviderContainer first = _launch(store);
      first.read(settingsProvider.notifier)
        ..setMarket(MarketPreset.global)
        ..setTurnSeconds(30)
        ..setBotSpeed(BotSpeed.slow)
        ..setRelayUrl(' my.relay.dev ');
      first
          .read(profileProvider.notifier)
          .update(name: 'Aarav', avatarIndex: 3);

      final ProviderContainer second = _launch(store);
      final AppSettings s = second.read(settingsProvider);
      expect(s.marketPreset, MarketPreset.global);
      expect(s.turnSeconds, 30);
      expect(s.botSpeed, BotSpeed.slow);
      expect(s.relayUrl, 'my.relay.dev');
      expect(second.read(profileProvider).name, 'Aarav');
      expect(second.read(profileProvider).avatarIndex, 3);
    });

    test('damaged saved data falls back to the defaults', () async {
      final MemoryStore store = MemoryStore();
      await store.write('mm.settings.v1', '{not json');
      await store.write('mm.profile.v1', '[1,2,3]');
      final ProviderContainer c = _launch(store);
      expect(c.read(settingsProvider).marketPreset, MarketPreset.india);
      expect(c.read(profileProvider).name, 'Player');
    });
  });

  group('autosave', () {
    test('a Single Player game can be resumed in the next launch', () {
      final MemoryStore store = MemoryStore();
      final ProviderContainer first = _launch(store);
      first.read(settingsProvider.notifier).setBotSpeed(BotSpeed.instant);
      expect(
        _ctl(first).startGame(
            const GameSetup(mode: LocalMode.singlePlayer, botCount: 2)),
        isNull,
      );
      expect(_ctl(first).buy('co1', 2), isNull);
      final GameState before = _ui(first).game!;
      expect(first.read(saveProvider).game, isNotNull);

      final ProviderContainer second = _launch(store);
      expect(second.read(saveProvider).game!.modeLabel, 'Single Player');
      expect(_ctl(second).resumeGame(), isNull);

      final GameState after = _ui(second).game!;
      expect(_ui(second).mode, LocalMode.singlePlayer);
      expect(_ui(second).humanIds, <String>{'p1'});
      // Money, shares and the player's private cards all came back.
      expect(after.findPlayer('p1')!.holdings['co1'], 2);
      expect(after.findPlayer('p1')!.cash, before.findPlayer('p1')!.cash);
      expect(after.hands['p1']!.map((GameCard c) => c.id),
          before.hands['p1']!.map((GameCard c) => c.id));
      expect(after.deck.length, before.deck.length);

      // And the game keeps working: new commands are not mistaken for old ones.
      expect(_ctl(second).buy('co1', 1), isNull);
      expect(_ui(second).game!.findPlayer('p1')!.holdings['co1'], 3);
    });

    test('Pass & Play resumes at the hand-over screen', () {
      final MemoryStore store = MemoryStore();
      final ProviderContainer first = _launch(store);
      _ctl(first).startGame(const GameSetup(
        mode: LocalMode.passAndPlay,
        humanNames: <String>['Asha', 'Ben'],
      ));

      final ProviderContainer second = _launch(store);
      expect(_ctl(second).resumeGame(), isNull);
      expect(_ui(second).mode, LocalMode.passAndPlay);
      expect(_ui(second).handoverFor, _ui(second).game!.currentPlayerId);
      expect(_ui(second).cardsVisible, isFalse);
    });

    test('a finished game leaves the save slot and enters the history', () {
      final MemoryStore store = MemoryStore();
      final ProviderContainer c = _launch(store);
      c.read(settingsProvider.notifier).setBotSpeed(BotSpeed.instant);
      _ctl(c).startGame(const GameSetup(
          mode: LocalMode.singlePlayer, botCount: 1, maxRounds: 1));
      expect(c.read(saveProvider).game, isNotNull);

      _passToRoundEnd(c);
      _ctl(c).calculatePrices();
      _ctl(c).nextRound();
      expect(_ui(c).game!.phase, GamePhase.finished);

      final SaveState saved = c.read(saveProvider);
      expect(saved.game, isNull);
      expect(saved.history.length, 1);
      expect(saved.history.first.standings.length, 2);
      expect(saved.history.first.winners, isNotEmpty);

      // The next launch sees the same history and no game to continue.
      final ProviderContainer next = _launch(store);
      expect(next.read(saveProvider).game, isNull);
      expect(next.read(saveProvider).history.length, 1);
    });

    test('a damaged save is reported and does not crash', () async {
      final MemoryStore store = MemoryStore();
      await store.write('mm.savedGame.v1', '{"savedAt":"2026-01-01T00:00:00","mode":"singlePlayer","game":{"round":1,"players":[]}}');
      final ProviderContainer c = _launch(store);
      expect(_ctl(c).resumeGame(), contains('could not be loaded'));
      expect(_ui(c).game, isNull);
    });

    test('resuming with no save says so', () {
      final ProviderContainer c = _launch(MemoryStore());
      expect(_ctl(c).resumeGame(), contains('no saved game'));
    });

    test('history keeps only the newest $maxHistory games', () async {
      final ProviderContainer c = _launch(MemoryStore());
      for (int i = 0; i < maxHistory + 5; i++) {
        await c.read(saveProvider.notifier).addHistory(HistoryEntry(
              playedAt: DateTime(2026, 1, 1).add(Duration(days: i)),
              mode: 'singlePlayer',
              rounds: i,
              winners: const <String>['Asha'],
              standings: const <({String name, int netWorthMinor})>[
                (name: 'Asha', netWorthMinor: 100),
              ],
            ));
      }
      final List<HistoryEntry> h = c.read(saveProvider).history;
      expect(h.length, maxHistory);
      expect(h.first.rounds, maxHistory + 4); // newest first
    });
  });
}
