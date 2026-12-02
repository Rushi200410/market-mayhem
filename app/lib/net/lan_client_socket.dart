import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'protocol.dart';

/// The player's side of the connection to the host.
class LanClientSocket {
  LanClientSocket._(this._socket);

  final WebSocket _socket;

  /// Connects to a host. Throws if the host cannot be reached in 6 seconds.
  static Future<LanClientSocket> connect(String host, int port) async {
    return connectUrl(Uri.parse('ws://$host:$port/'));
  }

  /// Connects to any WebSocket address (used for the online relay).
  static Future<LanClientSocket> connectUrl(Uri url) async {
    final WebSocket socket = await WebSocket.connect(url.toString())
        .timeout(const Duration(seconds: 8));
    socket.pingInterval = const Duration(seconds: 10);
    return LanClientSocket._(socket);
  }

  /// Starts listening. [onMessage] gets each decoded message, [onClosed]
  /// is called once when the connection ends for any reason.
  void listen({
    required void Function(Map<String, dynamic> message) onMessage,
    required void Function() onClosed,
  }) {
    bool closed = false;
    void finish() {
      if (closed) return;
      closed = true;
      onClosed();
    }

    _socket.listen(
      (dynamic data) {
        if (data is! String || data.length > maxMessageLength) return;
        try {
          final Object? decoded = jsonDecode(data);
          if (decoded is Map<String, dynamic>) onMessage(decoded);
        } catch (_) {
          // Ignore a malformed message.
        }
      },
      onDone: finish,
      onError: (Object _) => finish(),
      cancelOnError: true,
    );
  }

  void send(Map<String, dynamic> message) {
    try {
      _socket.add(jsonEncode(message));
    } catch (_) {}
  }

  Future<void> close() async {
    try {
      await _socket.close();
    } catch (_) {}
  }
}
