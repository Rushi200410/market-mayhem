import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../features/profile/profile_provider.dart';
import '../features/settings/settings_provider.dart';
import '../game/game_controller.dart';
import '../game/reactions.dart';
import 'lan_client_socket.dart';
import 'lan_discovery.dart';
import 'lan_host_server.dart';
import 'net_utils.dart';
import 'protocol.dart';
import 'relay_host_server.dart';

enum LanRole { none, host, client }

/// One seat at the table: a person on some phone, or a computer player.
class LobbySeat {
  const LobbySeat({
    required this.id,
    required this.name,
    required this.avatarIndex,
    required this.isBot,
    this.connected = true,
  });

  final String id;
  final String name;
  final int avatarIndex;
  final bool isBot;
  final bool connected;

  LobbySeat copyWith({bool? isBot, bool? connected}) => LobbySeat(
        id: id,
        name: name,
        avatarIndex: avatarIndex,
        isBot: isBot ?? this.isBot,
        connected: connected ?? this.connected,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'avatar': avatarIndex,
        'bot': isBot,
        'connected': connected,
      };

  static LobbySeat? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final Object? id = raw['id'];
    final Object? name = raw['name'];
    final Object? avatar = raw['avatar'];
    final Object? bot = raw['bot'];
    final Object? connected = raw['connected'];
    if (id is! String || name is! String || avatar is! int) return null;
    return LobbySeat(
      id: id,
      name: name,
      avatarIndex: avatar,
      isBot: bot == true,
      connected: connected != false,
    );
  }
}

class LanLobbyState {
  const LanLobbyState({
    this.role = LanRole.none,
    this.online = false,
    this.seats = const <LobbySeat>[],
    this.room = '',
    this.addresses = const <String>[],
    this.port,
    this.mySeatId,
    this.connecting = false,
    this.joined = false,
    this.started = false,
    this.status,
    this.found = const <DiscoveredGame>[],
    this.listening = false,
  });

  final LanRole role;

  /// True when this room runs through the online relay instead of Wi-Fi.
  final bool online;
  final List<LobbySeat> seats;

  /// The 4-digit room code the host shows and players type in.
  final String room;

  /// Host only: this phone's addresses, to tell friends.
  final List<String> addresses;
  final int? port;

  /// Client only: the seat the host gave us.
  final String? mySeatId;

  final bool connecting;
  final bool joined;

  /// True once the host started the game (the first game view has arrived).
  final bool started;

  /// A message for the screen (an error or a hint), or null.
  final String? status;

  final List<DiscoveredGame> found;
  final bool listening;

  LanLobbyState copyWith({
    LanRole? role,
    bool? online,
    List<LobbySeat>? seats,
    String? room,
    List<String>? addresses,
    int? port,
    String? mySeatId,
    bool? connecting,
    bool? joined,
    bool? started,
    String? status,
    bool clearStatus = false,
    List<DiscoveredGame>? found,
    bool? listening,
  }) =>
      LanLobbyState(
        role: role ?? this.role,
        online: online ?? this.online,
        seats: seats ?? this.seats,
        room: room ?? this.room,
        addresses: addresses ?? this.addresses,
        port: port ?? this.port,
        mySeatId: mySeatId ?? this.mySeatId,
        connecting: connecting ?? this.connecting,
        joined: joined ?? this.joined,
        started: started ?? this.started,
        status: clearStatus ? null : (status ?? this.status),
        found: found ?? this.found,
        listening: listening ?? this.listening,
      );
}

/// Runs the LAN lobby for both roles: the host (a server on this phone) and
/// a player (a client of someone else's phone). During the game the same
/// object carries commands to the host and game views back to the players.
class LanLobbyController extends Notifier<LanLobbyState> {
  HostServer? _server;
  LanClientSocket? _client;
  final LanDiscovery _discovery = LanDiscovery();

  final Map<String, String> _connToSeat = <String, String>{};
  final Map<String, HostConnection> _seatToConn = <String, HostConnection>{};
  int _nextSeat = 2;

  /// Host: a secret per remote seat, so a player who lost connection can
  /// prove it is them and take the seat back.
  final Map<String, String> _seatTokens = <String, String>{};

  /// Player: what is needed to come back after a lost connection.
  String? _myToken;
  Uri? _lastUrl;
  String? _lastCode;

  @override
  LanLobbyState build() {
    ref.onDispose(() {
      _server?.close();
      _client?.close();
      _discovery.dispose();
    });
    return const LanLobbyState();
  }

  GameController get _game => ref.read(gameControllerProvider.notifier);

  // ------------------------------------------------------------------ host

