import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../core/feedback/game_feedback.dart';
import '../features/profile/profile_provider.dart';
import '../features/settings/settings_provider.dart';
import '../net/lan_lobby.dart';
import 'companies_data.dart';
import 'save_store.dart';

/// How the game is being played. The two LAN modes are network games: the
/// host phone runs the engine, other phones are clients.
enum LocalMode { singlePlayer, passAndPlay, lanHost, lanClient }

/// Names of the computer opponents, in the order they are added.
final List<String> botNames = <String>[
  for (final BotPersonality p in botPersonalities) p.name,
];

/// Everything chosen on the setup screen.
class GameSetup {
  const GameSetup({
    required this.mode,
    this.humanNames = const <String>[],
    this.botCount = 1,
    this.companyCount = 6,
    this.startingCash = const Money(10000000),
    this.tradesPerRound = 3,
    this.cardsPerPlayer = 8,
    this.maxRounds,
    this.difficulty = BotDifficulty.medium,
  });

  final LocalMode mode;

  /// Single Player only: how well the computer players play.
  final BotDifficulty difficulty;

  /// Pass & Play only: one name per player on the device.
  final List<String> humanNames;

  /// Single Player only: number of computer opponents.
  final int botCount;

  final int companyCount;
  final Money startingCash;
  final int tradesPerRound;
  final int cardsPerPlayer;

  /// Null means unlimited rounds.
  final int? maxRounds;
}

/// What the screens need. The engine's [GameState] holds everyone's private
/// cards, so only the controller and screens that show the current viewer's
/// own information may read from it directly.
class GameUiState {
  const GameUiState({
    this.game,
    this.mode = LocalMode.singlePlayer,
    this.humanIds = const <String>{},
    this.handoverFor,
    this.cardsVisible = true,
    this.message,
    this.myId,
    this.disconnected = false,
    this.thinkingBotId,
    this.turnStartedAt,
  });

  final GameState? game;
  final LocalMode mode;

  /// Players controlled by a person (the rest are computer players).
  final Set<String> humanIds;

  /// Pass & Play: the player the device must be handed to. While this is set
  /// the game screen shows only the handover screen.
  final String? handoverFor;

  /// Whether the viewer's private cards are shown on screen.
  final bool cardsVisible;

  /// The last rejection message, if any.
  final String? message;

  /// LAN games: the seat of the person holding this phone.
  final String? myId;

  /// LAN client: the connection to the host was lost.
  final bool disconnected;

  /// A computer player that is "thinking" before its move, if any.
  final String? thinkingBotId;

  /// When the current turn began (for the turn timer display).
  final DateTime? turnStartedAt;

  bool get isNetwork => mode == LocalMode.lanHost || mode == LocalMode.lanClient;

  /// Only the host (or a local game) may calculate prices and start rounds.
  bool get canControlRound => mode != LocalMode.lanClient;

  GameUiState copyWith({
    GameState? game,
    LocalMode? mode,
    Set<String>? humanIds,
    String? handoverFor,
    bool clearHandover = false,
    bool? cardsVisible,
    String? message,
    bool clearMessage = false,
    bool? disconnected,
    bool clearThinking = false,
    String? thinkingBotId,
    DateTime? turnStartedAt,
    bool clearTurnStart = false,
  }) =>
      GameUiState(
        game: game ?? this.game,
        mode: mode ?? this.mode,
        humanIds: humanIds ?? this.humanIds,
        handoverFor: clearHandover ? null : (handoverFor ?? this.handoverFor),
        cardsVisible: cardsVisible ?? this.cardsVisible,
        message: clearMessage ? null : (message ?? this.message),
        myId: myId,
        disconnected: disconnected ?? this.disconnected,
        thinkingBotId:
            clearThinking ? null : (thinkingBotId ?? this.thinkingBotId),
        turnStartedAt:
            clearTurnStart ? null : (turnStartedAt ?? this.turnStartedAt),
      );

  /// The player whose private information may be shown right now: the human
  /// in Single Player, the person holding this phone in a LAN game, or
  /// whoever's turn it is in Pass & Play.
  String? get viewerId {
    final GameState? g = game;
    if (g == null) return null;
    if (mode == LocalMode.singlePlayer) return 'p1';
    if (isNetwork) return myId;
    return g.currentPlayerId;
  }
}

