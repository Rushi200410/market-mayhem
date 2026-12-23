import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_mayhem/core/theme/app_theme.dart';
import 'package:market_mayhem/features/game/card_guide.dart';
import 'package:market_mayhem/features/game/game_screen.dart';
import 'package:market_mayhem/features/settings/settings_provider.dart';
import 'package:market_mayhem/features/tour/tour_provider.dart';
import 'package:market_mayhem/game/game_controller.dart';
import 'package:market_mayhem/game/reactions.dart';
import 'package:mm_engine/mm_engine.dart';

Future<ProviderContainer> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final ProviderContainer c = ProviderContainer();
  addTearDown(c.dispose);
  c.read(tourSeenProvider.notifier).markSeen();
  c.read(settingsProvider.notifier).setBotSpeed(BotSpeed.instant);
  expect(
      c.read(gameControllerProvider.notifier).startGame(
          const GameSetup(mode: LocalMode.singlePlayer, botCount: 2)),
      isNull);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      theme: AppTheme.dark(),
      initialRoute: '/game',
      routes: <String, WidgetBuilder>{
        '/game': (BuildContext context) => const GameScreen(),
      },
    ),
  ));
  await tester.pump();
  await tester.pump();
  return c;
}

void main() {
  testWidgets('you can type the number of shares to buy',
      (WidgetTester tester) async {
    final ProviderContainer c = await _pump(tester);
    await tester.tap(find.text('Buy').first);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('qtyField')), findsOneWidget);
    expect(find.byKey(const Key('qtySlider')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('qtyField')), '7');
    await tester.pump();
    await tester.tap(find.text('Confirm buy'));
    await tester.pumpAndSettle();

    final Player me = c.read(gameControllerProvider).game!.findPlayer('p1')!;
    expect(me.holdings['co1'], 7);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a typed number above the limit is lowered to the limit',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('Buy').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('qtyField')), '99999');
    await tester.pump();
    final TextField field =
        tester.widget<TextField>(find.byKey(const Key('qtyField')));
    final int shown = int.parse(field.controller!.text);
    expect(shown > 0 && shown < 99999, isTrue);
  });

  testWidgets('25% and Max buttons set the quantity',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('Buy').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pct50')));
    await tester.pump();
    TextField field =
        tester.widget<TextField>(find.byKey(const Key('qtyField')));
    final int half = int.parse(field.controller!.text);
    await tester.tap(find.text('Max'));
    await tester.pump();
    field = tester.widget<TextField>(find.byKey(const Key('qtyField')));
    final int max = int.parse(field.controller!.text);
    expect(half < max, isTrue);
  });

  testWidgets('an emoji appears on your seat and then goes away',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('emojiButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('emoji-😂')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('reaction-p1')), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(const Key('reaction-p1')), findsNothing);
  });

  test('unknown emojis are ignored', () {
    final ProviderContainer c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(reactionsProvider.notifier).show('p1', 'not an emoji');
    expect(c.read(reactionsProvider), isEmpty);
  });

  test('every action card has a guide and a timing', () {
    for (final ActionKind k in ActionKind.values) {
      final CardGuide g = guideFor(k, const ActionRules());
      expect(g.title, isNotEmpty);
      expect(g.what.length > 20, isTrue);
      expect(g.timing, k.timing);
    }
  });

  test('card previews show the result in rupees', () {
    final ProviderContainer c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(settingsProvider.notifier).setBotSpeed(BotSpeed.instant);
    c.read(gameControllerProvider.notifier).startGame(
        const GameSetup(mode: LocalMode.singlePlayer, botCount: 1));
    final GameState g = c.read(gameControllerProvider).game!;
    final Player me = g.findPlayer('p1')!;
    final String up = previewFor(g, me, ActionKind.currencyUp)!;
    expect(up, contains('You gain'));
    expect(up, contains('₹'));
    final String fraud =
        previewFor(g, me, ActionKind.fraud, companyId: 'co1')!;
    expect(fraud, contains('loses'));
    expect(previewFor(g, me, ActionKind.fraud), isNull);
  });
}