  /// Starts a room on this phone. Returns an error message or null.
  Future<String?> startHosting() async {
    await leave();
    final PlayerProfile profile = ref.read(profileProvider);
    final String room = (1000 + Random.secure().nextInt(9000)).toString();

    final LanHostServer server = LanHostServer(
      onMessage: _onHostMessage,
      onDisconnect: _onHostDisconnect,
    );
    try {
      await server.start();
    } catch (_) {
      return 'Could not open a game on this phone. Is Wi-Fi or hotspot on?';
    }
    _server = server;
    _nextSeat = 2;
    _connToSeat.clear();
    _seatToConn.clear();
    _seatTokens.clear();

    state = LanLobbyState(
      role: LanRole.host,
      room: room,
      port: server.port,
      addresses: await localIpv4Addresses(),
      seats: <LobbySeat>[
        LobbySeat(
          id: 'p1',
          name: profile.name,
          avatarIndex: profile.avatarIndex,
          isBot: false,
        ),
      ],
    );
    await _discovery.announce(
      room: 'Room $room',
      port: server.port!,
      seats: () => state.seats.length,
    );
    return null;
  }

  /// Opens an online room through the relay. Returns an error or null.
  Future<String?> startOnlineHosting() async {
    await leave();
    final PlayerProfile profile = ref.read(profileProvider);
    final String base = ref.read(settingsProvider).relayUrl;
    if (relayRoomUri(base, 'ABCDEF', host: true) == null) {
      return base.trim().isEmpty
          ? 'Online rooms need a relay. Open Settings and enter your '
              'relay address.'
          : 'The relay address in Settings does not look right.';
    }

    RelayHostServer? server;
    String code = '';
    String lastError = 'Could not open an online room.';
    // A code that is already taken is rare; pick another and try again.
    for (int attempt = 0; attempt < 5; attempt++) {
      code = _newOnlineCode();
      final RelayHostServer candidate = RelayHostServer(
        onMessage: _onHostMessage,
        onDisconnect: _onHostDisconnect,
        onLost: _onRelayLost,
      );
      try {
        await candidate.start(relayRoomUri(base, code, host: true)!);
        server = candidate;
        break;
      } on RelayException catch (e) {
        lastError = e.message;
        if (!e.codeInUse) return lastError;
      }
    }
    if (server == null) return lastError;

    _server = server;
    _nextSeat = 2;
    _connToSeat.clear();
    _seatToConn.clear();
    _seatTokens.clear();
    state = LanLobbyState(
      role: LanRole.host,
      online: true,
      room: code,
      seats: <LobbySeat>[
        LobbySeat(
          id: 'p1',
          name: profile.name,
          avatarIndex: profile.avatarIndex,
          isBot: false,
        ),
      ],
    );
    return null;
  }

  static String _newOnlineCode() {
    final Random random = Random.secure();
    return String.fromCharCodes(<int>[
      for (int i = 0; i < onlineCodeLength; i++)
        roomCodeAlphabet.codeUnitAt(random.nextInt(roomCodeAlphabet.length)),
    ]);
  }

  /// The relay connection dropped. Remote players are cut off, so computer
  /// players take their seats and the host can finish the game.
  void _onRelayLost() {
    final List<String> ids = _connToSeat.keys.toList();
    _server = null;
    for (final String id in ids) {
      final String? seat = _connToSeat.remove(id);
      if (seat == null) continue;
      _seatToConn.remove(seat);
      if (!state.started) {
        state = state.copyWith(seats: <LobbySeat>[
          for (final LobbySeat s in state.seats)
            if (s.id != seat) s,
        ]);
      } else {
        state = state.copyWith(seats: <LobbySeat>[
          for (final LobbySeat s in state.seats)
            s.id == seat ? s.copyWith(connected: false, isBot: true) : s,
        ]);
        _game.handleRemoteDisconnect(seat);
      }
    }
    state = state.copyWith(
      status: 'Lost the connection to the relay. Online players were '
          'disconnected.',
    );
  }

  void addBot() {
    if (state.role != LanRole.host || state.started) return;
    if (state.seats.length >= maxSeats) return;
    final int bots = state.seats.where((LobbySeat s) => s.isBot).length;
    final BotPersonality p = botPersonalities[bots % botPersonalities.length];
    state = state.copyWith(seats: <LobbySeat>[
      ...state.seats,
      LobbySeat(
        id: 'p${_nextSeat++}',
        name: p.name,
        avatarIndex: (bots + 1) % Avatars.icons.length,
        isBot: true,
      ),
    ]);
    _broadcastLobby();
  }

