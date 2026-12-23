import 'dart:math';

import 'actions.dart';
import 'cards.dart';
import 'chairman.dart';
import 'commands.dart';
import 'company.dart';
import 'config.dart';
import 'dealing.dart';
import 'events.dart';
import 'final_results.dart';
import 'game_state.dart';
import 'loan.dart';
import 'money.dart';
import 'player.dart';
import 'round_resolver.dart';
import 'round_summary.dart';
import 'trade_record.dart';
import 'valuation.dart';

/// The rules of Market Mayhem. Every function is pure: the same state and
/// command always give the same result. The UI never changes state directly;
/// it sends a [Command] to [apply].
///
/// Randomness (shuffling and dealing) happens only in [newGame] and in
/// [startNextRound] on the host, driven by the seed stored in the state.
/// Clients never shuffle: they receive results.
class GameEngine {
  GameEngine._();

  static const int minPlayers = 2;
  static const int maxPlayers = 8;

  /// Creates a new game in round 1, opportunity 1, with the first seated
  /// player to act. The [deck] is shuffled with [seed] and dealt out
  /// (`config.cardsPerPlayer` each). Throws [ArgumentError] for a bad setup.
  static GameState newGame({
    required GameConfig config,
    required List<Company> companies,
    required List<PlayerSetup> players,
    List<GameCard> deck = const <GameCard>[],
    int seed = 0,
  }) {
    final List<String> problems = config.validate();
    if (problems.isNotEmpty) throw ArgumentError(problems.join(' '));

    if (players.length < minPlayers || players.length > maxPlayers) {
      throw ArgumentError('A game needs $minPlayers to $maxPlayers players.');
    }
    final Set<String> playerIds = <String>{};
    for (final PlayerSetup p in players) {
      if (p.name.trim().isEmpty) {
        throw ArgumentError('Player ${p.id} needs a name.');
      }
      if (!playerIds.add(p.id)) {
        throw ArgumentError('Duplicate player id ${p.id}.');
      }
    }

    if (companies.isEmpty) throw ArgumentError('A game needs a company.');
    final Set<String> companyIds = <String>{};
    for (final Company c in companies) {
      if (!companyIds.add(c.id)) {
        throw ArgumentError('Duplicate company id ${c.id}.');
      }
      if (c.totalShares <= 0) {
        throw ArgumentError('Company ${c.id} needs a positive share count.');
      }
      if (c.minPrice.isNegative || c.minPrice > c.maxPrice) {
        throw ArgumentError('Company ${c.id} has an invalid price range.');
      }
      if (c.initialPrice < c.minPrice || c.initialPrice > c.maxPrice) {
        throw ArgumentError('Company ${c.id} starts outside its price range.');
      }
    }

    final Set<String> cardIds = <String>{};
    for (final GameCard card in deck) {
      if (!cardIds.add(card.id)) {
        throw ArgumentError('Duplicate card id ${card.id}.');
      }
    }

    final List<Player> seated = <Player>[
      for (final PlayerSetup p in players)
        Player(
          id: p.id,
          name: p.name.trim(),
          avatarIndex: p.avatarIndex,
          cash: config.startingCash,
        ),
    ];
    final String starterId = seated.first.id;
    final List<GameCard> shuffled = List<GameCard>.of(deck)
      ..shuffle(Random(seed));

    final GameState initial = GameState(
      config: config,
      companies: companies,
      players: seated,
      phase: GamePhase.trading,
      round: 1,
      opportunity: 1,
      turnOrder: _buildTurnOrder(seated, starterId),
      turnIndex: 0,
      starterId: starterId,
      trades: const <TradeRecord>[],
      processedCommandIds: <String>{},
      deck: shuffled,
      seed: seed,
    );
    return Dealer.topUp(initial);
  }

