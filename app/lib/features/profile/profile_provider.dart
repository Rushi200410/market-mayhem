import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The local player's identity. Kept in memory only for now;
/// saving it to SQLite comes in a later phase.
class PlayerProfile {
  const PlayerProfile({required this.name, required this.avatarIndex});

  final String name;
  final int avatarIndex;
}

/// Placeholder avatars (icons). Real artwork is added in the polish phase.
class Avatars {
  Avatars._();

  static const List<IconData> icons = <IconData>[
    Icons.rocket_launch,
    Icons.pets,
    Icons.diamond,
    Icons.bolt,
    Icons.local_fire_department,
    Icons.anchor,
    Icons.psychology,
    Icons.emoji_events,
  ];

  static IconData at(int index) => icons[index % icons.length];
}

class ProfileNotifier extends Notifier<PlayerProfile> {
  @override
  PlayerProfile build() => const PlayerProfile(name: 'Player', avatarIndex: 0);

  void update({required String name, required int avatarIndex}) {
    state = PlayerProfile(name: name, avatarIndex: avatarIndex);
  }
}

final NotifierProvider<ProfileNotifier, PlayerProfile> profileProvider =
    NotifierProvider<ProfileNotifier, PlayerProfile>(ProfileNotifier.new);