  void removeBot(String seatId) {
    if (state.role != LanRole.host || state.started) return;
    state = state.copyWith(seats: <LobbySeat>[
      for (final LobbySeat s in state.seats)
        if (!(s.id == seatId && s.isBot)) s,
    ]);
    _broadcastLobby();
  }

  /// Starts the game for everyone in the room. Returns an error or null.
  String? startGame(GameSetup options) {
    if (state.role != LanRole.host || state.started) return 'Not hosting.';
    if (state.seats.length < 2) {
      return 'Add a friend or a computer player first.';
    }
    final String? error = _game.startHostedGame(options, state.seats);
    if (error != null) return error;
    _discovery.stopAnnouncing();
    state = state.copyWith(started: true);
    // startHostedGame broadcast the first views already.
    return null;
  }

  /// Sends each remote player their own view of the game.
  void broadcastGame(GameState game) {
    final HostServer? server = _server;
    if (server == null) return;
    for (final MapEntry<String, HostConnection> e in _seatToConn.entries) {
      server.send(e.value, <String, dynamic>{
        't': Msg.view,
        'view': Codec.viewToJson(viewFor(game, e.key)),
      });
    }
  }

  /// Host: shows a reaction here and sends it to every player.
  void _shareReaction(String seat, String emoji) {
    ref.read(reactionsProvider.notifier).show(seat, emoji);
    final HostServer? server = _server;
    if (server == null) return;
    final Map<String, dynamic> message = <String, dynamic>{
      't': Msg.react,
      'p': seat,
      'e': emoji,
    };
    for (final HostConnection c in _seatToConn.values) {
      server.send(c, message);
    }
  }

  /// This phone's player throws an emoji (host or player).
  void sendReaction(String emoji) {
    if (_server != null) {
      _shareReaction(state.mySeatId ?? 'p1', emoji);
    } else {
      _client?.send(<String, dynamic>{'t': Msg.react, 'e': emoji});
    }
  }

  void _broadcastLobby() {
    final HostServer? server = _server;
    if (server == null) return;
    final Map<String, dynamic> message = <String, dynamic>{
      't': Msg.lobby,
      'room': state.room,
      'seats': <Map<String, dynamic>>[
        for (final LobbySeat s in state.seats) s.toJson(),
      ],
    };
    for (final HostConnection c in _seatToConn.values) {
      server.send(c, message);
    }
  }

  void _onHostMessage(HostConnection from, Map<String, dynamic> message) {
    final HostServer? server = _server;
    if (server == null) return;

    switch (message['t']) {
      case Msg.join:
        _onJoin(server, from, message);
      case Msg.react:
        final String? who = _connToSeat[from.id];
        final Object? e = message['e'];
        if (who == null || e is! String) return;
        _shareReaction(who, e);
      case Msg.command:
        final String? seat = _connToSeat[from.id];
        if (seat == null) return;
        try {
          final Command command = Codec.commandFromJson(message['command']);
          final String? error = _game.handleRemoteCommand(seat, command);
          if (error != null) {
            server.send(from, <String, dynamic>{
              't': Msg.reject,
              'message': error,
            });
          }
        } on FormatException {
          // A malformed command is ignored.
        }
      default:
        break;
    }
  }

  void _onJoin(
      HostServer server, HostConnection from, Map<String, dynamic> m) {
    if (_connToSeat.containsKey(from.id)) return;
    if (m['v'] != Msg.version) {
      server.refuse(from, 'Different game version. Update the app.');
      return;
    }
    if (m['code'] != state.room) {
      server.refuse(from, 'Wrong room code.');
      return;
    }
    if (state.started) {
      _onRejoin(server, from, m);
      return;
    }
    if (state.seats.length >= maxSeats) {
      server.refuse(from, 'The room is full.');
      return;
    }

    final Object? rawName = m['name'];
    String name = rawName is String ? rawName.trim() : '';
    if (name.isEmpty) name = 'Player';
    if (name.length > 16) name = name.substring(0, 16);
    final Object? rawAvatar = m['avatar'];
    final int avatar = rawAvatar is int ? rawAvatar.abs() % Avatars.icons.length : 0;

    final String seatId = 'p${_nextSeat++}';
    _connToSeat[from.id] = seatId;
    _seatToConn[seatId] = from;
    state = state.copyWith(seats: <LobbySeat>[
      ...state.seats,
      LobbySeat(id: seatId, name: name, avatarIndex: avatar, isBot: false),
    ]);
    final String token = _newToken();
    _seatTokens[seatId] = token;
    server.send(from, <String, dynamic>{
      't': Msg.welcome,
      'playerId': seatId,
      'room': state.room,
      'token': token,
    });
    _broadcastLobby();
  }

