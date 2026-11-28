import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'protocol.dart';

/// One phone connected to the host.
class HostConnection {
  HostConnection(this.id, this.socket);

  final int id;
  final WebSocket socket;
}

/// A small WebSocket server that runs on the host's phone. It only moves
/// messages: all game rules stay in the engine.
class LanHostServer {
  LanHostServer({
    required this.onMessage,
    required this.onDisconnect,
  });

  final void Function(HostConnection from, Map<String, dynamic> message)
      onMessage;
  final void Function(HostConnection connection) onDisconnect;

  HttpServer? _server;
  final Map<int, HostConnection> _connections = <int, HostConnection>{};
  int _nextId = 1;

  /// The port actually in use, or null if the server is not running.
  int? get port => _server?.port;

  /// Starts listening. Tries [preferredPort] first, then any free port.
  Future<int> start({int preferredPort = defaultGamePort}) async {
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, preferredPort);
    } on SocketException {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    _server!.listen(_onRequest, onError: (Object _) {});
    return _server!.port;
  }

  Future<void> _onRequest(HttpRequest request) async {
    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      request.response
        ..statusCode = HttpStatus.notFound
        ..close();
      return;
    }
    try {
      final WebSocket socket = await WebSocketTransformer.upgrade(request);
      // Detects phones that disappeared (screen off, left the Wi-Fi).
      socket.pingInterval = const Duration(seconds: 5);
      final HostConnection connection = HostConnection(_nextId++, socket);
      _connections[connection.id] = connection;

      socket.listen(
        (dynamic data) {
          if (data is! String || data.length > maxMessageLength) {
            _drop(connection);
            return;
          }
          try {
            final Object? decoded = jsonDecode(data);
            if (decoded is Map<String, dynamic>) onMessage(connection, decoded);
          } catch (_) {
            // Malformed message: ignore it.
          }
        },
        onDone: () => _drop(connection, closeSocket: false),
        onError: (Object _) => _drop(connection),
        cancelOnError: true,
      );
    } catch (_) {
      // The upgrade failed; nothing to clean up.
    }
  }

  void _drop(HostConnection connection, {bool closeSocket = true}) {
    if (_connections.remove(connection.id) == null) return;
    if (closeSocket) {
      try {
        connection.socket.close();
      } catch (_) {}
    }
    onDisconnect(connection);
  }

  /// Sends one message. Errors on a dead connection are ignored (the
  /// disconnect callback will fire).
  void send(HostConnection to, Map<String, dynamic> message) {
    try {
      to.socket.add(jsonEncode(message));
    } catch (_) {}
  }

  /// Sends a final error message, then closes the connection.
  Future<void> refuse(HostConnection to, String message) async {
    send(to, <String, dynamic>{'t': Msg.error, 'message': message});
    await Future<void>.delayed(const Duration(milliseconds: 200));
    _drop(to);
  }

  Future<void> close() async {
    final List<HostConnection> all = _connections.values.toList();
    _connections.clear();
    for (final HostConnection c in all) {
      try {
        await c.socket.close();
      } catch (_) {}
    }
    await _server?.close(force: true);
    _server = null;
  }
}