  /// Validates and applies one command. Returns [Applied] with the new state,
  /// or [Rejected] with the reason (the state is then unchanged).
  static ApplyResult apply(GameState state, Command command) {
    if (state.processedCommandIds.contains(command.commandId)) {
      return const Rejected(
        RejectionCode.duplicateCommand,
        'This command was already processed.',
      );
    }
    final Player? player = state.findPlayer(command.playerId);
    if (player == null) {
      return const Rejected(RejectionCode.unknownPlayer, 'Unknown player.');
    }
    if (!player.isActive) {
      return const Rejected(
        RejectionCode.playerNotActive,
        'This player has left the game.',
      );
    }
    if (state.phase == GamePhase.finished) {
      return const Rejected(RejectionCode.wrongPhase, 'The game is over.');
    }

    switch (command) {
      case LeaveGame c:
        return _leave(state, player, c);
      case PassTurn c:
        final Rejected? notAllowed = _checkTurn(state, player);
        if (notAllowed != null) return notAllowed;
        return _finishTurn(
          state,
          TradeRecord(
            sequence: state.trades.length + 1,
            round: state.round,
            opportunity: state.opportunity,
            playerId: player.id,
            type: TradeType.pass,
          ),
          c.commandId,
          state.players,
        );
      case BuyShares c:
        return _buy(state, player, c);
      case SellShares c:
        return _sell(state, player, c);
      case PlayActionCard c:
        return _playAction(state, player, c);
      case CancelNegativeCard c:
        return _cancelNegative(state, player, c);
      case RepayLoan c:
        return _repay(state, player, c);
      case VoteEndGame c:
        return _voteEnd(state, player, c);
    }
  }

  /// Moves from the end of a round to the start of the next one. If the
  /// round's prices have not been calculated yet, they are calculated first
  /// (Chairmen who have not chosen a card to cancel lose that chance; call
  /// [RoundResolver.resolve] yourself first to control that). The starting
  /// player rotates to the next active seat and cards are dealt.
  static ApplyResult startNextRound(
    GameState state, {
    bool autoChairman = false,
  }) {
    if (state.phase != GamePhase.roundEnd) {
      return const Rejected(
        RejectionCode.wrongPhase,
        'The round is not finished yet.',
      );
    }

    GameState current = state;
    final List<GameEvent> events = <GameEvent>[];
    if (!current.roundResolved) {
      final ApplyResult resolved =
          RoundResolver.resolve(current, autoChairman: autoChairman);
      if (resolved is Applied) {
        current = resolved.state;
        events.addAll(resolved.events);
      } else {
        return resolved;
      }
    }

    final int? maxRounds = current.config.maxRounds;
    if (maxRounds != null && current.round >= maxRounds) {
      return Applied(
        _finish(current, 'Maximum rounds reached.', events),
        events,
      );
    }

    final String starterId =
        _nextStarterId(current.players, current.starterId);
    GameState next = current.copyWith(
      phase: GamePhase.trading,
      round: current.round + 1,
      opportunity: 1,
      turnOrder: _buildTurnOrder(current.players, starterId),
      turnIndex: 0,
      starterId: starterId,
      roundResolved: false,
    );
    next = Dealer.topUp(next);
    events.add(RoundStarted(round: next.round, starterId: starterId));
    return Applied(next, events);
  }

  // ---------------------------------------------------------------- trading

  static ApplyResult _buy(GameState state, Player player, BuyShares command) {
    final Rejected? notAllowed = _checkTurn(state, player);
    if (notAllowed != null) return notAllowed;

    final Company? company = state.findCompany(command.companyId);
    if (company == null) {
      return const Rejected(RejectionCode.unknownCompany, 'Unknown company.');
    }
    if (command.quantity <= 0) {
      return const Rejected(
        RejectionCode.invalidQuantity,
        'Quantity must be at least 1.',
      );
    }
    if (company.bankrupt || company.price.minor <= 0) {
      return const Rejected(
        RejectionCode.companyNotTradable,
        'This company cannot be traded at its current price.',
      );
    }
    if (command.quantity > state.availableShares(company.id)) {
      return const Rejected(
        RejectionCode.sharesUnavailable,
        'Not enough shares are available to buy.',
      );
    }
    final Money cost = company.price.times(command.quantity);
    if (player.cash < cost) {
      return const Rejected(
        RejectionCode.insufficientCash,
        'Not enough cash for this purchase.',
      );
    }

    final Player updated = player
        .copyWith(cash: player.cash - cost)
        .withShares(company.id, player.sharesOf(company.id) + command.quantity);
    final List<Player> players = <Player>[
      for (final Player p in state.players) p.id == updated.id ? updated : p,
    ];

    return _finishTurn(
      state,
      TradeRecord(
        sequence: state.trades.length + 1,
        round: state.round,
        opportunity: state.opportunity,
        playerId: player.id,
        type: TradeType.buy,
        companyId: company.id,
        quantity: command.quantity,
        unitPrice: company.price,
        total: cost,
      ),
      command.commandId,
      players,
    );
  }