/// Runs a game: Single Player, Pass & Play, or a LAN game (as host, the
/// engine runs here; as a player, this only mirrors what the host sends). Every rule lives in the engine;
/// this class only turns button presses into commands.
class GameController extends Notifier<GameUiState> {
  int _seq = 0;

  /// Added to command ids after a game is resumed from a save, so new ids
  /// can never equal ids that the saved game already used.
  String _idSalt = '';

  /// Computer player id -> personality, and the chosen difficulty.
  final Map<String, BotPersonality> _personalities = <String, BotPersonality>{};
  BotDifficulty _difficulty = BotDifficulty.medium;
  Random _random = Random();

  Timer? _botTimer;
  Timer? _turnTimer;
  String? _turnKey;

  @override
  GameUiState build() {
    ref.onDispose(_cancelTimers);
    return const GameUiState();
  }

  void _cancelTimers() {
    _botTimer?.cancel();
    _turnTimer?.cancel();
    _botTimer = null;
    _turnTimer = null;
  }

  /// Command ids must be unique across every phone in a LAN game, so each
  /// seat uses its own prefix.
  String _newId() => '${state.myId ?? 'ui'}$_idSalt-${_seq++}';

  // ------------------------------------------------------------------ start

  /// Starts a local game (Single Player or Pass & Play).
  /// Returns an error message, or null on success.
  String? startGame(GameSetup setup) {
    final List<PlayerSetup> players = <PlayerSetup>[];
    final Set<String> humans = <String>{};
    _personalities.clear();

    if (setup.mode == LocalMode.singlePlayer) {
      final PlayerProfile profile = ref.read(profileProvider);
      players.add(PlayerSetup(
        id: 'p1',
        name: profile.name,
        avatarIndex: profile.avatarIndex,
      ));
      humans.add('p1');
      for (int i = 0; i < setup.botCount; i++) {
        final BotPersonality p = botPersonalities[i % botPersonalities.length];
        players.add(PlayerSetup(
          id: 'p${i + 2}',
          name: p.name,
          avatarIndex: (i + 1) % Avatars.icons.length,
        ));
        _personalities['p${i + 2}'] = p;
      }
    } else {
      for (int i = 0; i < setup.humanNames.length; i++) {
        final String id = 'p${i + 1}';
        players.add(PlayerSetup(
          id: id,
          name: setup.humanNames[i],
          avatarIndex: i % Avatars.icons.length,
        ));
        humans.add(id);
      }
    }
    return _begin(setup, players, humans, setup.mode, null);
  }

  /// LAN host: starts the game for everyone in the lobby. Seats marked as
  /// computer players are played by the host phone.
  String? startHostedGame(GameSetup setup, List<LobbySeat> seats) {
    final List<PlayerSetup> players = <PlayerSetup>[];
    final Set<String> humans = <String>{};
    _personalities.clear();

    int botIndex = 0;
    for (final LobbySeat seat in seats) {
      players.add(PlayerSetup(
        id: seat.id,
        name: seat.name,
        avatarIndex: seat.avatarIndex,
      ));
      if (seat.isBot) {
        _personalities[seat.id] =
            botPersonalities[botIndex++ % botPersonalities.length];
      } else {
        humans.add(seat.id);
      }
    }
    return _begin(setup, players, humans, LocalMode.lanHost, 'p1');
  }

  String? _begin(
    GameSetup setup,
    List<PlayerSetup> players,
    Set<String> humans,
    LocalMode mode,
    String? myId,
  ) {
    _cancelTimers();
    _turnKey = null;
    _idSalt = '';
    _difficulty = setup.difficulty;
    _random = Random();

    final AppSettings settings = ref.read(settingsProvider);
    if (setup.companyCount < minCompanies) {
      return 'A game needs at least $minCompanies companies.';
    }
    final List<Company> companies =
        buildCompanies(setup.companyCount, preset: settings.marketPreset);
    final int perSet = buildStandardDeck(companies).length;
    final int needed = players.length * setup.cardsPerPlayer;
    int sets = (needed + perSet - 1) ~/ perSet;
    if (sets < 1) sets = 1;

    try {
      final GameState game = GameEngine.newGame(
        config: GameConfig(
          startingCash: setup.startingCash,
          tradesPerRound: setup.tradesPerRound,
          cardsPerPlayer: setup.cardsPerPlayer,
          maxRounds: setup.maxRounds,
          turnSeconds: settings.turnSeconds,
          rules: const ActionRules(strictTiming: true),
        ),
        companies: companies,
        players: players,
        deck: buildStandardDeck(companies, sets: sets),
        seed: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
      );

      final bool pass = mode == LocalMode.passAndPlay;
      state = GameUiState(
        game: game,
        mode: mode,
        humanIds: humans,
        handoverFor: pass ? game.currentPlayerId : null,
        cardsVisible: !pass,
        myId: myId,
      );
      // Computer players may act before the first person does.
      _accept(game);
      return null;
    } on ArgumentError catch (e) {
      return e.message.toString();
    }
  }

