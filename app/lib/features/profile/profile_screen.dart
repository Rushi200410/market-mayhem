import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/market_scaffold.dart';
import '../../core/widgets/screen_header.dart';
import 'profile_provider.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  static const int _maxNameLength = 16;

  late final TextEditingController _nameController;
  late int _avatarIndex;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    final PlayerProfile current = ref.read(profileProvider);
    _nameController = TextEditingController(text: current.name);
    _avatarIndex = current.avatarIndex;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _save() {
    final String name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Please enter a name.');
      return;
    }
    if (name.length > _maxNameLength) {
      setState(() => _nameError = 'Use $_maxNameLength characters or fewer.');
      return;
    }

    ref.read(profileProvider.notifier).update(
          name: name,
          avatarIndex: _avatarIndex,
        );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Profile saved.')));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return MarketScaffold(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const ScreenHeader(title: 'Player Profile'),
            const SizedBox(height: 24),
            Center(
              child: CircleAvatar(
                radius: 44,
                backgroundColor: AppColors.navy700,
                child: Icon(
                  Avatars.at(_avatarIndex),
                  size: 44,
                  color: AppColors.gold,
                ),
              ),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _nameController,
              maxLength: _maxNameLength,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Player name',
                errorText: _nameError,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
            ),
            const SizedBox(height: 16),
            const Text(
              'Choose an avatar',
              style: TextStyle(color: AppColors.textMuted, fontSize: 14),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: <Widget>[
                for (int i = 0; i < Avatars.icons.length; i++)
                  _AvatarChoice(
                    icon: Avatars.icons[i],
                    selected: i == _avatarIndex,
                    onTap: () => setState(() => _avatarIndex = i),
                  ),
              ],
            ),
            const SizedBox(height: 32),
            GoldButton(
              label: 'Save Profile',
              icon: Icons.check,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}

class _AvatarChoice extends StatelessWidget {
  const _AvatarChoice({
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.navy800,
          border: Border.all(
            color: selected ? AppColors.gold : AppColors.navy700,
            width: selected ? 3 : 1,
          ),
        ),
        child: Icon(
          icon,
          color: selected ? AppColors.gold : AppColors.textMuted,
        ),
      ),
    );
  }
}
