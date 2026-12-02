import 'dart:io';

/// The phone's own IPv4 addresses on Wi-Fi or hotspot, without loopback and
/// without link-local (169.254.x.x) addresses. Empty if there is no network.
Future<List<String>> localIpv4Addresses() async {
  try {
    final List<NetworkInterface> interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    final List<String> result = <String>[];
    for (final NetworkInterface i in interfaces) {
      for (final InternetAddress a in i.addresses) {
        if (!a.address.startsWith('169.254.')) result.add(a.address);
      }
    }
    return result;
  } catch (_) {
    return <String>[];
  }
}

/// Splits "192.168.1.5" or "192.168.1.5:45455" into host and port.
/// Returns null if the text is not a usable address.
({String host, int port})? parseAddress(String text, {required int defaultPort}) {
  final String cleaned = text.trim();
  if (cleaned.isEmpty) return null;
  final List<String> parts = cleaned.split(':');
  if (parts.length > 2) return null;
  final String host = parts[0].trim();
  if (host.isEmpty || host.contains(' ') || host.contains('/')) return null;
  int port = defaultPort;
  if (parts.length == 2) {
    final int? p = int.tryParse(parts[1].trim());
    if (p == null || p < 1 || p > 65535) return null;
    port = p;
  }
  return (host: host, port: port);
}

/// Letters and digits for online room codes. Look-alikes (0/O, 1/I) are left
/// out so codes are easy to read out loud.
const String roomCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// How long an online room code is.
const int onlineCodeLength = 6;

/// Builds the relay WebSocket address for a room, or null if [base] is not
/// usable. [base] may be "my-relay.workers.dev", "https://...", or "wss://...".
/// A plain http/ws address is allowed only so a relay can be tried locally.
Uri? relayRoomUri(String base, String code, {required bool host}) {
  String text = base.trim();
  if (text.isEmpty || text.contains(' ')) return null;
  if (!text.contains('://')) text = 'wss://$text';
  final Uri? parsed = Uri.tryParse(text);
  if (parsed == null || parsed.host.isEmpty) return null;
  final String scheme = switch (parsed.scheme) {
    'https' || 'wss' => 'wss',
    'http' || 'ws' => 'ws',
    _ => '',
  };
  if (scheme.isEmpty) return null;
  final String cleanCode = code.trim().toUpperCase();
  if (!RegExp(r'^[A-Z0-9]{4,12}$').hasMatch(cleanCode)) return null;
  return Uri(
    scheme: scheme,
    host: parsed.host,
    port: parsed.hasPort ? parsed.port : null,
    path: '/room/$cleanCode',
    queryParameters: <String, String>{'role': host ? 'host' : 'player'},
  );
}
