import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market_mayhem/features/profile/profile_provider.dart';
import 'package:market_mayhem/features/settings/settings_provider.dart';
import 'package:market_mayhem/game/game_controller.dart';
import 'package:market_mayhem/net/lan_lobby.dart';
import 'package:market_mayhem/net/net_utils.dart';
import 'package:market_mayhem/net/protocol.dart';
import 'package:mm_engine/mm_engine.dart';

Future<void> waitFor(bool Function() condition, {int millis = 4000}) async {
  final DateTime end = DateTime.now().add(Duration(milliseconds: millis));
  while (!condition()) {
    if (DateTime.now().isAfter(end)) fail('Timed out waiting for a condition.');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// A stand-in for the Cloudflare relay with the same wire format (see
/// relay/src/index.js), so the app's online code can be tested for real.
class FakeRelay {
  late HttpServer _server;
  final Map<String, WebSocket> _hosts = <String, WebSocket>{};
  final Map<String, Map<String, WebSocket>> _players =
      <String, Map<String, WebSocket>>{};
  int _next = 1;

  String get url => 'http://127.0.0.1:${_server.port}';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_onRequest);
  }

  Future<void> close() async {
    for (final WebSocket s in <WebSocket>[
      ..._hosts.values,
      for (final Map<String, WebSocket> m in _players.values) ...m.values,
    ]) {
      await s.close();
    }
    await _server.close(force: true);
  }

  /// Simulates the relay dropping the host's connection.
  Future<void> dropHosts() async {
    for (final WebSocket s in _hosts.values.toList()) {
      await s.close();
    }
  }

  Future<void> _onRequest(HttpRequest request) async {
    final RegExpMatch? m =
        RegExp(r'^/room/([A-Za-z0-9]+)$').firstMatch(request.uri.path);
    if (m == null || !WebSocketTransformer.isUpgradeRequest(request)) {
      request.response
        ..statusCode = 404
        ..close();
      return;
    }
    final String code = m.group(1)!.toUpperCase();
    final bool isHost = request.uri.queryParameters['role'] == 'host';
    final WebSocket ws = await WebSocketTransformer.upgrade(request);

    void refuse(String key, String message) {
      ws.add(jsonEncode(<String, dynamic>{key: 'error', 'message': message}));
      ws.close();
    }

    if (isHost) {
      if (_hosts.containsKey(code)) {
        refuse('r', 'That room code is already in use.');
        return;
      }
      _hosts[code] = ws;
      _players[code] = <String, WebSocket>{};
      ws.add(jsonEncode(<String, dynamic>{'r': 'hosted'}));
      ws.listen((dynamic data) {
        final Map<String, dynamic> e =
            jsonDecode(data as String) as Map<String, dynamic>;
        final WebSocket? target = _players[code]![e['c']];
        if (target == null) return;
        if (e['r'] == 'msg') target.add(e['d'] as String);
        if (e['r'] == 'kick') target.close();
      }, onDone: () {
        _hosts.remove(code);
        for (final WebSocket p in (_players.remove(code) ?? {}).values) {
          p.close();
        }
      });
    } else {
      final WebSocket? host = _hosts[code];
      if (host == null) {
        refuse('t', 'No game found with that code.');
        return;
      }
      final String id = 'x${_next++}';
      _players[code]![id] = ws;
      host.add(jsonEncode(<String, dynamic>{'r': 'open', 'c': id}));
      ws.listen((dynamic data) {
        host.add(jsonEncode(
            <String, dynamic>{'r': 'msg', 'c': id, 'd': data as String}));
      }, onDone: () {
        _players[code]?.remove(id);
        if (_hosts[code] == host) {
          host.add(jsonEncode(<String, dynamic>{'r': 'close', 'c': id}));
        }
      });
    }
  }
}

ProviderContainer _phone(String name, String relayUrl) {
  final ProviderContainer c = ProviderContainer();
  c.read(profileProvider.notifier).update(name: name, avatarIndex: 0);
  c.read(settingsProvider.notifier).setBotSpeed(BotSpeed.instant);
  c.read(settingsProvider.notifier).setRelayUrl(relayUrl);
  addTearDown(() async {
    await c.read(lanLobbyProvider.notifier).leave();
    c.dispose();
  });
  return c;
}

LanLobbyController _lobby(ProviderContainer c) =>
    c.read(lanLobbyProvider.notifier);
GameController _game(ProviderContainer c) =>
    c.read(gameControllerProvider.notifier);
LanLobbyState _lobbyState(ProviderContainer c) => c.read(lanLobbyProvider);
GameUiState _ui(ProviderContainer c) => c.read(gameControllerProvider);

