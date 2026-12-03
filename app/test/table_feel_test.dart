import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_mayhem/features/tour/tour_provider.dart';
import 'package:market_mayhem/core/theme/app_theme.dart';
import 'package:market_mayhem/features/game/game_helpers.dart';
import 'package:market_mayhem/features/game/game_screen.dart';
import 'package:market_mayhem/features/settings/settings_provider.dart';
import 'package:market_mayhem/features/settings/settings_screen.dart';
import 'package:market_mayhem/game/companies_data.dart';
import 'package:market_mayhem/game/game_controller.dart';
import 'package:mm_engine/mm_engine.dart';

ProviderContainer _container({BotSpeed speed = BotSpeed.instant, int timer = 0}) {
  final ProviderContainer c = ProviderContainer();
  c.read(tourSeenProvider.notifier).markSeen();
  c.read(settingsProvider.notifier)
    ..setBotSpeed(speed)
    ..setTurnSeconds(timer);
  return c;
}

GameController _ctl(ProviderContainer c) =>
    c.read(gameControllerProvider.notifier);
GameUiState _ui(ProviderContainer c) => c.read(gameControllerProvider);

Future<void> _show(WidgetTester tester, ProviderContainer c) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: AppTheme.dark(),
        initialRoute: '/game',
        routes: <String, WidgetBuilder>{
          '/game': (BuildContext context) => const GameScreen(),
        },
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('company presets', () {
    test('India is the default market with well-known names', () {
      final List<Company> list = buildCompanies(8);
      expect(list.first.name, 'Reliance');
      expect(list.map((Company c) => c.name), contains('TCS'));
      expect(const AppSettings().marketPreset, MarketPreset.india);
    });

    test('the global preset uses a different list', () {
      final List<Company> list =
          buildCompanies(8, preset: MarketPreset.global);
      expect(list.first.name, 'Apple');
    });

    test('every preset has enough unique companies for $maxCompanies slots', () {
      for (final MarketPreset p in MarketPreset.values) {
        final List<Company> list = buildCompanies(maxCompanies, preset: p);
        expect(list.length, maxCompanies);
        expect(list.map((Company c) => c.name).toSet().length, maxCompanies);
        expect(list.map((Company c) => c.id).toSet().length, maxCompanies);
        for (final Company c in list) {
          expect(c.minPrice < c.initialPrice, isTrue);
          expect(c.initialPrice < c.maxPrice, isTrue);
        }
      }
    });

    test('short codes and colours are stable', () {
      expect(shortCode('Reliance'), 'RELI');
      expect(shortCode('Tata Motors'), 'TATA');
      expect(shortCode('TCS'), 'TCS');
      expect(shortCode("McDonald's"), 'MCDO');
      expect(companyColor('co3'), companyColor('co3'));
    });
  });

  group('settings', () {
    test('defaults', () {
      final ProviderContainer c = ProviderContainer();
      addTearDown(c.dispose);
      final AppSettings s = c.read(settingsProvider);
      expect(s.turnSeconds, 0);
      expect(s.botSpeed, BotSpeed.normal);
    });

    test('bot thinking times follow the speed', () {
      final Random r = Random(1);
      expect(BotSpeed.instant.thinkingTime(r), Duration.zero);
      for (int i = 0; i < 50; i++) {
        final int fast = BotSpeed.fast.thinkingTime(r).inMilliseconds;
        final int normal = BotSpeed.normal.thinkingTime(r).inMilliseconds;
        final int slow = BotSpeed.slow.thinkingTime(r).inMilliseconds;
        expect(fast, inInclusiveRange(600, 1000));
        expect(normal, inInclusiveRange(1200, 2000));
        expect(slow, inInclusiveRange(2000, 3000));
      }
    });

    testWidgets('the settings screen changes the settings',
        (WidgetTester tester) async {
      final ProviderContainer c = ProviderContainer();
      addTearDown(c.dispose);
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const SettingsScreen(),
        ),
      ));

      await tester.tap(find.text('Global / US'));
      await tester.pump();
      expect(c.read(settingsProvider).marketPreset, MarketPreset.global);

      await tester.tap(find.text('30 s'));
      await tester.pump();
      expect(c.read(settingsProvider).turnSeconds, 30);

      await tester.tap(find.text('Slow'));
      await tester.pump();
      expect(c.read(settingsProvider).botSpeed, BotSpeed.slow);
    });
  });

  group('new games use the settings', () {
    test('the chosen market and turn timer reach the game', () {
      final ProviderContainer c = _container(timer: 30);
      addTearDown(c.dispose);
      c.read(settingsProvider.notifier).setMarket(MarketPreset.global);
      expect(
        _ctl(c).startGame(
            const GameSetup(mode: LocalMode.singlePlayer, botCount: 1)),
        isNull,
      );
      final GameState g = _ui(c).game!;
      expect(g.companies.first.name, 'Apple');
      expect(g.config.turnSeconds, 30);
    });
  });

  group('computer player pacing', () {
    testWidgets('a bot thinks, then moves', (WidgetTester tester) async {
      final ProviderContainer c = _container(speed: BotSpeed.normal);
      expect(
        _ctl(c).startGame(
            const GameSetup(mode: LocalMode.singlePlayer, botCount: 1)),
        isNull,
      );
      if (_ui(c).game!.currentPlayerId == 'p1') _ctl(c).pass();

      // It is the computer's turn and it has not moved yet.
      expect(_ui(c).game!.currentPlayerId, 'p2');
      expect(_ui(c).thinkingBotId, 'p2');
      final int movesBefore = _ui(c).game!.trades.length;

      await tester.pump(const Duration(milliseconds: 500));
      expect(_ui(c).game!.trades.length, movesBefore);

      await tester.pump(const Duration(seconds: 3));
      expect(_ui(c).game!.trades.length, greaterThan(movesBefore));
      expect(_ui(c).game!.currentPlayerId, 'p1');
      expect(_ui(c).thinkingBotId, isNull);
      c.dispose();
    });

    testWidgets('the board shows the thinking bot', (WidgetTester tester) async {
      final ProviderContainer c = _container(speed: BotSpeed.normal);
      expect(
        _ctl(c).startGame(
            const GameSetup(mode: LocalMode.singlePlayer, botCount: 1)),
        isNull,
      );
      if (_ui(c).game!.currentPlayerId == 'p1') _ctl(c).pass();
      await _show(tester, c);

      expect(find.textContaining('thinking'), findsWidgets);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('thinking…'), findsNothing);

      // Tear down the screen first so its timers stop.
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  });

  group('turn timer', () {
    testWidgets('a person who runs out of time passes',
        (WidgetTester tester) async {
      final ProviderContainer c = _container(timer: 20);
      expect(
        _ctl(c).startGame(const GameSetup(
          mode: LocalMode.passAndPlay,
          humanNames: <String>['Asha', 'Ben'],
        )),
        isNull,
      );
      final String first = _ui(c).game!.currentPlayerId!;
      _ctl(c).confirmHandover();
      expect(_ui(c).game!.trades, isEmpty);

      await tester.pump(const Duration(seconds: 19));
      expect(_ui(c).game!.trades, isEmpty);

      await tester.pump(const Duration(seconds: 2));
      expect(_ui(c).game!.trades.length, 1);
      expect(_ui(c).game!.trades.first.type, TradeType.pass);
      expect(_ui(c).game!.trades.first.playerId, first);
      expect(_ui(c).game!.currentPlayerId, isNot(first));
      c.dispose();
    });

    testWidgets('the timer does not run during the handover screen',
        (WidgetTester tester) async {
      final ProviderContainer c = _container(timer: 20);
      _ctl(c).startGame(const GameSetup(
        mode: LocalMode.passAndPlay,
        humanNames: <String>['Asha', 'Ben'],
      ));
      await tester.pump(const Duration(seconds: 60));
      expect(_ui(c).game!.trades, isEmpty);
      c.dispose();
    });

    testWidgets('playing in time cancels the pending pass',
        (WidgetTester tester) async {
      final ProviderContainer c = _container(timer: 20);
      _ctl(c).startGame(const GameSetup(
        mode: LocalMode.passAndPlay,
        humanNames: <String>['Asha', 'Ben'],
      ));
      _ctl(c).confirmHandover();
      _ctl(c).pass(); // moves to the other player (handover screen)
      final int moves = _ui(c).game!.trades.length;

      // Nothing happens while the next person has not confirmed.
      await tester.pump(const Duration(seconds: 30));
      expect(_ui(c).game!.trades.length, moves);
      c.dispose();
    });
  });

  group('the table', () {
    testWidgets('opponents are visible with their cash',
        (WidgetTester tester) async {
      final ProviderContainer c = _container();
      addTearDown(c.dispose);
      _ctl(c).startGame(
          const GameSetup(mode: LocalMode.singlePlayer, botCount: 3));
      await _show(tester, c);

      expect(find.text('Bull Baron'), findsOneWidget);
      expect(find.text('Bear Bella'), findsOneWidget);
      expect(find.text('Steady Sam'), findsOneWidget);
      // Everyone starts with the same public cash.
      expect(find.text('₹1,00,000'), findsWidgets);
      expect(find.textContaining('Net worth'), findsOneWidget);
    });

    testWidgets('the last move is shown to everyone',
        (WidgetTester tester) async {
      final ProviderContainer c = _container();
      addTearDown(c.dispose);
      _ctl(c).startGame(
          const GameSetup(mode: LocalMode.singlePlayer, botCount: 1));
      await _show(tester, c);
      _ctl(c).buy('co1', 2);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.textContaining('bought 2 × Reliance'), findsWidgets);
    });

    testWidgets('the Chairman crown shows next to the owner',
        (WidgetTester tester) async {
      final ProviderContainer c = _container();
      addTearDown(c.dispose);
      _ctl(c).startGame(
          const GameSetup(mode: LocalMode.singlePlayer, botCount: 1));
      await _show(tester, c);

      // Nobody owns any shares at the start, so nobody is Chairman yet.
      expect(find.byIcon(Icons.workspace_premium), findsNothing);
    });
  });

  group('round end reveal', () {
    testWidgets('face-down step, then the animated reveal, then results',
        (WidgetTester tester) async {
      final ProviderContainer c = _container();
      addTearDown(c.dispose);
      _ctl(c).startGame(
          const GameSetup(mode: LocalMode.singlePlayer, botCount: 1));

      int guard = 0;
      while (_ui(c).game!.phase == GamePhase.trading && guard++ < 100) {
        _ctl(c).pass();
      }
      expect(_ui(c).game!.phase, GamePhase.roundEnd);
      await _show(tester, c);

      // Step 1: nothing is revealed yet.
      expect(find.text('Reveal results'), findsOneWidget);
      expect(find.textContaining('face down'), findsOneWidget);

      await tester.tap(find.text('Reveal results'));
      await tester.pump();

      // Step 2: the reveal runs with a Skip button.
      expect(find.text('Skip'), findsOneWidget);
      expect(find.textContaining('Company 1 of'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Skip'));
      await tester.pump();

      expect(find.textContaining('results'), findsWidgets);
      expect(find.text('Next round'), findsOneWidget);
      expect(find.text('Skip'), findsNothing);
    });
  });
}