  static ApplyResult _sell(
    GameState state,
    Player player,
    SellShares command,
  ) {
    final Rejected? notAllowed = _checkTurn(state, player);
    if (notAllowed != null) return notAllowed;

    final Company? company = state.findCompany(command.companyId);
    if (company == null) {
      return const Rejected(RejectionCode.unknownCompany, 'Unknown company.');
    }
    if (command.quantity <= 0) {
      return const Rejected(
        RejectionCode.invalidQuantity,
        'Quantity must be at least 1.',
      );
    }
    if (company.bankrupt || company.price.minor <= 0) {
      return const Rejected(
        RejectionCode.companyNotTradable,
        'This company cannot be traded at its current price.',
      );
    }
    final int owned = player.sharesOf(company.id);
    if (command.quantity > owned) {
      return const Rejected(
        RejectionCode.insufficientShares,
        'You do not own that many shares.',
      );
    }
    if (command.quantity > owned - player.pledgedShares(company.id)) {
      return const Rejected(
        RejectionCode.sharesPledged,
        'Those shares are pledged as loan collateral. Repay the loan first.',
      );
    }
    final Money proceeds = company.price.times(command.quantity);

    final Player updated = player
        .copyWith(cash: player.cash + proceeds)
        .withShares(company.id, owned - command.quantity);
    final List<Player> players = <Player>[
      for (final Player p in state.players) p.id == updated.id ? updated : p,
    ];

    return _finishTurn(
      state,
      TradeRecord(
        sequence: state.trades.length + 1,
        round: state.round,
        opportunity: state.opportunity,
        playerId: player.id,
        type: TradeType.sell,
        companyId: company.id,
        quantity: command.quantity,
        unitPrice: company.price,
        total: proceeds,
      ),
      command.commandId,
      players,
    );
  }

  // ------------------------------------------------------------ action cards

  static ApplyResult _playAction(
    GameState state,
    Player player,
    PlayActionCard command,
  ) {
    final bool roundEndWindow =
        state.phase == GamePhase.roundEnd && !state.roundResolved;
    if (!roundEndWindow) {
      final Rejected? notAllowed = _checkTurn(state, player);
      if (notAllowed != null) return notAllowed;
    }

    final List<GameCard> hand = state.hands[player.id] ?? const <GameCard>[];
    final int index = hand.indexWhere((GameCard c) => c.id == command.cardId);
    if (index == -1) {
      return const Rejected(
        RejectionCode.cardNotInHand,
        'You do not hold that card.',
      );
    }
    final GameCard card = hand[index];

    // Timing: turn cards on your turn, round-end cards in the round-end
    // window (strictTiming also stops round-end cards during turns).
    final bool endCard = card.action?.timing == ActionTiming.roundEnd;
    if (roundEndWindow && card.action != null && !endCard) {
      return const Rejected(
        RejectionCode.wrongPhase,
        'This card is played on your turn, not at the end of the round.',
      );
    }
    if (!roundEndWindow && endCard && state.config.rules.strictTiming) {
      return const Rejected(
        RejectionCode.wrongPhase,
        'This card is played at the end of the round, when the cards are opened.',
      );
    }

    final ActionOutcome outcome =
        ActionEffects.apply(state, player, card, command);
    final Rejected? rejection = outcome.rejection;
    if (rejection != null) return rejection;
    final GameState effected = outcome.state!;

    final List<GameCard> newHand = List<GameCard>.of(hand)..removeAt(index);
    final GameState prepared = effected.copyWith(
      hands: <String, List<GameCard>>{...effected.hands, player.id: newHand},
      discard: <GameCard>[...effected.discard, card],
    );

    final TradeRecord record = TradeRecord(
      sequence: state.trades.length + 1,
      round: state.round,
      opportunity: state.opportunity,
      playerId: player.id,
      type: TradeType.action,
      companyId: outcome.companyId,
      quantity: outcome.quantity,
      total: outcome.cash,
    );
    final List<GameEvent> leading = <GameEvent>[
      ActionPlayed(
        playerId: player.id,
        cardId: card.id,
        kind: card.action!,
        companyId: outcome.companyId,
      ),
    ];
    if (roundEndWindow) {
      // No turn is used up in the round-end window.
      final GameState recorded = prepared.copyWith(
        trades: <TradeRecord>[...prepared.trades, record],
        processedCommandIds: <String>{
          ...prepared.processedCommandIds,
          command.commandId,
        },
      );
      final List<GameEvent> events = <GameEvent>[
        ...leading,
        TradeExecuted(record),
      ];
      return Applied(recorded, events);
    }
    return _finishWithState(prepared, record, command.commandId, leading);
  }

