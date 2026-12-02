import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/storage/key_value_store.dart';

const String _gameKey = 'mm.savedGame.v1';
const String _historyKey = 'mm.history.v1';
const int maxHistory = 30;

/// A short description of the saved game, for the "Continue" button.
class SavedGameInfo {
  const SavedGameInfo({
    required this.savedAt,
    required this.mode,
    required this.round,
    required this.players,
  });

  final DateTime savedAt;

  /// 'singlePlayer' or 'passAndPlay'.
  final String mode;
  final int round;
  final int players;

  String get modeLabel =>
      mode == 'passAndPlay' ? 'Pass & Play' : 'Single Player';
}

/// One finished game in the history list.
class HistoryEntry {
  const HistoryEntry({
    required this.playedAt,
    required this.mode,
    required this.rounds,
    required this.winners,
    required this.standings,
  });

  final DateTime playedAt;
  final String mode;
  final int rounds;
  final List<String> winners;

  /// Richest first: name and final net worth in paise.
  final List<({String name, int netWorthMinor})> standings;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'at': playedAt.toIso8601String(),
        'mode': mode,
        'rounds': rounds,
        'winners': winners,
        'standings': <Map<String, dynamic>>[
          for (final ({String name, int netWorthMinor}) s in standings)
            <String, dynamic>{'name': s.name, 'worth': s.netWorthMinor},
        ],
      };

  static HistoryEntry? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final Object? at = raw['at'];
    final Object? mode = raw['mode'];
    final Object? rounds = raw['rounds'];
    final Object? winners = raw['winners'];
    final Object? standings = raw['standings'];
    if (at is! String ||
        mode is! String ||
        rounds is! int ||
        winners is! List<dynamic> ||
        standings is! List<dynamic>) {
      return null;
    }
    final DateTime? when = DateTime.tryParse(at);
    if (when == null) return null;
    final List<({String name, int netWorthMinor})> rows =
        <({String name, int netWorthMinor})>[];
    for (final Object? item in standings) {
      if (item is Map<String, dynamic> &&
          item['name'] is String &&
          item['worth'] is int) {
        rows.add((name: item['name'] as String, netWorthMinor: item['worth'] as int));
      }
    }
    return HistoryEntry(
      playedAt: when,
      mode: mode,
      rounds: rounds,
      winners: <String>[for (final Object? w in winners) if (w is String) w],
      standings: rows,
    );
  }
}

class SaveState {
  const SaveState({this.game, this.history = const <HistoryEntry>[]});

  final SavedGameInfo? game;
  final List<HistoryEntry> history;
}

/// Reads and writes the autosave and the history on the device. A damaged
/// save is ignored (and removed) instead of crashing the app.
class SaveNotifier extends Notifier<SaveState> {
  KeyValueStore get _store => ref.read(keyValueStoreProvider);

  @override
  SaveState build() {
    return SaveState(game: _infoOf(_readGame()), history: _readHistory());
  }

  Map<String, dynamic>? _readGame() {
    final String? text = _store.read(_gameKey);
    if (text == null) return null;
    try {
      final Object? decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    _store.remove(_gameKey);
    return null;
  }

  SavedGameInfo? _infoOf(Map<String, dynamic>? json) {
    if (json == null) return null;
    final Object? at = json['savedAt'];
    final Object? mode = json['mode'];
    final Object? game = json['game'];
    if (at is! String || mode is! String || game is! Map<String, dynamic>) {
      return null;
    }
    final Object? round = game['round'];
    final Object? players = game['players'];
    final DateTime? when = DateTime.tryParse(at);
    if (when == null || round is! int || players is! List<dynamic>) return null;
    return SavedGameInfo(
        savedAt: when, mode: mode, round: round, players: players.length);
  }

  List<HistoryEntry> _readHistory() {
    final String? text = _store.read(_historyKey);
    if (text == null) return const <HistoryEntry>[];
    try {
      final Object? decoded = jsonDecode(text);
      if (decoded is List<dynamic>) {
        return <HistoryEntry>[
          for (final Object? item in decoded)
            if (HistoryEntry.fromJson(item) != null) HistoryEntry.fromJson(item)!,
        ];
      }
    } catch (_) {}
    return const <HistoryEntry>[];
  }

  /// The saved game's full JSON (controller format), or null.
  Map<String, dynamic>? loadGameJson() => _readGame();

  /// Replaces the autosave. [json] has keys savedAt, mode, game, ...
  Future<void> saveGame(Map<String, dynamic> json) async {
    state = SaveState(game: _infoOf(json), history: state.history);
    await _store.write(_gameKey, jsonEncode(json));
  }

  Future<void> clearGame() async {
    state = SaveState(history: state.history);
    await _store.remove(_gameKey);
  }

  Future<void> addHistory(HistoryEntry entry) async {
    final List<HistoryEntry> list = <HistoryEntry>[
      entry,
      ...state.history,
    ].take(maxHistory).toList();
    state = SaveState(game: state.game, history: list);
    await _store.write(
      _historyKey,
      jsonEncode(<Map<String, dynamic>>[for (final HistoryEntry e in list) e.toJson()]),
    );
  }

  Future<void> clearHistory() async {
    state = SaveState(game: state.game);
    await _store.remove(_historyKey);
  }
}

final NotifierProvider<SaveNotifier, SaveState> saveProvider =
    NotifierProvider<SaveNotifier, SaveState>(SaveNotifier.new);
