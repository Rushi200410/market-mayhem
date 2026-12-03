import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/key_value_store.dart';

const String _tourKey = 'mm.tourSeen.v1';

/// Whether the player has finished (or skipped) the first-time tour.
/// Saved on the phone. `replay()` makes the tour show again next game.
class TourNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(keyValueStoreProvider).read(_tourKey) == '1';

  void markSeen() {
    state = true;
    ref.read(keyValueStoreProvider).write(_tourKey, '1');
  }

  void replay() {
    state = false;
    ref.read(keyValueStoreProvider).remove(_tourKey);
  }
}

final NotifierProvider<TourNotifier, bool> tourSeenProvider =
    NotifierProvider<TourNotifier, bool>(TourNotifier.new);

/// The widgets the tour points at. The board attaches these keys.
class TourKeys {
  final GlobalKey tile = GlobalKey(debugLabel: 'tourTile');
  final GlobalKey buy = GlobalKey(debugLabel: 'tourBuy');
  final GlobalKey sell = GlobalKey(debugLabel: 'tourSell');
  final GlobalKey mySeat = GlobalKey(debugLabel: 'tourMySeat');
  final GlobalKey pass = GlobalKey(debugLabel: 'tourPass');
  final GlobalKey cards = GlobalKey(debugLabel: 'tourCards');
  final GlobalKey players = GlobalKey(debugLabel: 'tourPlayers');
}

final Provider<TourKeys> tourKeysProvider =
    Provider<TourKeys>((Ref ref) => TourKeys());