  static ApplyResult _cancelNegative(
    GameState state,
    Player player,
    CancelNegativeCard command,
  ) {
    if (state.phase != GamePhase.roundEnd) {
      return const Rejected(
        RejectionCode.wrongPhase,
        'Cards can only be cancelled at the end of the round.',
      );
    }
    if (state.roundResolved) {
      return const Rejected(
        RejectionCode.roundAlreadyResolved,
        'This round has already been calculated.',
      );
    }
    final Company? company = state.findCompany(command.companyId);
    if (company == null) {
      return const Rejected(RejectionCode.unknownCompany, 'Unknown company.');
    }
    if (chairmanOf(state, company.id) != player.id) {
      return const Rejected(
        RejectionCode.notChairman,
        'Only the Chairman of this company can cancel a card.',
      );
    }
    if (state.cancellations.containsKey(company.id)) {
      return const Rejected(
        RejectionCode.alreadyCancelled,
        'A card was already cancelled for this company this round.',
      );
    }
    final bool eligible = RoundResolver.effectsFor(state, company).any(
      (CardEffect e) => e.cardId == command.cardId && e.amount.isNegative,
    );
    if (!eligible) {
      return const Rejected(
        RejectionCode.cardNotEligible,
        'That is not a negative card affecting this company.',
      );
    }

    final GameState next = state.copyWith(
      cancellations: <String, String>{
        ...state.cancellations,
        company.id: command.cardId,
      },
      processedCommandIds: <String>{
        ...state.processedCommandIds,
        command.commandId,
      },
    );
    return Applied(next, <GameEvent>[
      ChairmanCancelled(
        companyId: company.id,
        cardId: command.cardId,
        playerId: player.id,
      ),
    ]);
  }

  static ApplyResult _repay(
    GameState state,
    Player player,
    RepayLoan command,
  ) {
    if (state.phase != GamePhase.trading) {
      return const Rejected(
        RejectionCode.wrongPhase,
        'Trading is closed right now.',
      );
    }
    final int index =
        player.loans.indexWhere((Loan l) => l.id == command.loanId);
    if (index == -1) {
      return const Rejected(RejectionCode.loanNotFound, 'Unknown loan.');
    }
    final Loan loan = player.loans[index];
    if (command.amount <= Money.zero || command.amount > loan.outstanding) {
      return const Rejected(
        RejectionCode.invalidQuantity,
        'Repay more than zero and no more than you owe.',
      );
    }
    if (player.cash < command.amount) {
      return const Rejected(
        RejectionCode.insufficientCash,
        'Not enough cash to repay that amount.',
      );
    }

    final Money left = loan.outstanding - command.amount;
    final List<Loan> loans = List<Loan>.of(player.loans);
    if (left.isZero) {
      loans.removeAt(index);
    } else {
      loans[index] = loan.withOutstanding(left);
    }
    final Player updated =
        player.copyWith(cash: player.cash - command.amount, loans: loans);

    final TradeRecord record = TradeRecord(
      sequence: state.trades.length + 1,
      round: state.round,
      opportunity: state.opportunity,
      playerId: player.id,
      type: TradeType.repay,
      companyId: loan.companyId,
      total: command.amount,
    );
    final GameState next = state.withPlayer(updated).copyWith(
      trades: <TradeRecord>[...state.trades, record],
      processedCommandIds: <String>{
        ...state.processedCommandIds,
        command.commandId,
      },
    );
    return Applied(next, <GameEvent>[TradeExecuted(record)]);
  }