  /// Throws the current game away. In a LAN game this also closes the
  /// connection (a player who leaves is replaced by a computer player).
  void abandonGame() {
    final bool network = state.isNetwork;
    _cancelTimers();
    _turnKey = null;
    state = const GameUiState();
    if (network) {
      ref.read(lanLobbyProvider.notifier).leave();
    }
  }

  // ---------------------------------------------------------------- helpers

  bool get _hostsBots =>
      state.mode == LocalMode.singlePlayer || state.mode == LocalMode.lanHost;

  bool get _instantBots =>
      ref.read(settingsProvider).botSpeed == BotSpeed.instant;

  /// Identifies one turn, so the timer restarts only when the turn changes.
  String _turnKeyOf(GameState g) =>
      '${g.phase.name}|${g.round}|${g.opportunity}|${g.turnIndex}|${g.currentPlayerId}';

  /// Stores the new game state, lets computer players act, and decides
  /// whether the device must be handed to somebody. In a LAN game the new
  /// state is also sent to every player. With paced bots (the default) a
  /// computer player does not move here: [_afterAccept] schedules its move
  /// after a short "thinking" pause.
  void _accept(GameState next) {
    final GameState? before = state.game;
    GameState game = next;
    if (_hostsBots) {
      if (_instantBots) game = _runBots(game);
      game = _botVotes(game);
    }

    String? handover = state.handoverFor;
    bool cardsVisible = state.cardsVisible;

    if (state.mode == LocalMode.passAndPlay) {
      if (game.phase == GamePhase.trading) {
        final String? current = game.currentPlayerId;
        if (current != null && current != before?.currentPlayerId) {
          handover = current;
          cardsVisible = false;
        }
      } else {
        handover = null;
      }
    }

    final String key = _turnKeyOf(game);
    final bool newTurn = key != _turnKey;
    _turnKey = key;

    state = state.copyWith(
      game: game,
      handoverFor: handover,
      clearHandover: handover == null,
      cardsVisible: cardsVisible,
      clearMessage: true,
      clearThinking: true,
      turnStartedAt: newTurn ? DateTime.now() : null,
      clearTurnStart: game.phase != GamePhase.trading,
    );

    if (state.mode == LocalMode.lanHost) {
      ref.read(lanLobbyProvider.notifier).broadcastGame(game);
    }
    final bool justFinished =
        game.phase == GamePhase.finished && before?.phase != GamePhase.finished;
    _save(game, justFinished: justFinished);
    _cue(game, newTurn: newTurn, justFinished: justFinished);
    _afterAccept(newTurn: newTurn);
  }

  /// Buzz or click when it becomes this phone's turn, or the game ends.
  void _cue(GameState game, {required bool newTurn, required bool justFinished}) {
    if (state.mode == LocalMode.passAndPlay) {
      if (justFinished) ref.read(feedbackProvider).play(Cue.success);
      return;
    }
    if (justFinished) {
      ref.read(feedbackProvider).play(Cue.success);
    } else if (newTurn &&
        game.phase == GamePhase.trading &&
        game.currentPlayerId != null &&
        game.currentPlayerId == state.viewerId) {
      ref.read(feedbackProvider).play(Cue.turn);
    }
  }

  // ------------------------------------------------------------ save / load

  bool get _canSave =>
      state.mode == LocalMode.singlePlayer ||
      state.mode == LocalMode.passAndPlay;

