import 'cards.dart';
import 'company.dart';
import 'config.dart';
import 'final_results.dart';
import 'player.dart';
import 'round_summary.dart';
import 'trade_record.dart';

enum GamePhase {
  /// Players are taking their trading opportunities.
  trading,

  /// All opportunities are used; trading is frozen until the next round.
  /// Cards are revealed and the Chairman may cancel a negative card.
  roundEnd,

  /// The game is over.
  finished,
}

/// The complete state of a game. Immutable: the engine returns a new
/// GameState for every change.
///
/// This object holds private information ([hands], [deck], [seed]). It lives
/// only on the host. Everyone else (clients, AI) receives a `PlayerView`
/// built by `viewFor`, which hides it.
class GameState {
  GameState({
    required this.config,
    required List<Company> companies,
    required List<Player> players,
    required this.phase,
    required this.round,
    required this.opportunity,
    required List<String> turnOrder,
    required this.turnIndex,
    required this.starterId,
    required List<TradeRecord> trades,
    required Set<String> processedCommandIds,
    Map<String, List<GameCard>> hands = const <String, List<GameCard>>{},
    List<GameCard> deck = const <GameCard>[],
    List<GameCard> discard = const <GameCard>[],
    List<PendingAction> pendingActions = const <PendingAction>[],
    Map<String, String> cancellations = const <String, String>{},
    this.roundResolved = false,
    this.seed = 0,
    this.lastSummary,
    Set<String> endVotes = const <String>{},
    this.finalResults,
  })  : companies = List<Company>.unmodifiable(companies),
        endVotes = Set<String>.unmodifiable(endVotes),
        players = List<Player>.unmodifiable(players),
        turnOrder = List<String>.unmodifiable(turnOrder),
        trades = List<TradeRecord>.unmodifiable(trades),
        processedCommandIds = Set<String>.unmodifiable(processedCommandIds),
        hands = Map<String, List<GameCard>>.unmodifiable(
          <String, List<GameCard>>{
            for (final MapEntry<String, List<GameCard>> e in hands.entries)
              e.key: List<GameCard>.unmodifiable(e.value),
          },
        ),
        deck = List<GameCard>.unmodifiable(deck),
        discard = List<GameCard>.unmodifiable(discard),
        pendingActions = List<PendingAction>.unmodifiable(pendingActions),
        cancellations = Map<String, String>.unmodifiable(cancellations);

  final GameConfig config;
  final List<Company> companies;

  /// All players in seating order, including players who have left.
  final List<Player> players;

  final GamePhase phase;

  /// 1-based round number.
  final int round;

  /// 1-based trading opportunity within the round.
  final int opportunity;

  /// Active players in the order they act during each opportunity this round.
  final List<String> turnOrder;

  /// Position in [turnOrder] of the player whose turn it is.
  final int turnIndex;

  /// The player who acted first this round.
  final String starterId;

  final List<TradeRecord> trades;

  /// Ids of commands already applied, used to reject duplicates.
  final Set<String> processedCommandIds;

  /// PRIVATE: each player's cards (player id -> cards).
  final Map<String, List<GameCard>> hands;

  /// PRIVATE: undealt cards, top of the deck first.
  final List<GameCard> deck;

  /// Used cards (passive cards after reveal, played action cards). Public.
  final List<GameCard> discard;

  /// Played fraud / circuit-filter cards waiting for the round to end. Public.
  final List<PendingAction> pendingActions;

  /// Chairman choices this round: company id -> cancelled card id. Public.
  final Map<String, String> cancellations;

  /// True once this round's prices have been calculated.
  final bool roundResolved;

  /// PRIVATE: seed used by the host to reshuffle the discard pile.
  final int seed;

  /// The most recent round calculation, for the summary screen.
  final RoundSummary? lastSummary;

  /// Ids of players who currently vote to end the game. Public.
  final Set<String> endVotes;

  /// Set once the game is finished.
  final FinalResults? finalResults;

  /// Whose turn it is, or null when not in the trading phase.
  String? get currentPlayerId {
    if (phase != GamePhase.trading) return null;
    if (turnIndex < 0 || turnIndex >= turnOrder.length) return null;
    return turnOrder[turnIndex];
  }

  List<Player> get activePlayers =>
      players.where((Player p) => p.isActive).toList();

  Player? findPlayer(String id) {
    for (final Player p in players) {
      if (p.id == id) return p;
    }
    return null;
  }

  Company? findCompany(String id) {
    for (final Company c in companies) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Shares of a company currently owned by players.
  int sharesHeld(String companyId) {
    int total = 0;
    for (final Player p in players) {
      total += p.sharesOf(companyId);
    }
    return total;
  }

  /// Shares of a company still available to buy from the bank.
  int availableShares(String companyId) {
    final Company? company = findCompany(companyId);
    if (company == null) return 0;
    return company.totalShares - sharesHeld(companyId);
  }

  GameState copyWith({
    List<Company>? companies,
    List<Player>? players,
    GamePhase? phase,
    int? round,
    int? opportunity,
    List<String>? turnOrder,
    int? turnIndex,
    String? starterId,
    List<TradeRecord>? trades,
    Set<String>? processedCommandIds,
    Map<String, List<GameCard>>? hands,
    List<GameCard>? deck,
    List<GameCard>? discard,
    List<PendingAction>? pendingActions,
    Map<String, String>? cancellations,
    bool? roundResolved,
    int? seed,
    RoundSummary? lastSummary,
    Set<String>? endVotes,
    FinalResults? finalResults,
  }) =>
      GameState(
        config: config,
        companies: companies ?? this.companies,
        players: players ?? this.players,
        phase: phase ?? this.phase,
        round: round ?? this.round,
        opportunity: opportunity ?? this.opportunity,
        turnOrder: turnOrder ?? this.turnOrder,
        turnIndex: turnIndex ?? this.turnIndex,
        starterId: starterId ?? this.starterId,
        trades: trades ?? this.trades,
        processedCommandIds: processedCommandIds ?? this.processedCommandIds,
        hands: hands ?? this.hands,
        deck: deck ?? this.deck,
        discard: discard ?? this.discard,
        pendingActions: pendingActions ?? this.pendingActions,
        cancellations: cancellations ?? this.cancellations,
        roundResolved: roundResolved ?? this.roundResolved,
        seed: seed ?? this.seed,
        lastSummary: lastSummary ?? this.lastSummary,
        endVotes: endVotes ?? this.endVotes,
        finalResults: finalResults ?? this.finalResults,
      );

  /// Returns a copy with [updated] replacing the player with the same id.
  GameState withPlayer(Player updated) => copyWith(
        players: <Player>[
          for (final Player p in players) p.id == updated.id ? updated : p,
        ],
      );
}