  // ------------------------------------------------------------ game ending

  /// Votes needed to end the game: strictly more than `endVotePercent`% of
  /// the active players.
  static int votesNeeded(GameState state) =>
      state.activePlayers.length * state.config.endVotePercent ~/ 100 + 1;

  static ApplyResult _voteEnd(
    GameState state,
    Player player,
    VoteEndGame command,
  ) {
    final bool alreadyIn = state.endVotes.contains(player.id);
    if (command.inFavour == alreadyIn) {
      return const Rejected(
        RejectionCode.alreadyVoted,
        'Your vote is already recorded.',
      );
    }

    final Set<String> votes = <String>{...state.endVotes};
    if (command.inFavour) {
      votes.add(player.id);
    } else {
      votes.remove(player.id);
    }
    final GameState next = state.copyWith(
      endVotes: votes,
      processedCommandIds: <String>{
        ...state.processedCommandIds,
        command.commandId,
      },
    );
    final List<GameEvent> events = <GameEvent>[
      EndVoteChanged(
        playerId: player.id,
        inFavour: command.inFavour,
        votes: votes.length,
        needed: votesNeeded(next),
      ),
    ];
    return Applied(_checkEndVote(next, events), events);
  }

  /// Ends the game if enough active players have voted for it.
  static GameState _checkEndVote(GameState state, List<GameEvent> events) {
    final int yes = state.endVotes
        .where((String id) => state.findPlayer(id)?.isActive ?? false)
        .length;
    if (yes < votesNeeded(state)) return state;
    return _endNow(state, 'The players voted to end the game.', events);
  }

  /// Stops trading, calculates the final prices for the round in progress
  /// (Chairmen who have not chosen get their greatest negative card cancelled
  /// automatically), then finishes the game.
  static GameState _endNow(
    GameState state,
    String reason,
    List<GameEvent> events,
  ) {
    GameState current = state;
    if (current.phase == GamePhase.trading) {
      events.add(TradingClosed(round: current.round));
      current = current.copyWith(phase: GamePhase.roundEnd, turnIndex: 0);
    }
    if (current.phase == GamePhase.roundEnd && !current.roundResolved) {
      final ApplyResult resolved =
          RoundResolver.resolve(current, autoChairman: true);
      if (resolved is Applied) {
        current = resolved.state;
        events.addAll(resolved.events);
      }
    }
    return _finish(current, reason, events);
  }

  /// Marks the game finished and records the final standings.
  static GameState _finish(
    GameState state,
    String reason,
    List<GameEvent> events,
  ) {
    events.add(GameFinished(reason: reason));
    return state.copyWith(
      phase: GamePhase.finished,
      finalResults: buildFinalResults(state, reason),
    );
  }

  /// Rejects the command unless trading is open and it is this player's turn.
  static Rejected? _checkTurn(GameState state, Player player) {
    if (state.phase != GamePhase.trading) {
      return const Rejected(
        RejectionCode.wrongPhase,
        'Trading is closed right now.',
      );
    }
    if (state.currentPlayerId != player.id) {
      return const Rejected(RejectionCode.notYourTurn, 'It is not your turn.');
    }
    return null;
  }

  /// Records the action, then passes the turn on.
  static ApplyResult _finishTurn(
    GameState state,
    TradeRecord record,
    String commandId,
    List<Player> players,
  ) =>
      _finishWithState(state.copyWith(players: players), record, commandId);

  static ApplyResult _finishWithState(
    GameState prepared,
    TradeRecord record,
    String commandId, [
    List<GameEvent> leading = const <GameEvent>[],
  ]) {
    final List<GameEvent> events = <GameEvent>[
      ...leading,
      TradeExecuted(record),
    ];
    final GameState recorded = prepared.copyWith(
      trades: <TradeRecord>[...prepared.trades, record],
      processedCommandIds: <String>{...prepared.processedCommandIds, commandId},
    );
    return Applied(_advanceTurn(recorded, events), events);
  }

