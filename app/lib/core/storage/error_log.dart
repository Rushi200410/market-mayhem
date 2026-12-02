import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'key_value_store.dart';

/// A short on-device list of the latest errors, so a bug can be reported by
/// pressing "Copy problem report" in Settings and pasting it into a message.
/// It stays on the phone; nothing is sent anywhere.
class ErrorLog {
  ErrorLog(this._store);

  static const String _key = 'mm.errorlog.v1';
  static const int maxEntries = 30;
  static const int maxLength = 700;

  final KeyValueStore _store;

  /// Newest first.
  List<String> entries() {
    final String? text = _store.read(_key);
    if (text == null) return const <String>[];
    try {
      final Object? decoded = jsonDecode(text);
      if (decoded is List<dynamic>) {
        return <String>[for (final Object? e in decoded) if (e is String) e];
      }
    } catch (_) {}
    return const <String>[];
  }

  void add(String message) {
    try {
      final String clipped = message.length > maxLength
          ? '${message.substring(0, maxLength)}…'
          : message;
      final List<String> next = <String>[
        '${DateTime.now().toIso8601String()}  $clipped',
        ...entries(),
      ].take(maxEntries).toList();
      _store.write(_key, jsonEncode(next));
    } catch (_) {
      // Logging must never cause another error.
    }
  }

  Future<void> clear() => _store.remove(_key);

  /// Text to paste into a bug report.
  String report() {
    final List<String> list = entries();
    if (list.isEmpty) return 'Market Mayhem: no errors recorded.';
    return 'Market Mayhem problem report (${list.length} entries, newest '
        'first)\n\n${list.join('\n\n')}';
  }
}

final Provider<ErrorLog> errorLogProvider = Provider<ErrorLog>(
  (Ref ref) => ErrorLog(ref.read(keyValueStoreProvider)),
);