  /// Autosaves Single Player and Pass & Play games on this device. A
  /// finished game is removed from the save slot and added to the history.
  /// (LAN games are not saved: players cannot rejoin.)
  void _save(GameState game, {required bool justFinished}) {
    final SaveNotifier saves = ref.read(saveProvider.notifier);
    if (game.phase == GamePhase.finished) {
      if (_canSave) saves.clearGame();
      if (justFinished && game.finalResults != null && state.mode != LocalMode.lanClient) {
        _recordHistory(game, saves);
      }
      return;
    }
    if (!_canSave) return;
    saves.saveGame(<String, dynamic>{
      'v': 1,
      'savedAt': DateTime.now().toIso8601String(),
      'mode': state.mode.name,
      'humans': state.humanIds.toList(),
      'difficulty': _difficulty.name,
      'bots': <String, String>{
        for (final MapEntry<String, BotPersonality> e in _personalities.entries)
          e.key: e.value.name,
      },
      'game': Codec.saveToJson(game),
    });
  }

  void _recordHistory(GameState game, SaveNotifier saves) {
    final FinalResults results = game.finalResults!;
    saves.addHistory(HistoryEntry(
      playedAt: DateTime.now(),
      mode: state.mode.name,
      rounds: results.round,
      winners: <String>[
        for (final FinalStanding s in results.standings)
          if (results.winnerIds.contains(s.playerId)) s.name,
      ],
      standings: <({String name, int netWorthMinor})>[
        for (final FinalStanding s in results.standings)
          (name: s.name, netWorthMinor: s.netWorth.minor),
      ],
    ));
  }

  /// Loads the autosaved game. Returns an error message, or null on success.
  String? resumeGame() {
    final Map<String, dynamic>? json =
        ref.read(saveProvider.notifier).loadGameJson();
    if (json == null) return 'There is no saved game.';
    try {
      final GameState game = Codec.saveFromJson(json['game']);
      final LocalMode mode = LocalMode.values.firstWhere(
          (LocalMode m) => m.name == json['mode'],
          orElse: () => throw const FormatException('mode'));
      if (mode != LocalMode.singlePlayer && mode != LocalMode.passAndPlay) {
        throw const FormatException('mode');
      }
      final Set<String> humans = <String>{
        for (final Object? id in json['humans'] as List<dynamic>) id as String,
      };
      final Map<String, BotPersonality> bots = <String, BotPersonality>{
        for (final MapEntry<String, dynamic> e
            in (json['bots'] as Map<String, dynamic>).entries)
          e.key: botPersonalities.firstWhere(
              (BotPersonality p) => p.name == e.value,
              orElse: () => botPersonalities.first),
      };
      final BotDifficulty difficulty = BotDifficulty.values.firstWhere(
          (BotDifficulty d) => d.name == json['difficulty'],
          orElse: () => BotDifficulty.medium);

      _cancelTimers();
      _turnKey = null;
      _idSalt = '-r${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
      _difficulty = difficulty;
      _random = Random();
      _personalities
        ..clear()
        ..addAll(bots);

      final bool pass = mode == LocalMode.passAndPlay;
      state = GameUiState(
        game: game,
        mode: mode,
        humanIds: humans,
        handoverFor:
            pass && game.phase == GamePhase.trading ? game.currentPlayerId : null,
        cardsVisible: !pass,
      );
      _accept(game);
      return null;
    } catch (_) {
      return 'The saved game could not be loaded.';
    }
  }

  /// Schedules the next computer move, or starts the turn timer for a person.
  void _afterAccept({required bool newTurn}) {
    final GameState? g = state.game;
    final String? id = g?.currentPlayerId;
    if (g == null || g.phase != GamePhase.trading || id == null) {
      _cancelTimers();
      return;
    }

    final bool botTurn = _hostsBots && !state.humanIds.contains(id);
    if (botTurn) {
      _turnTimer?.cancel();
      if (_instantBots) return;
      if (_botTimer?.isActive ?? false) return;
      state = state.copyWith(thinkingBotId: id);
      final Duration delay =
          ref.read(settingsProvider).botSpeed.thinkingTime(_random);
      _botTimer = Timer(delay, () => _botStep(id));
      return;
    }

    _botTimer?.cancel();
    if (newTurn) _turnTimer?.cancel();
    if (newTurn && state.handoverFor == null) _startTurnTimer();
  }

