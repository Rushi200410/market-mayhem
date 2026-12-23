import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/market_scaffold.dart';
import '../../game/game_controller.dart';
import '../../game/save_store.dart';
import '../profile/profile_provider.dart';

class MainMenuScreen extends ConsumerWidget {
  const MainMenuScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlayerProfile profile = ref.watch(profileProvider);
    final SavedGameInfo? saved = ref.watch(saveProvider).game;

    return MarketScaffold(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - 48),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const BrandLogo(size: 84),
                  const SizedBox(height: 12),
                  const Text(
                    'MARKET MAYHEM',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.gold,
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(Avatars.at(profile.avatarIndex),
                          color: AppColors.gold, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Welcome, ${profile.name}',
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  if (saved != null) ...<Widget>[
                    GoldButton(
                      label: 'Continue · ${saved.modeLabel}, round ${saved.round}',
                      icon: Icons.restore,
                      onPressed: () {
                        final String? error = ref
                            .read(gameControllerProvider.notifier)
                            .resumeGame();
                        if (error != null) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(error)));
                          return;
                        }
                        Navigator.of(context).pushNamed(AppRoutes.game);
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  GoldButton(
                    label: 'Play',
                    icon: Icons.play_arrow,
                    onPressed: () =>
                        Navigator.of(context).pushNamed(AppRoutes.modes),
                  ),
                  const SizedBox(height: 12),
                  GoldButton(
                    label: 'Player Profile',
                    icon: Icons.person,
                    onPressed: () =>
                        Navigator.of(context).pushNamed(AppRoutes.profile),
                  ),
                  const SizedBox(height: 12),
                  GoldButton(
                    label: 'How to play',
                    icon: Icons.menu_book,
                    onPressed: () =>
                        Navigator.of(context).pushNamed(AppRoutes.howToPlay),
                  ),
                  const SizedBox(height: 12),
                  GoldButton(
                    label: 'History',
                    icon: Icons.history,
                    onPressed: () =>
                        Navigator.of(context).pushNamed(AppRoutes.history),
                  ),
                  const SizedBox(height: 12),
                  GoldButton(
                    label: 'Settings',
                    icon: Icons.settings,
                    onPressed: () =>
                        Navigator.of(context).pushNamed(AppRoutes.settings),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Company names are for fun. Prices, cards and money are invented.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
