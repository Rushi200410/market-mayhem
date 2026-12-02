import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'protocol.dart';

/// One phone connected to the host, whether directly (LAN) or through the
/// online relay. The host only needs to send text to it and to disconnect it.
class HostConnection {
  HostConnection(this.id, this.sendText, this.closeNow);

  final String id;
  final void Function(String text) sendText;
  final void Function() closeNow;
}

/// What the lobby needs from a host-side transport. The LAN server and the
/// online relay both provide it, so the lobby does not care which is used.
abstract class HostServer {
  /// Sends one message. Errors on a dead connection are ignored (the
  /// disconnect callback will fire).
  void send(HostConnection to, Map<String, dynamic> message) {
    try {
      to.sendText(jsonEncode(message));
    } catch (_) {}
  }

  /// Sends a final error message, then disconnects.
  Future<void> refuse(HostConnection to, String message) async {
    send(to, <String, dynamic>{'t': Msg.error, 'message': message});
    await Future<void>.delayed(const Duration(milliseconds: 200));
    to.closeNow();
  }

  Future<void> close();
}

/// A small WebSocket server that runs on the host's phone. It only moves
/// messages: all game rules stay in the engine.
class LanHostServer extends HostServer {
  LanHostServer({
    required this.onMessage,
    required this.onDisconnect,
  });

  final void Function(HostConnection from, Map<String, dynamic> message)
      onMessage;
  final void Function(HostConnection connection) onDisconnect;

  HttpServer? _server;
  final Map<String, HostConnection> _connections = <String, HostConnection>{};
  final Map<String, WebSocket> _sockets = <String, WebSocket>{};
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
      final String id = 'c${_nextId++}';
      late final HostConnection connection;
      connection = HostConnection(
        id,
        (String text) => socket.add(text),
        () => _drop(connection),
      );
      _connections[id] = connection;
      _sockets[id] = socket;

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
    final WebSocket? socket = _sockets.remove(connection.id);
    if (closeSocket) {
      try {
        socket?.close();
      } catch (_) {}
    }
    onDisconnect(connection);
  }

  @override
  Future<void> close() async {
    final List<WebSocket> all = _sockets.values.toList();
    _connections.clear();
    _sockets.clear();
    for (final WebSocket s in all) {
      try {
        await s.close();
      } catch (_) {}
    }
    await _server?.close(force: true);
    _server = null;
  }
}