  /// One paced computer move.
  void _botStep(String id) {
    final GameState? g = state.game;
    if (g == null ||
        g.phase != GamePhase.trading ||
        g.currentPlayerId != id ||
        state.humanIds.contains(id)) {
      return;
    }
    final List<Command> wishes = Bot.choose(
      view: viewFor(g, id),
      personality: _personalities[id] ?? botPersonalities.first,
      difficulty: _difficulty,
      random: _random,
      newCommandId: _newId,
    );
    for (final Command wish in wishes) {
      final ApplyResult result = GameEngine.apply(g, wish);
      if (result is Applied) {
        _accept(result.state);
        return;
      }
    }
  }

  void _startTurnTimer() {
    _turnTimer?.cancel();
    final int seconds = state.game?.config.turnSeconds ?? 0;
    // Only the host (or a local game) enforces the limit; a player's phone
    // just shows the countdown.
    if (seconds <= 0 || state.mode == LocalMode.lanClient) return;
    final String? key = _turnKey;
    _turnTimer =
        Timer(Duration(seconds: seconds), () => _onTurnTimeout(key));
  }

  /// Time ran out: the player passes.
  void _onTurnTimeout(String? key) {
    final GameState? g = state.game;
    final String? id = g?.currentPlayerId;
    if (g == null ||
        id == null ||
        g.phase != GamePhase.trading ||
        key != _turnKey ||
        state.handoverFor != null) {
      return;
    }
    _send(PassTurn(commandId: _newId(), playerId: id));
  }

  /// Computer players agree to end the game once every person has voted yes.
  GameState _botVotes(GameState game) {
    if (game.phase == GamePhase.finished || game.endVotes.isEmpty) return game;
    final List<Player> humans = game.activePlayers
        .where((Player p) => state.humanIds.contains(p.id))
        .toList();
    if (humans.isEmpty) return game;
    if (!humans.every((Player p) => game.endVotes.contains(p.id))) return game;

    GameState current = game;
    for (final Player p in game.activePlayers) {
      if (current.phase == GamePhase.finished) break;
      if (state.humanIds.contains(p.id) || current.endVotes.contains(p.id)) {
        continue;
      }
      final ApplyResult r = GameEngine.apply(
        current,
        VoteEndGame(commandId: _newId(), playerId: p.id),
      );
      if (r is Applied) current = r.state;
    }
    return current;
  }

  /// Lets every computer player whose turn it is act. A bot offers a list of
  /// commands, best first, ending with Pass; the first one the engine accepts
  /// is used, so a bot can never get the game stuck.
  GameState _runBots(GameState game) {
    GameState current = game;
    int guard = 0;
    while (current.phase == GamePhase.trading && guard < 2000) {
      final String? id = current.currentPlayerId;
      if (id == null || state.humanIds.contains(id)) break;
      final BotPersonality personality =
          _personalities[id] ?? botPersonalities.first;

      final List<Command> wishes = Bot.choose(
        view: viewFor(current, id),
        personality: personality,
        difficulty: _difficulty,
        random: _random,
        newCommandId: _newId,
      );

      GameState? next;
      for (final Command wish in wishes) {
        final ApplyResult result = GameEngine.apply(current, wish);
        if (result is Applied) {
          next = result.state;
          break;
        }
      }
      if (next == null) break;
      current = next;
      guard++;
    }
    return current;
  }

  // ------------------------------------------------------------ LAN: host

  /// Host: a command arrived from a player's phone. Returns a rejection
  /// message, or null if it was applied.
  String? handleRemoteCommand(String seatId, Command command) {
    if (state.mode != LocalMode.lanHost) return 'This phone is not hosting.';
    final GameState? game = state.game;
    if (game == null) return 'No game is running.';
    if (command.playerId != seatId) return 'That is not your seat.';
    if (!state.humanIds.contains(seatId)) return 'That seat is not a player.';

    final ApplyResult result = GameEngine.apply(game, command);
    if (result is Applied) {
      _accept(result.state);
      return null;
    }
    return (result as Rejected).message;
  }

