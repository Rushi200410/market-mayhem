import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../../core/format.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/market_scaffold.dart';
import '../../core/widgets/screen_header.dart';
import '../../game/companies_data.dart';
import '../../game/game_controller.dart';
import '../../net/lan_lobby.dart';
import '../../net/protocol.dart';
import 'lan_widgets.dart';
import 'option_choice.dart';

/// The host's lobby: shows the room code, who has joined, and the game
/// options. The host's phone runs the game for everyone.
class LanHostScreen extends ConsumerStatefulWidget {
  const LanHostScreen({super.key, this.online = false});

  /// True for an online room (through the relay) instead of a Wi-Fi room.
  final bool online;

  @override
  ConsumerState<LanHostScreen> createState() => _LanHostScreenState();
}

class _LanHostScreenState extends ConsumerState<LanHostScreen> {
  String? _error;
  bool _starting = true;

  int _companyCount = 8;
  int _cash = 100000;
  int _trades = 3;
  int _cards = 8;
  int? _rounds = 10;
  BotDifficulty _difficulty = BotDifficulty.medium;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final LanLobbyController lobby = ref.read(lanLobbyProvider.notifier);
      final String? error = widget.online
          ? await lobby.startOnlineHosting()
          : await lobby.startHosting();
      if (!mounted) return;
      setState(() {
        _error = error;
        _starting = false;
      });
    });
  }

  void _start() {
    final String? error = ref.read(lanLobbyProvider.notifier).startGame(
          GameSetup(
            mode: LocalMode.lanHost,
            companyCount: _companyCount,
            startingCash: Money.rupees(_cash),
            tradesPerRound: _trades,
            cardsPerPlayer: _cards,
            maxRounds: _rounds,
            difficulty: _difficulty,
          ),
        );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pushReplacementNamed(AppRoutes.game);
  }

  @override
  Widget build(BuildContext context) {
    final LanLobbyState lobby = ref.watch(lanLobbyProvider);
    final LanLobbyController ctl = ref.read(lanLobbyProvider.notifier);
    final bool ready = lobby.role == LanRole.host;

    final String port =
        lobby.port == null || lobby.port == defaultGamePort ? '' : ':${lobby.port}';

    return PopScope(
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) ctl.leave();
      },
      child: MarketScaffold(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ScreenHeader(
                  title: widget.online ? 'Host an online room' : 'Host a LAN game'),
              const SizedBox(height: 16),
              if (_starting)
                const Center(child: CircularProgressIndicator())
              else if (!ready)
                Text(_error ?? 'Could not start.',
                    style: const TextStyle(color: AppColors.bear))
              else ...<Widget>[
                if (lobby.status != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(lobby.status!,
                        style: const TextStyle(color: AppColors.bear)),
                  ),
                _RoomCard(
                  room: lobby.room,
                  online: widget.online,
                  addresses: <String>[
                    for (final String a in lobby.addresses) '$a$port',
                  ],
                ),
                const SizedBox(height: 16),
                const Text('At the table',
                    style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 18,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                SeatList(seats: lobby.seats, onRemoveBot: ctl.removeBot),
                OutlinedButton.icon(
                  onPressed:
                      lobby.seats.length >= maxSeats ? null : ctl.addBot,
                  icon: const Icon(Icons.smart_toy),
                  label: const Text('Add computer player'),
                ),
                const SizedBox(height: 20),
                OptionChoice<int>(
                  label: 'Companies',
                  values: const <int>[6, 8, 10, 12, 16, 20],
                  selected: _companyCount,
                  onSelected: (int v) => setState(() => _companyCount = v),
                ),
                OptionChoice<int>(
                  label: 'Starting cash',
                  values: const <int>[50000, 100000, 200000, 500000],
                  selected: _cash,
                  format: (int v) => '₹${groupIndian(v)}',
                  onSelected: (int v) => setState(() => _cash = v),
                ),
                OptionChoice<int>(
                  label: 'Trades per round',
                  values: const <int>[3, 5],
                  selected: _trades,
                  onSelected: (int v) => setState(() => _trades = v),
                ),
                OptionChoice<int>(
                  label: 'Cards per player',
                  values: const <int>[6, 8, 10, 12],
                  selected: _cards,
                  onSelected: (int v) => setState(() => _cards = v),
                ),
                OptionChoice<int?>(
                  label: 'Rounds',
                  values: const <int?>[5, 10, 15, null],
                  selected: _rounds,
                  format: (int? v) => v == null ? 'Unlimited' : '$v',
                  onSelected: (int? v) => setState(() => _rounds = v),
                ),
                OptionChoice<BotDifficulty>(
                  label: 'Computer players',
                  values: BotDifficulty.values,
                  selected: _difficulty,
                  format: (BotDifficulty d) => switch (d) {
                    BotDifficulty.easy => 'Easy',
                    BotDifficulty.medium => 'Medium',
                    BotDifficulty.hard => 'Hard',
                  },
                  onSelected: (BotDifficulty v) =>
                      setState(() => _difficulty = v),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error!,
                        style: const TextStyle(color: AppColors.bear)),
                  ),
                GoldButton(
                  label: 'Start game (${lobby.seats.length} at the table)',
                  icon: Icons.play_arrow,
                  onPressed: lobby.seats.length >= 2 ? _start : null,
                ),
                const SizedBox(height: 8),
                Text(
                  'Max $maxCompanies companies exist. If a player loses '
                  'connection, a computer player takes their seat.',
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RoomCard extends StatelessWidget {
  const _RoomCard({
    required this.room,
    required this.addresses,
    required this.online,
  });

  final String room;
  final bool online;
  final List<String> addresses;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.navy800,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold),
      ),
      child: Column(
        children: <Widget>[
          const Text('Room code',
              style: TextStyle(color: AppColors.textMuted)),
          Text(room,
              style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 44,
                  letterSpacing: 8,
                  fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          if (online)
            const Text(
              'Tell your friends this code. They open Online Room → Join a '
              'room and type it in. Everyone needs internet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            )
          else if (addresses.isEmpty)
            const Text(
              'No Wi-Fi address found. Turn on Wi-Fi or a hotspot.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.bear),
            )
          else ...<Widget>[
            const Text('If friends cannot see the game, tell them to type:',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            for (final String a in addresses)
              SelectableText(a,
                  style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700)),
          ],
        ],
      ),
    );
  }
}
