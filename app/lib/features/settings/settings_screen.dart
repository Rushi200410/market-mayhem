import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/error_log.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/market_scaffold.dart';
import '../../core/widgets/screen_header.dart';
import '../../game/companies_data.dart';
import '../game/option_choice.dart';
import 'settings_provider.dart';

/// Market preset, turn timer and computer-player speed.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _relay =
      TextEditingController(text: ref.read(settingsProvider).relayUrl);

  @override
  void dispose() {
    _relay.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = ref.watch(settingsProvider);
    final SettingsNotifier ctl = ref.read(settingsProvider.notifier);

    return MarketScaffold(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const ScreenHeader(title: 'Settings'),
            const SizedBox(height: 16),
            OptionChoice<MarketPreset>(
              label: 'Market',
              values: MarketPreset.values,
              selected: settings.marketPreset,
              format: (MarketPreset p) => p.label,
              onSelected: ctl.setMarket,
            ),
            OptionChoice<int>(
              label: 'Turn timer',
              values: const <int>[0, 20, 30, 45],
              selected: settings.turnSeconds,
              format: (int s) => s == 0 ? 'Off' : '$s s',
              onSelected: ctl.setTurnSeconds,
            ),
            OptionChoice<BotSpeed>(
              label: 'Computer player speed',
              values: BotSpeed.values,
              selected: settings.botSpeed,
              format: (BotSpeed s) => s.label,
              onSelected: ctl.setBotSpeed,
            ),
            OptionChoice<bool>(
              label: 'Click sounds',
              values: const <bool>[true, false],
              selected: settings.sound,
              format: (bool v) => v ? 'On' : 'Off',
              onSelected: ctl.setSound,
            ),
            OptionChoice<bool>(
              label: 'Vibration',
              values: const <bool>[true, false],
              selected: settings.haptics,
              format: (bool v) => v ? 'On' : 'Off',
              onSelected: ctl.setHaptics,
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('relayField'),
              controller: _relay,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Online relay address (for Online Room only)',
                hintText: 'market-mayhem-relay.your-name.workers.dev',
              ),
              onChanged: ctl.setRelayUrl,
            ),
            const SizedBox(height: 8),
            const Text(
              'Changes apply to games you start next. In a LAN game the '
              "host's market and timer are used for everyone. Settings are "
              'saved on this phone.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('copyReport'),
                    icon: const Icon(Icons.bug_report_outlined),
                    label: const Text('Copy problem report'),
                    onPressed: () async {
                      final ScaffoldMessengerState messenger =
                          ScaffoldMessenger.of(context);
                      final ErrorLog log = ref.read(errorLogProvider);
                      await Clipboard.setData(
                          ClipboardData(text: log.report()));
                      messenger.showSnackBar(const SnackBar(
                          content: Text('Copied. Paste it in a message.')));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  key: const Key('clearReport'),
                  onPressed: () => ref.read(errorLogProvider).clear(),
                  child: const Text('Clear'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Company names are used for fun, like in a board game. Prices, '
              'cards and events are invented, are not real market data, and '
              'the game is not connected to or endorsed by any company.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
