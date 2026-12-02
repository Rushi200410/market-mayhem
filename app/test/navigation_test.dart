import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_mayhem/main.dart';

/// Starts the app and waits out the splash screen so the tests begin on the menu.
Future<void> _openMenu(WidgetTester tester) async {
  await tester.pumpWidget(const ProviderScope(child: MarketMayhemApp()));
  expect(find.text('MARKET MAYHEM'), findsOneWidget); // splash
  await tester.pump(const Duration(milliseconds: 1600));
  await tester.pumpAndSettle();
  expect(find.text('Play'), findsOneWidget); // menu
}

void main() {
  testWidgets('splash moves to the main menu', (WidgetTester tester) async {
    await _openMenu(tester);
    expect(find.text('Welcome, Player'), findsOneWidget);
  });

  testWidgets('Play opens the game mode screen with all four modes',
      (WidgetTester tester) async {
    await _openMenu(tester);

    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();

    expect(find.text('Choose Game Mode'), findsOneWidget);
    expect(find.text('Single Player'), findsOneWidget);
    expect(find.text('Pass & Play'), findsOneWidget);
    expect(find.text('LAN Game'), findsOneWidget);
    expect(find.text('Online Room'), findsOneWidget);
  });

  testWidgets('Online Room offers host and join', (WidgetTester tester) async {
    await _openMenu(tester);
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Online Room'));
    await tester.tap(find.text('Online Room'));
    await tester.pumpAndSettle();

    expect(find.text('Host a game'), findsOneWidget);
    expect(find.text('Join a game'), findsOneWidget);
  });

  testWidgets('How to play opens the rules', (WidgetTester tester) async {
    await _openMenu(tester);
    await tester.ensureVisible(find.text('How to play'));
    await tester.tap(find.text('How to play'));
    await tester.pumpAndSettle();

    expect(find.text('The goal'), findsOneWidget);
    expect(find.text('Chairman'), findsOneWidget);
  });

  testWidgets('saving the profile updates the welcome message',
      (WidgetTester tester) async {
    await _openMenu(tester);

    await tester.tap(find.text('Player Profile'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Aarav');
    await tester.ensureVisible(find.text('Save Profile'));
    await tester.tap(find.text('Save Profile'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome, Aarav'), findsOneWidget);
  });

  testWidgets('an empty name is rejected', (WidgetTester tester) async {
    await _openMenu(tester);

    await tester.tap(find.text('Player Profile'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '   ');
    await tester.ensureVisible(find.text('Save Profile'));
    await tester.tap(find.text('Save Profile'));
    await tester.pump();

    expect(find.text('Please enter a name.'), findsOneWidget);
  });
}