  /// Host: a player's phone disconnected. A computer player takes the seat.
  void handleRemoteDisconnect(String seatId) {
    final GameState? game = state.game;
    if (state.mode != LocalMode.lanHost || game == null) return;
    if (!state.humanIds.contains(seatId)) return;

    _personalities[seatId] = botPersonalities[
        seatId.hashCode.abs() % botPersonalities.length];
    state = state.copyWith(
      humanIds: <String>{...state.humanIds}..remove(seatId),
    );
    _accept(game);
  }

  /// Host: a player who lost connection is back. They take the seat from the
  /// computer player and the game carries on with them.
  void handleRemoteReconnect(String seatId) {
    final GameState? game = state.game;
    if (state.mode != LocalMode.lanHost || game == null) return;
    if (state.humanIds.contains(seatId)) return;

    _botTimer?.cancel();
    state = state.copyWith(
      humanIds: <String>{...state.humanIds, seatId},
      clearThinking: true,
    );
    _afterAccept(newTurn: true);
  }

  // ---------------------------------------------------------- LAN: player

  /// Player phone: the host sent a new view of the game.
  void applyRemoteView(PlayerView view) {
    final bool keep = state.mode == LocalMode.lanClient;
    final GameState game = Codec.stateForViewer(view);
    final String key = _turnKeyOf(game);
    final bool sameTurn = keep && key == _turnKey;
    _turnKey = key;
    if (!sameTurn &&
        game.phase == GamePhase.trading &&
        game.currentPlayerId == view.playerId) {
      ref.read(feedbackProvider).play(Cue.turn);
    }
    state = GameUiState(
      game: game,
      mode: LocalMode.lanClient,
      humanIds: <String>{view.playerId},
      cardsVisible: keep ? state.cardsVisible : true,
      myId: view.playerId,
      turnStartedAt: game.phase != GamePhase.trading
          ? null
          : (sameTurn ? state.turnStartedAt : DateTime.now()),
    );
  }

  /// Shows a message on the game screen (for example a host rejection).
  void showMessage(String text) {
    state = state.copyWith(message: text);
  }

  /// Player phone: the connection to the host ended.
  void markDisconnected() {
    state = state.copyWith(disconnected: true);
  }

  /// Applies a command. Returns the rejection message, or null on success.
  String? _send(Command command) {
    final GameState? game = state.game;
    if (game == null) return 'No game is running.';

    // A player's phone only asks; the host decides and sends the result.
    if (state.mode == LocalMode.lanClient) {
      if (state.disconnected) return 'Connection to the host was lost.';
      ref.read(lanLobbyProvider.notifier).sendCommand(command);
      ref.read(feedbackProvider).play(Cue.tap);
      return null;
    }

    final ApplyResult result = GameEngine.apply(game, command);
    if (result is Applied) {
      ref.read(feedbackProvider).play(Cue.tap);
      _accept(result.state);
      return null;
    }
    final String message = (result as Rejected).message;
    ref.read(feedbackProvider).play(Cue.warning);
    state = state.copyWith(message: message);
    return message;
  }

  // ---------------------------------------------------------------- actions

  /// The player who acts: the person holding this phone in a LAN game,
  /// otherwise whoever's turn it is.
  String? get _actor => state.myId ?? state.game?.currentPlayerId;

  String? buy(String companyId, int quantity) {
    final String? id = _actor;
    if (id == null) return 'Trading is closed.';
    return _send(BuyShares(
      commandId: _newId(),
      playerId: id,
      companyId: companyId,
      quantity: quantity,
    ));
  }

  String? sell(String companyId, int quantity) {
    final String? id = _actor;
    if (id == null) return 'Trading is closed.';
    return _send(SellShares(
      commandId: _newId(),
      playerId: id,
      companyId: companyId,
      quantity: quantity,
    ));
  }

  String? pass() {
    final String? id = _actor;
    if (id == null) return 'Trading is closed.';
    return _send(PassTurn(commandId: _newId(), playerId: id));
  }

  String? playAction(
    String cardId, {
    String? companyId,
    int? quantity,
    String? targetPlayerId,
    String? asPlayer,
  }) {
    final String? id = asPlayer ?? _actor;
    if (id == null) return 'Trading is closed.';
    return _send(PlayActionCard(
      commandId: _newId(),
      playerId: id,
      cardId: cardId,
      companyId: companyId,
      quantity: quantity,
      targetPlayerId: targetPlayerId,
    ));
  }

