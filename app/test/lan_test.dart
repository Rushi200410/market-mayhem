import 'dart:async';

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

ProviderContainer _phone(String name) {
  final ProviderContainer c = ProviderContainer();
  c.read(profileProvider.notifier).update(name: name, avatarIndex: 0);
  c.read(settingsProvider.notifier).setBotSpeed(BotSpeed.instant);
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
  group('parseAddress', () {
    test('accepts an address with or without a port', () {
      expect(parseAddress('192.168.1.5', defaultPort: 45455),
          (host: '192.168.1.5', port: 45455));
      expect(parseAddress(' 10.0.0.2:5000 ', defaultPort: 45455),
          (host: '10.0.0.2', port: 5000));
    });

    test('rejects nonsense', () {
      expect(parseAddress('', defaultPort: 1), isNull);
      expect(parseAddress('a b', defaultPort: 1), isNull);
      expect(parseAddress('1.2.3.4:99999', defaultPort: 1), isNull);
      expect(parseAddress('1.2.3.4:x', defaultPort: 1), isNull);
      expect(parseAddress('a:1:2', defaultPort: 1), isNull);
    });
  });

  group('LAN game over localhost', () {
    test('a friend joins, the game starts, and moves reach the host', () async {
      final ProviderContainer host = _phone('Host');
      final ProviderContainer friend = _phone('Friend');

      expect(await _lobby(host).startHosting(), isNull);
      final LanLobbyState hosted = _lobbyState(host);
      expect(hosted.seats.length, 1);

      expect(
        await _lobby(friend).join(
          address: '127.0.0.1:${hosted.port}',
          code: hosted.room,
        ),
        isNull,
      );
      await waitFor(() => _lobbyState(friend).joined);
      await waitFor(() => _lobbyState(host).seats.length == 2);
      await waitFor(() => _lobbyState(friend).seats.length == 2);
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

      // The friend's phone mirrors the game and holds only its own cards.
      expect(_ui(friend).mode, LocalMode.lanClient);
      expect(_ui(friend).myId, 'p2');
      expect(_ui(friend).game!.hands.keys, <String>['p2']);
      expect(_ui(host).mode, LocalMode.lanHost);

      // Get to the friend's turn.
      if (_ui(host).game!.currentPlayerId == 'p1') {
        _game(host).pass();
      }
      await waitFor(() => _ui(friend).game!.currentPlayerId == 'p2');

      // The friend buys a share. The host applies it and both agree.
      expect(_game(friend).buy('co1', 1), isNull);
      await waitFor(
          () => _ui(host).game!.findPlayer('p2')!.holdings['co1'] == 1);
      await waitFor(
          () => _ui(friend).game!.findPlayer('p2')!.holdings['co1'] == 1);
    });

    test('a wrong room code is refused', () async {
      final ProviderContainer host = _phone('Host');
      final ProviderContainer friend = _phone('Friend');
      await _lobby(host).startHosting();

      await _lobby(friend).join(
        address: '127.0.0.1:${_lobbyState(host).port}',
        code: '0000' == _lobbyState(host).room ? '1111' : '0000',
      );
      await waitFor(() => _lobbyState(friend).status != null);
      expect(_lobbyState(friend).status, contains('code'));
      expect(_lobbyState(host).seats.length, 1);
    });

    test('a player who disconnects is replaced by a computer player', () async {
      final ProviderContainer host = _phone('Host');
      final ProviderContainer friend = _phone('Friend');
      await _lobby(host).startHosting();
      await _lobby(friend).join(
        address: '127.0.0.1:${_lobbyState(host).port}',
        code: _lobbyState(host).room,
      );
      await waitFor(() => _lobbyState(host).seats.length == 2);
      expect(
        _lobby(host).startGame(const GameSetup(
          mode: LocalMode.lanHost,
          companyCount: 6,
        )),
        isNull,
      );
      await waitFor(() => _ui(friend).game != null);

      await _lobby(friend).leave();
      await waitFor(() => !_ui(host).humanIds.contains('p2'));
      expect(_ui(host).humanIds, <String>{'p1'});

      // The game can still go on: the host passes until round end without
      // ever waiting for the missing player.
      int guard = 0;
      while (_ui(host).game!.phase == GamePhase.trading && guard++ < 50) {
        _game(host).pass();
      }
      expect(_ui(host).game!.phase, GamePhase.roundEnd);
    });

    test('a player who lost connection can take the seat back, a stranger '
        'cannot', () async {
      final ProviderContainer host = _phone('Host');
      final ProviderContainer friend = _phone('Friend');
      final ProviderContainer stranger = _phone('Stranger');
      await _lobby(host).startHosting();
      final String address = '127.0.0.1:${_lobbyState(host).port}';
      final String code = _lobbyState(host).room;
      await _lobby(friend).join(address: address, code: code);
      await waitFor(() => _lobbyState(host).seats.length == 2);
      expect(
        _lobby(host).startGame(
            const GameSetup(mode: LocalMode.lanHost, companyCount: 6)),
        isNull,
      );
      await waitFor(() => _ui(friend).game != null);

      await _lobby(friend).simulateDrop();
      await waitFor(() => !_ui(host).humanIds.contains('p2'));
      await waitFor(() => _ui(friend).disconnected);

      // Someone who was never in the game cannot take the seat.
      await _lobby(stranger).join(address: address, code: code);
      await waitFor(() => _lobbyState(stranger).status != null);
      expect(_lobbyState(stranger).status, contains('already started'));
      expect(_ui(host).humanIds, <String>{'p1'});

      // The real player can.
      expect(await _lobby(friend).rejoin(), isNull);
      await waitFor(() => _ui(host).humanIds.contains('p2'));
      await waitFor(() => !_ui(friend).disconnected);
      expect(_ui(friend).myId, 'p2');
      expect(
        _lobbyState(host).seats.firstWhere((LobbySeat s) => s.id == 'p2').isBot,
        isFalse,
      );

      if (_ui(host).game!.currentPlayerId == 'p1') _game(host).pass();
      await waitFor(() => _ui(friend).game!.currentPlayerId == 'p2');
      expect(_game(friend).pass(), isNull);
    });

    test('rejoin without ever having joined explains itself', () async {
      final ProviderContainer friend = _phone('Friend');
      expect(await _lobby(friend).rejoin(), contains('nothing to reconnect'));
    });

    test('the room can hold at most $maxSeats seats', () async {
      final ProviderContainer host = _phone('Host');
      await _lobby(host).startHosting();
      for (int i = 0; i < 20; i++) {
        _lobby(host).addBot();
      }
      expect(_lobbyState(host).seats.length, maxSeats);
    });
  });
}
