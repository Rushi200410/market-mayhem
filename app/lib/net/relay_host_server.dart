import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'lan_host_server.dart';
import 'protocol.dart';

/// The relay said no (for example the room code is already taken).
class RelayException implements Exception {
  RelayException(this.message, {this.codeInUse = false});

  final String message;

  /// True when the chosen room code is already used, so another can be tried.
  final bool codeInUse;

  @override
  String toString() => message;
}

/// The host's side of an online room. It keeps ONE connection open to the
/// relay; the relay tells us when players come and go and carries their
/// messages in small envelopes. The game protocol inside is the same one the
/// LAN server uses.
class RelayHostServer extends HostServer {
  RelayHostServer({
    required this.onMessage,
    required this.onDisconnect,
    required this.onLost,
  });

  final void Function(HostConnection from, Map<String, dynamic> message)
      onMessage;
  final void Function(HostConnection connection) onDisconnect;

  /// Called once if the relay connection drops after the room was created.
  final void Function() onLost;

  WebSocket? _socket;
  final Map<String, HostConnection> _connections = <String, HostConnection>{};
  bool _closing = false;

  /// Opens the room. Completes when the relay confirms it, and throws a
  /// [RelayException] if it is refused or cannot be reached.
  Future<void> start(Uri url) async {
    final WebSocket socket;
    try {
      socket = await WebSocket.connect(url.toString())
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      throw RelayException(
          'Could not reach the relay. Check your internet and the relay '
          'address in Settings.');
    }
    socket.pingInterval = const Duration(seconds: 20);
    _socket = socket;

    final Completer<void> ready = Completer<void>();
    socket.listen(
      (dynamic data) {
        if (data is! String || data.length > maxMessageLength * 2) return;
        final Object? decoded = _tryDecode(data);
        if (decoded is! Map<String, dynamic>) return;
        _onEnvelope(decoded, ready);
      },
      onDone: () {
        if (!ready.isCompleted) {
          ready.completeError(RelayException('The relay closed the room.'));
        } else if (!_closing) {
          onLost();
        }
      },
      onError: (Object _) {
        if (!ready.isCompleted) {
          ready.completeError(RelayException('The relay connection failed.'));
        } else if (!_closing) {
          onLost();
        }
      },
      cancelOnError: true,
    );

    try {
      await ready.future.timeout(const Duration(seconds: 8));
    } on TimeoutException {
      await close();
      throw RelayException('The relay did not answer.');
    } catch (_) {
      await close();
      rethrow;
    }
  }

  static Object? _tryDecode(String data) {
    try {
      return jsonDecode(data);
    } catch (_) {
      return null;
    }
  }

  void _onEnvelope(Map<String, dynamic> m, Completer<void> ready) {
    switch (m['r']) {
      case 'hosted':
        if (!ready.isCompleted) ready.complete();
      case 'error':
        final Object? text = m['message'];
        final String message = text is String ? text : 'The relay refused.';
        if (!ready.isCompleted) {
          ready.completeError(RelayException(message,
              codeInUse: message.contains('already in use')));
        }
      case 'open':
        final Object? id = m['c'];
        if (id is String) _connectionFor(id);
      case 'close':
        final Object? id = m['c'];
        if (id is String) {
          final HostConnection? c = _connections.remove(id);
          if (c != null) onDisconnect(c);
        }
      case 'msg':
        final Object? id = m['c'];
        final Object? data = m['d'];
        if (id is! String || data is! String) return;
        if (data.length > maxMessageLength) {
          _connections[id]?.closeNow();
          return;
        }
        final Object? decoded = _tryDecode(data);
        if (decoded is Map<String, dynamic>) {
          onMessage(_connectionFor(id), decoded);
        }
    }
  }

  HostConnection _connectionFor(String id) {
    return _connections.putIfAbsent(id, () {
      late final HostConnection connection;
      connection = HostConnection(
        id,
        (String text) => _sendEnvelope(
            <String, dynamic>{'r': 'msg', 'c': id, 'd': text}),
        () {
          // Ask the relay to disconnect this player, and forget them here.
          _sendEnvelope(<String, dynamic>{'r': 'kick', 'c': id});
          if (_connections.remove(id) != null) onDisconnect(connection);
        },
      );
      return connection;
    });
  }

  void _sendEnvelope(Map<String, dynamic> envelope) {
    try {
      _socket?.add(jsonEncode(envelope));
    } catch (_) {}
  }

  @override
  Future<void> close() async {
    _closing = true;
    _connections.clear();
    final WebSocket? socket = _socket;
    _socket = null;
    try {
      await socket?.close();
    } catch (_) {}
  }
}
