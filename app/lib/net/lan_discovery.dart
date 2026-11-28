import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'net_utils.dart';
import 'protocol.dart';

/// A game found on the network.
class DiscoveredGame {
  const DiscoveredGame({
    required this.address,
    required this.port,
    required this.room,
    required this.seats,
  });

  final String address;
  final int port;
  final String room;
  final int seats;
}

/// Finds games on the same Wi-Fi or hotspot using UDP broadcast. It needs no
/// internet and no extra packages. Some networks and iPhones block broadcast;
/// typing the host's address always works as a fallback.
class LanDiscovery {
  Timer? _timer;
  RawDatagramSocket? _sender;
  RawDatagramSocket? _listener;

  // ----------------------------------------------------------------- host

  /// Announces a game every two seconds until [stopAnnouncing].
  Future<void> announce({
    required String room,
    required int port,
    required int Function() seats,
  }) async {
    await stopAnnouncing();
    try {
      final RawDatagramSocket socket =
          await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      _sender = socket;

      Future<void> send() async {
        final List<int> payload = utf8.encode(jsonEncode(<String, dynamic>{
          'app': 'market-mayhem',
          'v': Msg.version,
          'room': room,
          'port': port,
          'seats': seats(),
        }));
        final Set<String> targets = <String>{'255.255.255.255'};
        for (final String ip in await localIpv4Addresses()) {
          final List<String> p = ip.split('.');
          if (p.length == 4) targets.add('${p[0]}.${p[1]}.${p[2]}.255');
        }
        for (final String t in targets) {
          try {
            socket.send(payload, InternetAddress(t), discoveryPort);
          } catch (_) {}
        }
      }

      await send();
      _timer = Timer.periodic(const Duration(seconds: 2), (_) => send());
    } catch (_) {
      // Discovery is optional; the game still works with a typed address.
    }
  }

  Future<void> stopAnnouncing() async {
    _timer?.cancel();
    _timer = null;
    _sender?.close();
    _sender = null;
  }

  // --------------------------------------------------------------- player

  /// Starts listening. [onFound] is called each time a game is heard.
  /// Returns false if the phone does not allow listening.
  Future<bool> listen(void Function(DiscoveredGame game) onFound) async {
    await stopListening();
    try {
      final RawDatagramSocket socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      _listener = socket;
      socket.listen((RawSocketEvent event) {
        if (event != RawSocketEvent.read) return;
        final Datagram? d = socket.receive();
        if (d == null) return;
        try {
          final Object? decoded = jsonDecode(utf8.decode(d.data));
          if (decoded is! Map<String, dynamic>) return;
          if (decoded['app'] != 'market-mayhem' ||
              decoded['v'] != Msg.version) {
            return;
          }
          final Object? port = decoded['port'];
          final Object? room = decoded['room'];
          final Object? seats = decoded['seats'];
          if (port is! int || room is! String || seats is! int) return;
          onFound(DiscoveredGame(
            address: d.address.address,
            port: port,
            room: room,
            seats: seats,
          ));
        } catch (_) {}
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopListening() async {
    _listener?.close();
    _listener = null;
  }

  Future<void> dispose() async {
    await stopAnnouncing();
    await stopListening();
  }
}
