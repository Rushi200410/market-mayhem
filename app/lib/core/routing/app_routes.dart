import 'package:flutter/material.dart';

import '../../features/game/game_screen.dart';
import '../../features/game/game_setup_screen.dart';
import '../../features/game/lan_host_screen.dart';
import '../../features/help/how_to_play_screen.dart';
import '../../features/history/history_screen.dart';
import '../../features/game/lan_join_screen.dart';
import '../../features/menu/main_menu_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../game/game_controller.dart';
import '../../features/mode_select/game_mode_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/splash/splash_screen.dart';

/// Route names and the page transition used by the whole app.
/// Plain Navigator is enough for now; no routing package needed.
class AppRoutes {
  AppRoutes._();

  static const String splash = '/';
  static const String menu = '/menu';
  static const String modes = '/modes';
  static const String profile = '/profile';
  static const String setup = '/setup';
  static const String game = '/game';
  static const String settings = '/settings';
  static const String lanHost = '/lan-host';
  static const String lanJoin = '/lan-join';
  static const String history = '/history';
  static const String howToPlay = '/how-to-play';
  static const String onlineHost = '/online-host';
  static const String onlineJoin = '/online-join';

  static Route<void> onGenerateRoute(RouteSettings settings) {
    final Widget page;
    switch (settings.name) {
      case splash:
        page = const SplashScreen();
      case modes:
        page = const GameModeScreen();
      case profile:
        page = const ProfileScreen();
      case setup:
        page = GameSetupScreen(
          mode: settings.arguments is LocalMode
              ? settings.arguments! as LocalMode
              : LocalMode.singlePlayer,
        );
      case game:
        page = const GameScreen();
      case AppRoutes.settings:
        page = const SettingsScreen();
      case lanHost:
        page = const LanHostScreen();
      case lanJoin:
        page = const LanJoinScreen();
      case history:
        page = const HistoryScreen();
      case howToPlay:
        page = const HowToPlayScreen();
      case onlineHost:
        page = const LanHostScreen(online: true);
      case onlineJoin:
        page = const LanJoinScreen(online: true);
      case menu:
      default:
        page = const MainMenuScreen();
    }

    // A short fade is cheap to draw, so it is safe on low-end phones.
    return PageRouteBuilder<void>(
      settings: settings,
      opaque: true,
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (BuildContext context, Animation<double> animation,
              Animation<double> secondaryAnimation) =>
          page,
      transitionsBuilder: (BuildContext context, Animation<double> animation,
              Animation<double> secondaryAnimation, Widget child) =>
          FadeTransition(opacity: animation, child: child),
    );
  }
}
