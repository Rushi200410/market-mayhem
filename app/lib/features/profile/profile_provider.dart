import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/key_value_store.dart';

/// The local player's identity. Saved on the phone.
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

const String _profileKey = 'mm.profile.v1';

class ProfileNotifier extends Notifier<PlayerProfile> {
  @override
  PlayerProfile build() {
    const PlayerProfile fallback = PlayerProfile(name: 'Player', avatarIndex: 0);
    final String? text = ref.read(keyValueStoreProvider).read(_profileKey);
    if (text == null) return fallback;
    try {
      final Object? j = jsonDecode(text);
      if (j is Map<String, dynamic> &&
          j['name'] is String &&
          (j['name'] as String).trim().isNotEmpty &&
          j['avatar'] is int) {
        return PlayerProfile(
            name: j['name'] as String, avatarIndex: j['avatar'] as int);
      }
    } catch (_) {}
    return fallback;
  }

  void update({required String name, required int avatarIndex}) {
    state = PlayerProfile(name: name, avatarIndex: avatarIndex);
    ref.read(keyValueStoreProvider).write(
          _profileKey,
          jsonEncode(<String, dynamic>{'name': name, 'avatar': avatarIndex}),
        );
  }
}

final NotifierProvider<ProfileNotifier, PlayerProfile> profileProvider =
    NotifierProvider<ProfileNotifier, PlayerProfile>(ProfileNotifier.new);
