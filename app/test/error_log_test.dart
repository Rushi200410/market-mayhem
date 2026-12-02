import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_mayhem/core/storage/error_log.dart';
import 'package:market_mayhem/core/storage/key_value_store.dart';
import 'package:market_mayhem/features/settings/settings_screen.dart';
import 'package:market_mayhem/core/theme/app_theme.dart';

void main() {
  group('ErrorLog', () {
    test('keeps the newest entries first and caps the list', () {
      final ErrorLog log = ErrorLog(MemoryStore());
      for (int i = 0; i < ErrorLog.maxEntries + 5; i++) {
        log.add('error $i');
      }
      final List<String> list = log.entries();
      expect(list.length, ErrorLog.maxEntries);
      expect(list.first, contains('error ${ErrorLog.maxEntries + 4}'));
    });

    test('long messages are shortened', () {
      final ErrorLog log = ErrorLog(MemoryStore());
      log.add('x' * 5000);
      expect(log.entries().single.length, lessThan(ErrorLog.maxLength + 60));
    });

    test('survives a restart and can be cleared', () async {
      final MemoryStore store = MemoryStore();
      ErrorLog(store).add('boom');
      expect(ErrorLog(store).entries().single, contains('boom'));
      expect(ErrorLog(store).report(), contains('boom'));
      await ErrorLog(store).clear();
      expect(ErrorLog(store).report(), contains('no errors'));
    });

    test('damaged stored data is ignored', () async {
      final MemoryStore store = MemoryStore();
      await store.write('mm.errorlog.v1', '{broken');
      expect(ErrorLog(store).entries(), isEmpty);
    });
  });

  testWidgets('Settings can copy the problem report',
      (WidgetTester tester) async {
    final MemoryStore store = MemoryStore();
    ErrorLog(store).add('sample failure');

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[keyValueStoreProvider.overrideWithValue(store)],
      child: MaterialApp(theme: AppTheme.dark(), home: const SettingsScreen()),
    ));
    await tester.ensureVisible(find.byKey(const Key('copyReport')));
    await tester.tap(find.byKey(const Key('copyReport')));
    await tester.pump();

    expect(copied, contains('sample failure'));
  });
}