  // ------------------------------------------------------------------ turns

  static GameState _advanceTurn(GameState state, List<GameEvent> events) {
    final int nextIndex = state.turnIndex + 1;
    if (nextIndex < state.turnOrder.length) {
      return state.copyWith(turnIndex: nextIndex);
    }
    return _completeOpportunity(state, events);
  }

  /// Everyone has acted in this opportunity: start the next one, or freeze
  /// trading if that was the last.
  static GameState _completeOpportunity(
    GameState state,
    List<GameEvent> events,
  ) {
    if (state.opportunity < state.config.tradesPerRound) {
      final int next = state.opportunity + 1;
      events.add(OpportunityStarted(round: state.round, opportunity: next));
      return state.copyWith(opportunity: next, turnIndex: 0);
    }
    events.add(TradingClosed(round: state.round));
    return state.copyWith(phase: GamePhase.roundEnd, turnIndex: 0);
  }

  static ApplyResult _leave(GameState state, Player player, LeaveGame command) {
    final int rank = leaderboard(state)
        .firstWhere((RankEntry e) => e.playerId == player.id)
        .rank;
    final Money worth = netWorthOf(state, player);

    // Default rule: the leaver's shares go back to the bank, their open loans
    // are dropped (their liabilities are already inside the recorded net
    // worth) and their cards go to the discard pile.
    final Player left = player.copyWith(
      status: PlayerStatus.left,
      holdings: <String, int>{},
      loans: const <Loan>[],
      exitNetWorth: worth,
      exitRank: rank,
    );

    final List<GameCard> dropped = state.hands[player.id] ?? const <GameCard>[];
    final Map<String, List<GameCard>> hands =
        Map<String, List<GameCard>>.of(state.hands)..remove(player.id);

    final List<String> order = List<String>.of(state.turnOrder);
    int cursor = state.turnIndex;
    final int leavingIndex = order.indexOf(player.id);
    if (leavingIndex != -1) {
      order.removeAt(leavingIndex);
      if (leavingIndex < cursor) cursor -= 1;
    }

    GameState next = state.withPlayer(left).copyWith(
      turnOrder: order,
      turnIndex: cursor,
      hands: hands,
      discard: <GameCard>[...state.discard, ...dropped],
      endVotes: <String>{...state.endVotes}..remove(player.id),
      processedCommandIds: <String>{
        ...state.processedCommandIds,
        command.commandId,
      },
    );
    final List<GameEvent> events = <GameEvent>[
      PlayerLeft(playerId: player.id, netWorth: worth, rank: rank),
    ];

    if (next.activePlayers.length < minPlayers) {
      return Applied(
        _finish(next, 'Fewer than two players remain.', events),
        events,
      );
    }

    // If the last player of an opportunity left, that opportunity is over.
    if (state.phase == GamePhase.trading && cursor >= order.length) {
      next = _completeOpportunity(next, events);
    }

    // Fewer active players can mean the votes already cast are now enough.
    next = _checkEndVote(next, events);
    return Applied(next, events);
  }

  // --------------------------------------------------------------- ordering

  /// Active players in seating order, starting from [starterId].
  static List<String> _buildTurnOrder(List<Player> players, String starterId) {
    final List<Player> active =
        players.where((Player p) => p.isActive).toList();
    int start = active.indexWhere((Player p) => p.id == starterId);
    if (start == -1) start = 0;
    return <String>[
      for (final Player p in <Player>[
        ...active.sublist(start),
        ...active.sublist(0, start),
      ])
        p.id,
    ];
  }

  /// The next active player after [previousId] in seating order.
  static String _nextStarterId(List<Player> players, String previousId) {
    final int seat = players.indexWhere((Player p) => p.id == previousId);
    for (int step = 1; step <= players.length; step++) {
      final Player candidate = players[(seat + step) % players.length];
      if (candidate.isActive) return candidate.id;
    }
    return previousId;
  }
}
