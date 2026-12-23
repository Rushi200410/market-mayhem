/// Message names used between the host phone and the players' phones.
/// Every message is one JSON object with a "t" (type) field.
class Msg {
  Msg._();

  /// The game version. A phone with a different version is refused.
  static const int version = 1;

  // Player -> host
  static const String join = 'join'; // {code, name, avatar, v, token?}
  static const String command = 'cmd'; // {command: {...}}
  static const String react = 'react'; // player->host {e}; host->all {p, e}

  // Host -> player
  static const String welcome = 'welcome'; // {playerId, room, token}
  static const String lobby = 'lobby'; // {seats: [...]}
  static const String view = 'view'; // {view: {...}}
  static const String reject = 'reject'; // {message}
  static const String error = 'error'; // {message}: the connection will close
}

/// Largest message the host accepts, in characters.
const int maxMessageLength = 64 * 1024;

/// Most seats (people plus computer players) in a LAN game.
const int maxSeats = 8;

/// The port the host tries first. If it is busy a free one is used instead.
const int defaultGamePort = 45455;

/// The UDP port used to announce and find games on the same network.
const int discoveryPort = 45454;
