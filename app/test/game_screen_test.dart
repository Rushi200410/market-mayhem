import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_mayhem/features/tour/tour_provider.dart';
import 'package:market_mayhem/core/theme/app_theme.dart';
import 'package:market_mayhem/features/game/game_screen.dart';
import 'package:market_mayhem/features/settings/settings_provider.dart';
import 'package:market_mayhem/game/game_controller.dart';

Future<ProviderContainer> _pump(
  WidgetTester tester,
  GameSetup setup,
) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final ProviderContainer container = ProviderContainer();
  addTearDown(container.dispose);
  container.read(settingsProvider.notifier).setBotSpeed(BotSpeed.instant);
  container.read(tourSeenProvider.notifier).markSeen();
  expect(container.read(gameControllerProvider.notifier).startGame(setup), isNull);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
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
  return container;
}

void main() {
  testWidgets('single player shows the market board straight away',
      (WidgetTester tester) async {
    await _pump(
      tester,
      const GameSetup(mode: LocalMode.singlePlayer, botCount: 1),
    );
    expect(find.text('Pass the device to'), findsNothing);
    expect(find.text('Buy'), findsWidgets);
    expect(find.text('Pass'), findsOneWidget);
  });

  testWidgets('pass and play hides the board behind the handover screen',
      (WidgetTester tester) async {
    final ProviderContainer c = await _pump(
      tester,
      const GameSetup(
        mode: LocalMode.passAndPlay,
        humanNames: <String>['Asha', 'Ben'],
      ),
    );
    expect(find.text('Pass the device to'), findsOneWidget);
    expect(find.text('Buy'), findsNothing);

    final String id = c.read(gameControllerProvider).handoverFor!;
    final String name = c.read(gameControllerProvider).game!.findPlayer(id)!.name;
    await tester.tap(find.textContaining("I'm $name"));
    await tester.pump();

    expect(find.text('Pass the device to'), findsNothing);
    expect(find.text('Buy'), findsWidgets);
  });
}
