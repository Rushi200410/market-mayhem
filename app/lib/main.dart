import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'core/routing/app_routes.dart';
import 'core/storage/error_log.dart';
import 'core/storage/key_value_store.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  KeyValueStore store;
  try {
    store = PrefsStore(await SharedPreferences.getInstance());
  } catch (_) {
    // If saving is not possible the game still works; it just forgets.
    store = MemoryStore();
  }
  // Remember errors on the phone so they can be copied from Settings.
  final ErrorLog log = ErrorLog(store);
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    log.add(details.exceptionAsString());
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    log.add('$error\n${stack.toString().split('\n').take(5).join('\n')}');
    return true;
  };
  runApp(ProviderScope(
    overrides: <Override>[keyValueStoreProvider.overrideWithValue(store)],
    child: const MarketMayhemApp(),
  ));
}

class MarketMayhemApp extends StatelessWidget {
  const MarketMayhemApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Market Mayhem',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      initialRoute: AppRoutes.splash,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      // Very large system text sizes can break the table layout, so the
      // text is allowed to grow only up to 1.3x.
      builder: (BuildContext context, Widget? child) =>
          MediaQuery.withClampedTextScaling(
        minScaleFactor: 1.0,
        maxScaleFactor: 1.3,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
