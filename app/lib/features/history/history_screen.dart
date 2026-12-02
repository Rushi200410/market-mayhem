import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/market_scaffold.dart';
import '../../core/widgets/screen_header.dart';
import '../../game/save_store.dart';

const List<String> _months = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "29 Nov 2026, 14:05"
String formatWhen(DateTime t) {
  final String hh = t.hour.toString().padLeft(2, '0');
  final String mm = t.minute.toString().padLeft(2, '0');
  return '${t.day} ${_months[t.month - 1]} ${t.year}, $hh:$mm';
}

String modeLabelOf(String mode) => switch (mode) {
      'passAndPlay' => 'Pass & Play',
      'lanHost' => 'LAN / online (host)',
      _ => 'Single Player',
    };

/// The last finished games on this phone.
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<HistoryEntry> history = ref.watch(saveProvider).history;

    return MarketScaffold(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const ScreenHeader(title: 'Game history'),
            const SizedBox(height: 16),
            if (history.isEmpty)
              const Text(
                'No finished games yet. Finish a game and it will show up here.',
                style: TextStyle(color: AppColors.textMuted),
              ),
            for (final HistoryEntry e in history)
              Card(
                color: AppColors.navy800,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        e.winners.isEmpty
                            ? 'No winner'
                            : 'Winner: ${e.winners.join(', ')}',
                        style: const TextStyle(
                          color: AppColors.gold,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${modeLabelOf(e.mode)} · ${e.rounds} rounds · '
                        '${formatWhen(e.playedAt)}',
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      for (int i = 0; i < e.standings.length; i++)
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                '${i + 1}. ${e.standings[i].name}',
                                style: const TextStyle(
                                    color: AppColors.textPrimary),
                              ),
                            ),
                            Text(
                              rupees(Money(e.standings[i].netWorthMinor)),
                              style: const TextStyle(
                                  color: AppColors.textPrimary),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            if (history.isNotEmpty)
              TextButton(
                onPressed: () => ref.read(saveProvider.notifier).clearHistory(),
                child: const Text('Clear history'),
              ),
          ],
        ),
      ),
    );
  }
}