  static String _newToken() {
    final Random random = Random.secure();
    return <String>[
      for (int i = 0; i < 4; i++)
        random.nextInt(1 << 16).toRadixString(16).padLeft(4, '0'),
    ].join();
  }

  /// A phone that already played in this game asks for its seat back.
  void _onRejoin(
      HostServer server, HostConnection from, Map<String, dynamic> m) {
    final Object? token = m['token'];
    String? seatId;
    if (token is String && token.isNotEmpty) {
      for (final MapEntry<String, String> e in _seatTokens.entries) {
        if (e.value == token) seatId = e.key;
      }
    }
    if (seatId == null) {
      server.refuse(from, 'The game has already started.');
      return;
    }

    // The old connection may not have been noticed as dead yet. Drop it
    // first; that hands the seat to a computer player for a moment.
    final HostConnection? old = _seatToConn[seatId];
    if (old != null) old.closeNow();

    _connToSeat[from.id] = seatId;
    _seatToConn[seatId] = from;
    state = state.copyWith(seats: <LobbySeat>[
      for (final LobbySeat s in state.seats)
        s.id == seatId ? s.copyWith(connected: true, isBot: false) : s,
    ]);
    server.send(from, <String, dynamic>{
      't': Msg.welcome,
      'playerId': seatId,
      'room': state.room,
      'token': token,
    });
    _game.handleRemoteReconnect(seatId);
    _broadcastLobby();
    final GameState? game = ref.read(gameControllerProvider).game;
    if (game != null) broadcastGame(game);
  }

  void _onHostDisconnect(HostConnection connection) {
    final String? seat = _connToSeat.remove(connection.id);
    if (seat == null) return;
    _seatToConn.remove(seat);

    if (!state.started) {
      state = state.copyWith(seats: <LobbySeat>[
        for (final LobbySeat s in state.seats)
          if (s.id != seat) s,
      ]);
      _broadcastLobby();
    } else {
      // A computer player takes over the seat so the game can go on.
      state = state.copyWith(seats: <LobbySeat>[
        for (final LobbySeat s in state.seats)
          s.id == seat ? s.copyWith(connected: false, isBot: true) : s,
      ]);
      _game.handleRemoteDisconnect(seat);
    }
  }

  // ---------------------------------------------------------------- client

  /// Starts listening for games on the network.
  Future<void> startDiscovery() async {
    state = state.copyWith(found: const <DiscoveredGame>[]);
    final bool ok = await _discovery.listen((DiscoveredGame g) {
      final List<DiscoveredGame> list = <DiscoveredGame>[
        for (final DiscoveredGame f in state.found)
          if (!(f.address == g.address && f.port == g.port)) f,
        g,
      ];
      state = state.copyWith(found: list);
    });
    state = state.copyWith(listening: ok);
  }

  Future<void> stopDiscovery() async {
    await _discovery.stopListening();
    state = state.copyWith(listening: false);
  }

  /// Connects to a host. Returns an error message or null; the host's
  /// answer (welcome or refusal) arrives afterwards through [state].
  Future<String?> join({
    required String address,
    required String code,
  }) async {
    final ({String host, int port})? target =
        parseAddress(address, defaultPort: defaultGamePort);
    if (target == null) return 'That address does not look right.';
    if (code.trim().length != 4) return 'The room code has 4 digits.';

    return _connectClient(
      Uri(scheme: 'ws', host: target.host, port: target.port, path: '/'),
      code.trim(),
      online: false,
      failMessage: 'Could not reach the host. Check the address and that '
          'both phones are on the same Wi-Fi.',
    );
  }

  /// Joins an online room by code through the relay. Returns an error or
  /// null; the host's answer arrives afterwards through [state].
  Future<String?> joinOnline({required String code}) async {
    final String base = ref.read(settingsProvider).relayUrl;
    final String cleaned = code.trim().toUpperCase();
    if (relayRoomUri(base, 'ABCDEF', host: false) == null) {
      return base.trim().isEmpty
          ? 'Online rooms need a relay. Open Settings and enter your '
              'relay address.'
          : 'The relay address in Settings does not look right.';
    }
    if (cleaned.length != onlineCodeLength) {
      return 'The room code has $onlineCodeLength letters or digits.';
    }
    return _connectClient(
      relayRoomUri(base, cleaned, host: false)!,
      cleaned,
      online: true,
      failMessage: 'Could not reach the relay. Check your internet.',
    );
  }

