import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/key_value_store.dart';
import '../../game/companies_data.dart';

/// How fast computer players act. Instant is mostly for tests and for people
/// who do not want to wait.
enum BotSpeed { instant, fast, normal, slow }

extension BotSpeedInfo on BotSpeed {
  String get label => switch (this) {
        BotSpeed.instant => 'Instant',
        BotSpeed.fast => 'Fast',
        BotSpeed.normal => 'Normal',
        BotSpeed.slow => 'Slow',
      };

  /// A random "thinking" time for one computer move.
  Duration thinkingTime(Random random) {
    final (int, int) range = switch (this) {
      BotSpeed.instant => (0, 0),
      BotSpeed.fast => (600, 1000),
      BotSpeed.normal => (1200, 2000),
      BotSpeed.slow => (2000, 3000),
    };
    if (range.$2 == 0) return Duration.zero;
    return Duration(
        milliseconds: range.$1 + random.nextInt(range.$2 - range.$1 + 1));
  }
}

/// Compile-time default for the relay address, so a build can be shipped to
/// friends already pointing at your relay:
///   flutter build apk --dart-define=MM_RELAY_URL=your-relay.workers.dev
const String defaultRelayUrl = String.fromEnvironment('MM_RELAY_URL');

/// Choices from the Settings screen. They apply to games started after the
/// change (the turn timer and market are fixed when a game begins).
class AppSettings {
  const AppSettings({
    this.marketPreset = MarketPreset.india,
    this.turnSeconds = 0,
    this.botSpeed = BotSpeed.normal,
    this.relayUrl = defaultRelayUrl,
    this.sound = true,
    this.haptics = true,
  });

  final MarketPreset marketPreset;

  /// 0 means no turn timer.
  final int turnSeconds;
  final BotSpeed botSpeed;

  /// Address of the online relay (your own free Cloudflare Worker). Empty
  /// means online rooms are not set up yet. Offline modes never use it.
  final String relayUrl;

  /// Click sounds and vibration for your own moves and turns.
  final bool sound;
  final bool haptics;

  AppSettings copyWith({
    MarketPreset? marketPreset,
    int? turnSeconds,
    BotSpeed? botSpeed,
    String? relayUrl,
    bool? sound,
    bool? haptics,
  }) =>
      AppSettings(
        marketPreset: marketPreset ?? this.marketPreset,
        turnSeconds: turnSeconds ?? this.turnSeconds,
        botSpeed: botSpeed ?? this.botSpeed,
        relayUrl: relayUrl ?? this.relayUrl,
        sound: sound ?? this.sound,
        haptics: haptics ?? this.haptics,
      );
}

const String _settingsKey = 'mm.settings.v1';

/// Settings are saved on the phone and loaded again at the next start.
class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final String? text = ref.read(keyValueStoreProvider).read(_settingsKey);
    if (text == null) return const AppSettings();
    try {
      final Object? j = jsonDecode(text);
      if (j is! Map<String, dynamic>) return const AppSettings();
      const AppSettings d = AppSettings();
      return AppSettings(
        marketPreset: _pick(MarketPreset.values, j['market'], d.marketPreset),
        turnSeconds: j['turn'] is int && const <int>[0, 20, 30, 45].contains(j['turn'])
            ? j['turn'] as int
            : d.turnSeconds,
        botSpeed: _pick(BotSpeed.values, j['bots'], d.botSpeed),
        relayUrl: j['relay'] is String ? j['relay'] as String : d.relayUrl,
        sound: j['sound'] is bool ? j['sound'] as bool : d.sound,
        haptics: j['haptics'] is bool ? j['haptics'] as bool : d.haptics,
      );
    } catch (_) {
      return const AppSettings();
    }
  }

  static T _pick<T extends Enum>(List<T> values, Object? name, T fallback) {
    for (final T v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }

  void _set(AppSettings next) {
    state = next;
    ref.read(keyValueStoreProvider).write(
          _settingsKey,
          jsonEncode(<String, dynamic>{
            'market': next.marketPreset.name,
            'turn': next.turnSeconds,
            'bots': next.botSpeed.name,
            'relay': next.relayUrl,
            'sound': next.sound,
            'haptics': next.haptics,
          }),
        );
  }

  void setMarket(MarketPreset preset) =>
      _set(state.copyWith(marketPreset: preset));

  void setTurnSeconds(int seconds) =>
      _set(state.copyWith(turnSeconds: seconds));

  void setBotSpeed(BotSpeed speed) => _set(state.copyWith(botSpeed: speed));

  void setSound(bool on) => _set(state.copyWith(sound: on));

  void setHaptics(bool on) => _set(state.copyWith(haptics: on));

  void setRelayUrl(String url) => _set(state.copyWith(relayUrl: url.trim()));
}

final NotifierProvider<SettingsNotifier, AppSettings> settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