  String? repay(String loanId, Money amount) {
    final String? id = _actor;
    if (id == null) return 'Trading is closed.';
    return _send(RepayLoan(
      commandId: _newId(),
      playerId: id,
      loanId: loanId,
      amount: amount,
    ));
  }

  /// A Chairman cancels a negative card at the end of the round.
  String? cancelCard(String playerId, String companyId, String cardId) =>
      _send(CancelNegativeCard(
        commandId: _newId(),
        playerId: playerId,
        companyId: companyId,
        cardId: cardId,
      ));

  /// Votes to end the game (or takes the vote back). Computer players agree
  /// once every person has voted yes, so one person can end a Single Player
  /// game.
  String? voteEnd(String playerId, {bool inFavour = true}) => _send(
        VoteEndGame(
          commandId: _newId(),
          playerId: playerId,
          inFavour: inFavour,
        ),
      );

  /// The current player leaves. In Single Player and LAN games this quits the
  /// game on this phone (in a LAN game a computer player takes the seat).
  void leaveCurrent() {
    if (state.mode == LocalMode.singlePlayer || state.isNetwork) {
      abandonGame();
      return;
    }
    final String? id = state.game?.currentPlayerId;
    if (id == null) return;
    _send(LeaveGame(commandId: _newId(), playerId: id));
  }

  /// Round end: computer Chairmen choose automatically, then prices are
  /// calculated. Human Chairmen who have not chosen lose that chance.
  String? calculatePrices() {
    if (state.mode == LocalMode.lanClient) return 'Only the host can do this.';
    final GameState? initial = state.game;
    if (initial == null) return 'No game is running.';
    GameState game = initial;
    if (_hostsBots) game = _botRoundEndCards(game);

    for (final Company company in initial.companies) {
      final String? chairman = chairmanOf(game, company.id);
      if (chairman == null ||
          state.humanIds.contains(chairman) ||
          game.cancellations.containsKey(company.id)) {
        continue;
      }
      final CardEffect? worst =
          RoundResolver.greatestNegativeEffect(game, company.id);
      if (worst == null) continue;
      final ApplyResult r = GameEngine.apply(
        game,
        CancelNegativeCard(
          commandId: _newId(),
          playerId: chairman,
          companyId: company.id,
          cardId: worst.cardId,
        ),
      );
      if (r is Applied) game = r.state;
    }

    final ApplyResult result = RoundResolver.resolve(game);
    if (result is Applied) {
      _accept(result.state);
      return null;
    }
    return (result as Rejected).message;
  }

  /// Computer players play their round-end cards (fraud, filters, rewind,
  /// currency) before the prices are calculated.
  GameState _botRoundEndCards(GameState start) {
    GameState game = start;
    for (final Player p in start.activePlayers) {
      if (state.humanIds.contains(p.id)) continue;
      final List<Command> wishes = Bot.chooseRoundEnd(
        view: viewFor(game, p.id),
        personality: _personalities[p.id] ?? botPersonalities.first,
        difficulty: _difficulty,
        random: _random,
        newCommandId: _newId,
      );
      for (final Command wish in wishes) {
        final ApplyResult r = GameEngine.apply(game, wish);
        if (r is Applied) game = r.state;
      }
    }
    return game;
  }

  /// Leaves the round summary and starts the next round (or finishes the game
  /// if the round limit was reached).
  String? nextRound() {
    if (state.mode == LocalMode.lanClient) return 'Only the host can do this.';
    final GameState? game = state.game;
    if (game == null) return 'No game is running.';
    final ApplyResult result = GameEngine.startNextRound(game);
    if (result is Applied) {
      _accept(result.state);
      return null;
    }
    return (result as Rejected).message;
  }

  // --------------------------------------------------------------------- ui

  /// Pass & Play: the next player confirms they are holding the device.
  void confirmHandover() {
    state = state.copyWith(
      clearHandover: true,
      cardsVisible: false,
      turnStartedAt: DateTime.now(),
    );
    _startTurnTimer();
  }

  void toggleCards() {
    state = state.copyWith(cardsVisible: !state.cardsVisible);
  }

  void clearMessage() {
    state = state.copyWith(clearMessage: true);
  }
}

final NotifierProvider<GameController, GameUiState> gameControllerProvider =
    NotifierProvider<GameController, GameUiState>(GameController.new);
