import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The tiny bit of storage the app needs: text saved under a name. Games,
/// settings and history are saved as JSON text.
abstract class KeyValueStore {
  String? read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

/// Keeps data only while the app runs. Used by tests and as a fallback.
class MemoryStore implements KeyValueStore {
  final Map<String, String> _data = <String, String>{};

  @override
  String? read(String key) => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> remove(String key) async => _data.remove(key);
}

/// Saves on the phone (Android SharedPreferences / iOS UserDefaults). It is
/// free, needs no internet, and the data stays on this device.
class PrefsStore implements KeyValueStore {
  PrefsStore(this._prefs);

  final SharedPreferences _prefs;

  @override
  String? read(String key) => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) async {
    await _prefs.setString(key, value);
  }

  @override
  Future<void> remove(String key) async {
    await _prefs.remove(key);
  }
}

/// The store the app uses. `main()` replaces it with a [PrefsStore]; tests
/// get a fresh [MemoryStore] each, so they never share saved data.
final Provider<KeyValueStore> keyValueStoreProvider =
    Provider<KeyValueStore>((Ref ref) => MemoryStore());