void main() {
  group('relayRoomUri', () {
    test('turns a plain host name into a secure WebSocket address', () {
      final Uri? u = relayRoomUri('my-relay.workers.dev', 'abc234', host: true);
      expect(u.toString(),
          'wss://my-relay.workers.dev/room/ABC234?role=host');
    });

    test('maps https to wss and keeps ports for local tests', () {
      expect(relayRoomUri('https://a.dev/', 'ABCD', host: false).toString(),
          'wss://a.dev/room/ABCD?role=player');
      expect(relayRoomUri('http://127.0.0.1:8787', 'ABCD', host: true).toString(),
          'ws://127.0.0.1:8787/room/ABCD?role=host');
    });

    test('rejects an empty address or a bad code', () {
      expect(relayRoomUri('', 'ABCD', host: true), isNull);
      expect(relayRoomUri('a b', 'ABCD', host: true), isNull);
      expect(relayRoomUri('ftp://x.dev', 'ABCD', host: true), isNull);
      expect(relayRoomUri('a.dev', 'AB', host: true), isNull);
      expect(relayRoomUri('a.dev', 'AB/../', host: true), isNull);
    });
  });

  group('online game through a relay', () {
    late FakeRelay relay;

    setUp(() async {
      relay = FakeRelay();
      await relay.start();
    });

    tearDown(() => relay.close());

    test('hosting without a relay address explains what to do', () async {
      final ProviderContainer host = _phone('Host', '');
      final String? error = await _lobby(host).startOnlineHosting();
      expect(error, contains('Settings'));
    });

    test('an unreachable relay gives a friendly error', () async {
      final ProviderContainer host = _phone('Host', 'http://127.0.0.1:1');
      final String? error = await _lobby(host).startOnlineHosting();
      expect(error, contains('relay'));
    });

    test('a friend joins by code, the game starts, and moves reach the host',
        () async {
      final ProviderContainer host = _phone('Host', relay.url);
      final ProviderContainer friend = _phone('Friend', relay.url);

      expect(await _lobby(host).startOnlineHosting(), isNull);
      final LanLobbyState hosted = _lobbyState(host);
      expect(hosted.online, isTrue);
      expect(hosted.room.length, onlineCodeLength);

      // Typing the code in lower case works too.
      expect(await _lobby(friend).joinOnline(code: hosted.room.toLowerCase()),
          isNull);
      await waitFor(() => _lobbyState(friend).joined);
      await waitFor(() => _lobbyState(host).seats.length == 2);
      expect(_lobbyState(friend).mySeatId, 'p2');

      expect(
        _lobby(host).startGame(const GameSetup(
          mode: LocalMode.lanHost,
          companyCount: 6,
          maxRounds: 1,
        )),
        isNull,
      );
      await waitFor(() => _ui(friend).game != null);
      expect(_ui(friend).game!.hands.keys, <String>['p2']);

      if (_ui(host).game!.currentPlayerId == 'p1') _game(host).pass();
      await waitFor(() => _ui(friend).game!.currentPlayerId == 'p2');
      expect(_game(friend).buy('co1', 1), isNull);
      await waitFor(
          () => _ui(host).game!.findPlayer('p2')!.holdings['co1'] == 1);
    });

    test('joining a room that does not exist shows the relay message',
        () async {
      final ProviderContainer friend = _phone('Friend', relay.url);
      await _lobby(friend).joinOnline(code: 'ZZZZZZ');
      await waitFor(() => _lobbyState(friend).status != null);
      expect(_lobbyState(friend).status, contains('No game found'));
      expect(_lobbyState(friend).joined, isFalse);
    });

    test('a player who leaves is replaced by a computer player', () async {
      final ProviderContainer host = _phone('Host', relay.url);
      final ProviderContainer friend = _phone('Friend', relay.url);
      await _lobby(host).startOnlineHosting();
      await _lobby(friend).joinOnline(code: _lobbyState(host).room);
      await waitFor(() => _lobbyState(host).seats.length == 2);
      expect(
        _lobby(host).startGame(const GameSetup(
            mode: LocalMode.lanHost, companyCount: 6)),
        isNull,
      );
      await waitFor(() => _ui(friend).game != null);

      await _lobby(friend).leave();
      await waitFor(() => !_ui(host).humanIds.contains('p2'));
      expect(_ui(host).humanIds, <String>{'p1'});
    });

    test('online: a dropped player reconnects through the relay', () async {
      final ProviderContainer host = _phone('Host', relay.url);
      final ProviderContainer friend = _phone('Friend', relay.url);
      await _lobby(host).startOnlineHosting();
      await _lobby(friend).joinOnline(code: _lobbyState(host).room);
      await waitFor(() => _lobbyState(host).seats.length == 2);
      _lobby(host).startGame(
          const GameSetup(mode: LocalMode.lanHost, companyCount: 6));
      await waitFor(() => _ui(friend).game != null);

      await _lobby(friend).simulateDrop();
      await waitFor(() => !_ui(host).humanIds.contains('p2'));

      expect(await _lobby(friend).rejoin(), isNull);
      await waitFor(() => _ui(host).humanIds.contains('p2'));
      await waitFor(() => !_ui(friend).disconnected);
      expect(_ui(friend).myId, 'p2');
    });

    test('if the relay drops the host, players become computer players',
        () async {
      final ProviderContainer host = _phone('Host', relay.url);
      final ProviderContainer friend = _phone('Friend', relay.url);
      await _lobby(host).startOnlineHosting();
      await _lobby(friend).joinOnline(code: _lobbyState(host).room);
      await waitFor(() => _lobbyState(host).seats.length == 2);
      _lobby(host).startGame(
          const GameSetup(mode: LocalMode.lanHost, companyCount: 6));
      await waitFor(() => _ui(friend).game != null);

      await relay.dropHosts();
      await waitFor(() => _lobbyState(host).status != null);
      expect(_lobbyState(host).status, contains('relay'));
      expect(_ui(host).humanIds, <String>{'p1'});
      // The host can keep playing alone against the computer.
      int guard = 0;
      while (_ui(host).game!.phase == GamePhase.trading && guard++ < 50) {
        _game(host).pass();
      }
      expect(_ui(host).game!.phase, GamePhase.roundEnd);
    });
  });
}
