import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../net/lan_lobby.dart';
import '../profile/profile_provider.dart';

/// The list of seats at the table, shared by the host and player lobbies.
class SeatList extends StatelessWidget {
  const SeatList({super.key, required this.seats, this.onRemoveBot});

  final List<LobbySeat> seats;
  final void Function(String seatId)? onRemoveBot;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (final LobbySeat s in seats)
          Card(
            color: AppColors.navy800,
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.navy700,
                child: Icon(Avatars.at(s.avatarIndex), color: AppColors.gold),
              ),
              title: Text(s.name,
                  style: const TextStyle(color: AppColors.textPrimary)),
              subtitle: Text(
                s.isBot ? 'Computer player' : 'Player',
                style: const TextStyle(color: AppColors.textMuted),
              ),
              trailing: s.isBot && onRemoveBot != null
                  ? IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.close, color: AppColors.bear),
                      onPressed: () => onRemoveBot!(s.id),
                    )
                  : null,
            ),
          ),
      ],
    );
  }
}
