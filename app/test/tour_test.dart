import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_mayhem/core/storage/key_value_store.dart';
import 'package:market_mayhem/core/theme/app_theme.dart';
import 'package:market_mayhem/features/game/game_screen.dart';
import 'package:market_mayhem/features/settings/settings_provider.dart';
import 'package:market_mayhem/features/tour/tour_provider.dart';
import 'package:market_mayhem/game/game_controller.dart';

Future<ProviderContainer> _pump(WidgetTester tester,
    {required bool seen, KeyValueStore? store}) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final ProviderContainer c = ProviderContainer(
    overrides: store == null
        ? <Override>[]
        : <Override>[keyValueStoreProvider.overrideWithValue(store)],
  );
  addTearDown(c.dispose);
  if (seen) c.read(tourSeenProvider.notifier).markSeen();
  c.read(settingsProvider.notifier).setBotSpeed(BotSpeed.instant);
  expect(
      c.read(gameControllerProvider.notifier).startGame(
          const GameSetup(mode: LocalMode.singlePlayer, botCount: 2)),
      isNull);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      theme: AppTheme.dark(),
      home: const GameScreen(),
    ),
  ));
  await tester.pump();
  await tester.pump();
  return c;
}

void main() {
  test('the tour flag is saved and can be replayed', () {
    final MemoryStore store = MemoryStore();
    final ProviderContainer a = ProviderContainer(
        overrides: <Override>[keyValueStoreProvider.overrideWithValue(store)]);
    expect(a.read(tourSeenProvider), isFalse);
    a.read(tourSeenProvider.notifier).markSeen();
    final ProviderContainer b = ProviderContainer(
        overrides: <Override>[keyValueStoreProvider.overrideWithValue(store)]);
    expect(b.read(tourSeenProvider), isTrue);
    b.read(tourSeenProvider.notifier).replay();
    final ProviderContainer c = ProviderContainer(
        overrides: <Override>[keyValueStoreProvider.overrideWithValue(store)]);
    expect(c.read(tourSeenProvider), isFalse);
  });

  testWidgets('first game shows the tour and Skip dismisses it',
      (WidgetTester tester) async {
    final ProviderContainer c = await _pump(tester, seen: false);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('tourCard')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tourSkip')));
    await tester.pump();
    expect(find.byKey(const Key('tourCard')), findsNothing);
    expect(c.read(tourSeenProvider), isTrue);
  });

  testWidgets('Next walks through every step to the end',
      (WidgetTester tester) async {
    final ProviderContainer c = await _pump(tester, seen: false);
    for (int i = 0; i < 8; i++) {
      await tester.tap(find.byKey(const Key('tourNext')));
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Start playing'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tourNext')));
    await tester.pump();
    expect(c.read(tourSeenProvider), isTrue);
    expect(find.byKey(const Key('tourCard')), findsNothing);
  });

  testWidgets('company tiles paint their content (regression)',
      (WidgetTester tester) async {
    await _pump(tester, seen: true);
    expect(tester.takeException(), isNull);
    expect(find.text('Buy'), findsWidgets);
    expect(find.text('Sell'), findsWidgets);
    expect(find.byKey(const Key('tourCard')), findsNothing);
  });
}
