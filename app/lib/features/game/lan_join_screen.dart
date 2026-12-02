import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/market_scaffold.dart';
import '../../core/widgets/screen_header.dart';
import '../../net/lan_discovery.dart';
import '../../net/lan_lobby.dart';
import '../../net/net_utils.dart';
import '../../net/protocol.dart';
import 'lan_widgets.dart';

/// Join a game hosted on another phone on the same Wi-Fi or hotspot.
class LanJoinScreen extends ConsumerStatefulWidget {
  const LanJoinScreen({super.key, this.online = false});

  /// True to join an online room by code instead of searching the Wi-Fi.
  final bool online;

  @override
  ConsumerState<LanJoinScreen> createState() => _LanJoinScreenState();
}

class _LanJoinScreenState extends ConsumerState<LanJoinScreen> {
  final TextEditingController _address = TextEditingController();
  final TextEditingController _code = TextEditingController();
  String? _error;
  late final LanLobbyController _lobby;

  @override
  void initState() {
    super.initState();
    _lobby = ref.read(lanLobbyProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _lobby.leave();
      if (!widget.online) await _lobby.startDiscovery();
    });
  }

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() => _error = null);
    final String? error;
    if (widget.online) {
      error = await _lobby.joinOnline(code: _code.text);
    } else {
      await _lobby.stopDiscovery();
      error = await _lobby.join(address: _address.text, code: _code.text);
    }
    if (!mounted) return;
    setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final LanLobbyState lobby = ref.watch(lanLobbyProvider);

    ref.listen<LanLobbyState>(lanLobbyProvider, (LanLobbyState? a, LanLobbyState b) {
      if (b.started && !(a?.started ?? false)) {
        Navigator.of(context).pushReplacementNamed(AppRoutes.game);
      }
    });

    final bool inRoom = lobby.role == LanRole.client && lobby.joined;

    return PopScope(
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) _lobby.leave();
      },
      child: MarketScaffold(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ScreenHeader(
                  title: widget.online ? 'Join an online room' : 'Join a LAN game'),
              const SizedBox(height: 16),
              if (inRoom) ...<Widget>[
                Text('Joined room ${lobby.room}',
                    style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 20,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                SeatList(seats: lobby.seats),
                const SizedBox(height: 12),
                const Center(
                  child: Text('Waiting for the host to start the game…',
                      style: TextStyle(color: AppColors.textMuted)),
                ),
              ] else if (widget.online) ...<Widget>[
                TextField(
                  key: const Key('onlineCodeField'),
                  controller: _code,
                  maxLength: onlineCodeLength,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Room code (6 letters or digits)',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                if (_error != null || lobby.status != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error ?? lobby.status!,
                        style: const TextStyle(color: AppColors.bear)),
                  ),
                GoldButton(
                  label: lobby.connecting ? 'Connecting…' : 'Join',
                  icon: Icons.login,
                  onPressed: lobby.connecting ? null : _connect,
                ),
              ] else ...<Widget>[
                const Text('Games found on this network',
                    style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 18,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                if (lobby.found.isEmpty)
                  Text(
                    lobby.listening
                        ? 'Searching… If nothing appears, type the host\'s '
                            'address below.'
                        : 'Could not search on this phone. Type the host\'s '
                            'address below.',
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                for (final DiscoveredGame g in lobby.found)
                  Card(
                    color: AppColors.navy800,
                    child: ListTile(
                      leading: const Icon(Icons.wifi, color: AppColors.gold),
                      title: Text(g.room,
                          style: const TextStyle(
                              color: AppColors.textPrimary)),
                      subtitle: Text('${g.address} · ${g.seats} at the table',
                          style:
                              const TextStyle(color: AppColors.textMuted)),
                      onTap: () => setState(() {
                        _address.text = g.port == defaultGamePort
                            ? g.address
                            : '${g.address}:${g.port}';
                      }),
                    ),
                  ),
                const SizedBox(height: 16),
                TextField(
                  controller: _address,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: "Host's address (for example 192.168.1.5)",
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  decoration: const InputDecoration(
                    labelText: 'Room code (4 digits)',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                if (_error != null || lobby.status != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error ?? lobby.status!,
                        style: const TextStyle(color: AppColors.bear)),
                  ),
                GoldButton(
                  label: lobby.connecting ? 'Connecting…' : 'Join',
                  icon: Icons.login,
                  onPressed: lobby.connecting ? null : _connect,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
