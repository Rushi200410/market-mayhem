import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mm_engine/mm_engine.dart';

import '../features/profile/profile_provider.dart';
import '../game/game_controller.dart';
import 'lan_client_socket.dart';
import 'lan_discovery.dart';
import 'lan_host_server.dart';
import 'net_utils.dart';
import 'protocol.dart';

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
  LanHostServer? _server;
  LanClientSocket? _client;
  final LanDiscovery _discovery = LanDiscovery();

  final Map<int, String> _connToSeat = <int, String>{};
  final Map<String, HostConnection> _seatToConn = <String, HostConnection>{};
  int _nextSeat = 2;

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
    final LanHostServer? server = _server;
    if (server == null) return;
    for (final MapEntry<String, HostConnection> e in _seatToConn.entries) {
      server.send(e.value, <String, dynamic>{
        't': Msg.view,
        'view': Codec.viewToJson(viewFor(game, e.key)),
      });
    }
  }

  void _broadcastLobby() {
    final LanHostServer? server = _server;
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
    final LanHostServer? server = _server;
    if (server == null) return;

    switch (message['t']) {
      case Msg.join:
        _onJoin(server, from, message);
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
      LanHostServer server, HostConnection from, Map<String, dynamic> m) {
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
      server.refuse(from, 'The game has already started.');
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
    server.send(from, <String, dynamic>{
      't': Msg.welcome,
      'playerId': seatId,
      'room': state.room,
    });
    _broadcastLobby();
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

    await _client?.close();
    _client = null;
    state = state.copyWith(
      role: LanRole.client,
      connecting: true,
      joined: false,
      started: false,
      clearStatus: true,
      seats: const <LobbySeat>[],
    );

    try {
      final LanClientSocket socket =
          await LanClientSocket.connect(target.host, target.port);
      _client = socket;
      socket.listen(onMessage: _onClientMessage, onClosed: _onClientClosed);
      final PlayerProfile profile = ref.read(profileProvider);
      socket.send(<String, dynamic>{
        't': Msg.join,
        'v': Msg.version,
        'code': code.trim(),
        'name': profile.name,
        'avatar': profile.avatarIndex,
      });
      return null;
    } catch (_) {
      state = state.copyWith(connecting: false);
      return 'Could not reach the host. Check the address and that both '
          'phones are on the same Wi-Fi.';
    }
  }

  void _onClientMessage(Map<String, dynamic> m) {
    switch (m['t']) {
      case Msg.welcome:
        final Object? id = m['playerId'];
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

  // ---------------------------------------------------------------- common

  /// Closes everything and returns to the idle state.
  Future<void> leave() async {
    await _discovery.dispose();
    final LanHostServer? server = _server;
    final LanClientSocket? client = _client;
    _server = null;
    _client = null;
    _connToSeat.clear();
    _seatToConn.clear();
    await server?.close();
    await client?.close();
    state = const LanLobbyState();
  }
}

final NotifierProvider<LanLobbyController, LanLobbyState> lanLobbyProvider =
    NotifierProvider<LanLobbyController, LanLobbyState>(
        LanLobbyController.new);
