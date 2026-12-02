import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../features/profile/profile_provider.dart';
import '../net/lan_lobby.dart';
import 'companies_data.dart';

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

  /// Computer player id -> personality, and the chosen difficulty.
  final Map<String, BotPersonality> _personalities = <String, BotPersonality>{};
  BotDifficulty _difficulty = BotDifficulty.medium;
  Random _random = Random();

  @override
  GameUiState build() => const GameUiState();

  /// Command ids must be unique across every phone in a LAN game, so each
  /// seat uses its own prefix.
  String _newId() => '${state.myId ?? 'ui'}-${_seq++}';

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
    if (setup.companyCount < minCompanies) {
      return 'A game needs at least $minCompanies companies.';
    }

    _difficulty = setup.difficulty;
    _random = Random();

    final List<Company> companies = buildCompanies(setup.companyCount);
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
    state = const GameUiState();
    if (network) {
      ref.read(lanLobbyProvider.notifier).leave();
    }
  }

  // ---------------------------------------------------------------- helpers

  bool get _hostsBots =>
      state.mode == LocalMode.singlePlayer || state.mode == LocalMode.lanHost;

  /// Stores the new game state, lets computer players act, and decides
  /// whether the device must be handed to somebody. In a LAN game the new
  /// state is also sent to every player.
  void _accept(GameState next) {
    final GameState? before = state.game;
    final GameState game = _hostsBots ? _botVotes(_runBots(next)) : next;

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

    state = state.copyWith(
      game: game,
      handoverFor: handover,
      clearHandover: handover == null,
      cardsVisible: cardsVisible,
      clearMessage: true,
    );

    if (state.mode == LocalMode.lanHost) {
      ref.read(lanLobbyProvider.notifier).broadcastGame(game);
    }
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

  // ---------------------------------------------------------- LAN: player

  /// Player phone: the host sent a new view of the game.
  void applyRemoteView(PlayerView view) {
    final bool keep = state.mode == LocalMode.lanClient;
    state = GameUiState(
      game: Codec.stateForViewer(view),
      mode: LocalMode.lanClient,
      humanIds: <String>{view.playerId},
      cardsVisible: keep ? state.cardsVisible : true,
      myId: view.playerId,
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
      return null;
    }

    final ApplyResult result = GameEngine.apply(game, command);
    if (result is Applied) {
      _accept(result.state);
      return null;
    }
    final String message = (result as Rejected).message;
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
  }) {
    final String? id = _actor;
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
    state = state.copyWith(clearHandover: true, cardsVisible: false);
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
