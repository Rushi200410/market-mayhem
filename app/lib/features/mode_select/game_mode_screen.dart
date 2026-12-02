import 'package:flutter/material.dart';

import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/market_scaffold.dart';
import '../../core/widgets/screen_header.dart';
import '../../game/game_controller.dart';

class _GameMode {
  const _GameMode({
    required this.title,
    required this.description,
    required this.requirement,
    required this.icon,
  });

  final String title;
  final String description;
  final String requirement;
  final IconData icon;
}

class GameModeScreen extends StatelessWidget {
  const GameModeScreen({super.key});

  static const List<_GameMode> _modes = <_GameMode>[
    _GameMode(
      title: 'Single Player',
      description: 'Compete against computer opponents.',
      requirement: 'Works offline',
      icon: Icons.smart_toy,
    ),
    _GameMode(
      title: 'Pass & Play',
      description: 'Share one device with friends.',
      requirement: 'Works offline',
      icon: Icons.people,
    ),
    _GameMode(
      title: 'LAN Game',
      description: 'Play on the same Wi-Fi or hotspot.',
      requirement: 'Same network, no internet needed',
      icon: Icons.wifi,
    ),
    _GameMode(
      title: 'Online Room',
      description: 'Create a room and share the code.',
      requirement: 'Needs internet + a free relay (see Settings)',
      icon: Icons.public,
    ),
  ];

  void _open(BuildContext context, _GameMode mode) {
    switch (mode.title) {
      case 'Single Player':
        Navigator.of(context)
            .pushNamed(AppRoutes.setup, arguments: LocalMode.singlePlayer);
      case 'Pass & Play':
        Navigator.of(context)
            .pushNamed(AppRoutes.setup, arguments: LocalMode.passAndPlay);
      case 'LAN Game':
        _choose(context, AppRoutes.lanHost, AppRoutes.lanJoin);
      default:
        _choose(context, AppRoutes.onlineHost, AppRoutes.onlineJoin);
    }
  }

  void _choose(BuildContext context, String hostRoute, String joinRoute) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.navy800,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.wifi_tethering, color: AppColors.gold),
              title: const Text('Host a game'),
              subtitle: const Text('Your phone runs the game for everyone.'),
              onTap: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pushNamed(hostRoute);
              },
            ),
            ListTile(
              leading: const Icon(Icons.login, color: AppColors.gold),
              title: const Text('Join a game'),
              subtitle: const Text('Connect to a friend who is hosting.'),
              onTap: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pushNamed(joinRoute);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MarketScaffold(
      maxWidth: 900,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const ScreenHeader(title: 'Choose Game Mode'),
            const SizedBox(height: 24),
            // One column on phones, two on wider screens such as tablets.
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                const double spacing = 16;
                final int columns = constraints.maxWidth >= 560 ? 2 : 1;
                final double cardWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;

                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: <Widget>[
                    for (final _GameMode mode in _modes)
                      SizedBox(
                        width: cardWidth,
                        child: _ModeCard(
                          mode: mode,
                          onTap: () => _open(context, mode),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({required this.mode, required this.onTap});

  final _GameMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.navy800,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.navy700),
          ),
          child: Row(
            children: <Widget>[
              Icon(mode.icon, size: 36, color: AppColors.gold),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      mode.title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      mode.description,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      mode.requirement,
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