  Future<String?> _connectClient(
    Uri url,
    String code, {
    required bool online,
    required String failMessage,
    bool rejoin = false,
  }) async {
    await _client?.close();
    _client = null;
    _lastUrl = url;
    _lastCode = code;
    if (!rejoin) _myToken = null;
    state = state.copyWith(
      role: LanRole.client,
      online: online,
      connecting: true,
      joined: false,
      started: rejoin ? state.started : false,
      clearStatus: true,
      seats: rejoin ? state.seats : const <LobbySeat>[],
    );

    try {
      final LanClientSocket socket = await LanClientSocket.connectUrl(url);
      _client = socket;
      socket.listen(
        onMessage: (Map<String, dynamic> m) {
          if (identical(_client, socket)) _onClientMessage(m);
        },
        // A late "closed" from an old connection must not hurt the new one.
        onClosed: () {
          if (identical(_client, socket)) _onClientClosed();
        },
      );
      final PlayerProfile profile = ref.read(profileProvider);
      socket.send(<String, dynamic>{
        't': Msg.join,
        'v': Msg.version,
        'code': code,
        'name': profile.name,
        'avatar': profile.avatarIndex,
        if (rejoin && _myToken != null) 'token': _myToken,
      });
      return null;
    } catch (_) {
      state = state.copyWith(connecting: false);
      return failMessage;
    }
  }

  /// Player: the connection was lost during a game. Asks the host for the
  /// same seat back. Returns an error message or null; the result arrives
  /// through the game views.
  Future<String?> rejoin() async {
    final Uri? url = _lastUrl;
    final String? code = _lastCode;
    if (url == null || code == null || _myToken == null) {
      return 'There is nothing to reconnect to.';
    }
    return _connectClient(
      url,
      code,
      online: state.online,
      rejoin: true,
      failMessage: 'Could not reach the host. Check your connection and '
          'try again.',
    );
  }

  void _onClientMessage(Map<String, dynamic> m) {
    switch (m['t']) {
      case Msg.welcome:
        final Object? id = m['playerId'];
        if (m['token'] is String) _myToken = m['token'] as String;
        if (id is String) {
          state = state.copyWith(
            connecting: false,
            joined: true,
            mySeatId: id,
            room: m['room'] is String ? m['room'] as String : state.room,
          );
        }
      case Msg.lobby:
        final Object? list = m['seats'];
        if (list is List<dynamic>) {
          final List<LobbySeat> seats = <LobbySeat>[
            for (final Object? raw in list)
              if (LobbySeat.fromJson(raw) != null) LobbySeat.fromJson(raw)!,
          ];
          state = state.copyWith(seats: seats);
        }
      case Msg.view:
        try {
          final PlayerView view = Codec.viewFromJson(m['view']);
          _game.applyRemoteView(view);
          if (!state.started) state = state.copyWith(started: true);
        } catch (_) {
          // A bad view is ignored; the next one will replace it.
        }
      case Msg.react:
        final Object? who = m['p'];
        final Object? e = m['e'];
        if (who is String && e is String) {
          ref.read(reactionsProvider.notifier).show(who, e);
        }
      case Msg.reject:
        final Object? text = m['message'];
        if (text is String) _game.showMessage(text);
      case Msg.error:
        final Object? text = m['message'];
        state = state.copyWith(
          connecting: false,
          status: text is String ? text : 'The host refused the connection.',
        );
      default:
        break;
    }
  }

  void _onClientClosed() {
    _client = null;
    if (state.started) {
      _game.markDisconnected();
    }
    state = state.copyWith(
      connecting: false,
      joined: false,
      status: state.status ?? 'Disconnected from the host.',
    );
  }

  /// Sends a command to the host (player side).
  void sendCommand(Command command) {
    _client?.send(<String, dynamic>{
      't': Msg.command,
      'command': Codec.commandToJson(command),
    });
  }

  /// Cuts this phone's connection without leaving the game, like a dropped
  /// Wi-Fi signal would. For tests.
  @visibleForTesting
  Future<void> simulateDrop() async {
    final LanClientSocket? client = _client;
    await client?.close();
  }

  // ---------------------------------------------------------------- common

  /// Closes everything and returns to the idle state.
  Future<void> leave() async {
    await _discovery.dispose();
    final HostServer? server = _server;
    final LanClientSocket? client = _client;
    _server = null;
    _client = null;
    _connToSeat.clear();
    _seatToConn.clear();
    _seatTokens.clear();
    _myToken = null;
    _lastUrl = null;
    _lastCode = null;
    await server?.close();
    await client?.close();
    state = const LanLobbyState();
  }
}

final NotifierProvider<LanLobbyController, LanLobbyState> lanLobbyProvider =
    NotifierProvider<LanLobbyController, LanLobbyState>(
        LanLobbyController.new);
