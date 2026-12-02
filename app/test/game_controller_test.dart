import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mm_engine/mm_engine.dart';
import 'package:market_mayhem/features/settings/settings_provider.dart';
import 'package:market_mayhem/game/game_controller.dart';

ProviderContainer _container() {
  final ProviderContainer c = ProviderContainer();
  addTearDown(c.dispose);
  // These tests check the rules, not the pacing: computer players act at once.
  c.read(settingsProvider.notifier).setBotSpeed(BotSpeed.instant);
  return c;
}

GameController _ctl(ProviderContainer c) =>
    c.read(gameControllerProvider.notifier);

GameUiState _ui(ProviderContainer c) => c.read(gameControllerProvider);

void _startSingle(ProviderContainer c, {int bots = 2}) {
  expect(
    _ctl(c).startGame(GameSetup(mode: LocalMode.singlePlayer, botCount: bots)),
    isNull,
  );
}

void _startPass(ProviderContainer c) {
  expect(
    _ctl(c).startGame(const GameSetup(
      mode: LocalMode.passAndPlay,
      humanNames: <String>['Asha', 'Ben', 'Chitra'],
    )),
    isNull,
  );
}

/// Everybody passes until trading closes.
void _passToRoundEnd(ProviderContainer c) {
  int guard = 0;
  while (_ui(c).game!.phase == GamePhase.trading && guard++ < 200) {
    if (_ui(c).handoverFor != null) _ctl(c).confirmHandover();
    _ctl(c).pass();
  }
}

void main() {
  test('single player starts with the human to act', () {
    final ProviderContainer c = _container();
    _startSingle(c);
    final GameUiState ui = _ui(c);
    expect(ui.game, isNotNull);
    expect(ui.game!.players.length, 3);
    expect(ui.game!.phase, GamePhase.trading);
    expect(ui.game!.currentPlayerId, 'p1');
    expect(ui.handoverFor, isNull);
    expect(ui.viewerId, 'p1');
  });

  test('too few companies is reported, not thrown', () {
    final ProviderContainer c = _container();
    final String? error = _ctl(c).startGame(
      const GameSetup(mode: LocalMode.singlePlayer, companyCount: 1),
    );
    expect(error, isNotNull);
    expect(_ui(c).game, isNull);
  });

  test('buying and selling changes cash and holdings', () {
    final ProviderContainer c = _container();
    _startSingle(c);
    final Money before = _ui(c).game!.findPlayer('p1')!.cash;

    expect(_ctl(c).buy('co1', 2), isNull);
    // The engine moved on to the next turn; p1 may have to wait for bots.
    final Player afterBuy = _ui(c).game!.findPlayer('p1')!;
    expect(afterBuy.holdings['co1'], 2);
    expect(afterBuy.cash < before, isTrue);
  });

  test('a rejected command leaves the game alone and sets a message', () {
    final ProviderContainer c = _container();
    _startSingle(c);
    final GameState before = _ui(c).game!;
    expect(_ctl(c).buy('co1', 999999999), isNotNull);
    expect(_ui(c).game, same(before));
    expect(_ui(c).message, isNotNull);
    _ctl(c).clearMessage();
    expect(_ui(c).message, isNull);
  });

  test('pass and play hands the device over after every turn', () {
    final ProviderContainer c = _container();
    _startPass(c);

    final String first = _ui(c).game!.currentPlayerId!;
    expect(_ui(c).handoverFor, first);
    expect(_ui(c).cardsVisible, isFalse);

    _ctl(c).confirmHandover();
    expect(_ui(c).handoverFor, isNull);
    expect(_ui(c).viewerId, first);

    _ctl(c).pass();
    final String second = _ui(c).game!.currentPlayerId!;
    expect(second, isNot(first));
    expect(_ui(c).handoverFor, second);
    expect(_ui(c).cardsVisible, isFalse);
  });

  test('toggleCards flips visibility', () {
    final ProviderContainer c = _container();
    _startSingle(c);
    final bool visible = _ui(c).cardsVisible;
    _ctl(c).toggleCards();
    expect(_ui(c).cardsVisible, !visible);
  });

  test('a full round: pass to round end, calculate, next round', () {
    final ProviderContainer c = _container();
    _startSingle(c);
    _passToRoundEnd(c);

    expect(_ui(c).game!.phase, GamePhase.roundEnd);
    expect(_ui(c).game!.roundResolved, isFalse);

    expect(_ctl(c).calculatePrices(), isNull);
    expect(_ui(c).game!.roundResolved, isTrue);
    expect(_ui(c).game!.lastSummary, isNotNull);

    expect(_ctl(c).nextRound(), isNull);
    expect(_ui(c).game!.round, 2);
    expect(_ui(c).game!.phase, GamePhase.trading);
  });

  test('the round limit finishes the game with final results', () {
    final ProviderContainer c = _container();
    expect(
      _ctl(c).startGame(const GameSetup(
        mode: LocalMode.singlePlayer,
        botCount: 1,
        maxRounds: 1,
      )),
      isNull,
    );
    _passToRoundEnd(c);
    expect(_ctl(c).calculatePrices(), isNull);
    expect(_ctl(c).nextRound(), isNull);
    expect(_ui(c).game!.phase, GamePhase.finished);
    expect(_ui(c).game!.finalResults, isNotNull);
  });

  test('in single player the computer players agree to end the game', () {
    final ProviderContainer c = _container();
    _startSingle(c);
    expect(_ctl(c).voteEnd('p1'), isNull);
    expect(_ui(c).game!.phase, GamePhase.finished);
    expect(_ui(c).game!.finalResults, isNotNull);
  });

  test('abandonGame clears everything', () {
    final ProviderContainer c = _container();
    _startSingle(c);
    _ctl(c).abandonGame();
    expect(_ui(c).game, isNull);
  });

  test('leaving in single player quits the game', () {
    final ProviderContainer c = _container();
    _startSingle(c);
    _ctl(c).leaveCurrent();
    expect(_ui(c).game, isNull);
  });

  test('commands without a running game are refused politely', () {
    final ProviderContainer c = _container();
    expect(_ctl(c).pass(), isNotNull);
    expect(_ctl(c).calculatePrices(), isNotNull);
    expect(_ctl(c).nextRound(), isNotNull);
  });
}
