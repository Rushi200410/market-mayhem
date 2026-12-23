import 'dart:math';

import 'cards.dart';
import 'config.dart';
import 'commands.dart';
import 'company.dart';
import 'game_state.dart';
import 'player.dart';
import 'view.dart';

/// How well a computer player plays.
enum BotDifficulty { easy, medium, hard }

/// A computer player's style. All numbers are basis points (100 = 1%).
class BotPersonality {
  const BotPersonality({
    required this.name,
    required this.aggressionBp,
    required this.buyThresholdBp,
    required this.sellThresholdBp,
    required this.noiseBp,
    required this.actionBp,
    required this.reserveBp,
  });

  final String name;

  /// Share of its spare cash a bot is willing to put into one purchase.
  final int aggressionBp;

  /// Smallest expected rise (as % of price) that makes the bot buy.
  final int buyThresholdBp;

  /// Expected fall (as % of price) at which the bot sells what it owns.
  final int sellThresholdBp;

  /// Chance of ignoring its own analysis and doing something random.
  final int noiseBp;

  /// Chance of looking at its action cards on a turn.
  final int actionBp;

  /// Share of cash the bot keeps back and never invests.
  final int reserveBp;
}

/// Seven ready-made personalities. The setup screen hands them out in order.
const List<BotPersonality> botPersonalities = <BotPersonality>[
  BotPersonality(
    name: 'Bull Baron',
    aggressionBp: 7000,
    buyThresholdBp: 100,
    sellThresholdBp: 800,
    noiseBp: 500,
    actionBp: 7000,
    reserveBp: 500,
  ),
  BotPersonality(
    name: 'Bear Bella',
    aggressionBp: 3000,
    buyThresholdBp: 400,
    sellThresholdBp: 200,
    noiseBp: 500,
    actionBp: 6000,
    reserveBp: 3000,
  ),
  BotPersonality(
    name: 'Steady Sam',
    aggressionBp: 4500,
    buyThresholdBp: 250,
    sellThresholdBp: 400,
    noiseBp: 300,
    actionBp: 6500,
    reserveBp: 1500,
  ),
  BotPersonality(
    name: 'Quick Quinn',
    aggressionBp: 5000,
    buyThresholdBp: 50,
    sellThresholdBp: 100,
    noiseBp: 1000,
    actionBp: 8000,
    reserveBp: 1000,
  ),
  BotPersonality(
    name: 'Lucky Lena',
    aggressionBp: 5000,
    buyThresholdBp: 0,
    sellThresholdBp: 600,
    noiseBp: 2500,
    actionBp: 5000,
    reserveBp: 1000,
  ),
  BotPersonality(
    name: 'Risky Raj',
    aggressionBp: 9500,
    buyThresholdBp: 50,
    sellThresholdBp: 1500,
    noiseBp: 800,
    actionBp: 7000,
    reserveBp: 0,
  ),
  BotPersonality(
    name: 'Calm Chitra',
    aggressionBp: 2500,
    buyThresholdBp: 500,
    sellThresholdBp: 300,
    noiseBp: 200,
    actionBp: 5500,
    reserveBp: 4000,
  ),
];

/// A command the bot is willing to send, with how good it thinks it is
/// (expected gain in paise).
class _Option {
  const _Option(this.command, this.value);
  final Command command;
  final int value;
}

/// Computer-player decisions. A bot sees exactly what a human in its seat
/// would see (a [PlayerView]); it never reads other players' hidden cards.
class Bot {
  Bot._();

  /// Returns the commands the bot would like to send this turn, best first.
  /// The last one is always [PassTurn], so a caller that tries each in order
  /// until one is accepted can never get stuck.
  static List<Command> choose({
    required PlayerView view,
    required BotPersonality personality,
    required BotDifficulty difficulty,
    required Random random,
    required String Function() newCommandId,
  }) {
    final GameState game = view.publicState;
    final Player? me = game.findPlayer(view.playerId);
    final PassTurn pass =
        PassTurn(commandId: newCommandId(), playerId: view.playerId);
    if (me == null || !me.isActive) return <Command>[pass];

    // Easy bots are sloppy, hard bots are focused.
    final int noise = (personality.noiseBp +
            switch (difficulty) {
              BotDifficulty.easy => 3500,
              BotDifficulty.medium => 0,
              BotDifficulty.hard => -personality.noiseBp,
            })
        .clamp(0, 10000);

    final List<_Option> options = <_Option>[
      ..._tradeOptions(view, me, personality, difficulty, newCommandId),
      if (difficulty != BotDifficulty.easy &&
          random.nextInt(10000) < personality.actionBp)
        ..._actionOptions(
          view,
          me,
          newCommandId,
          only: game.config.rules.strictTiming ? ActionTiming.yourTurn : null,
        ),
    ];
    options.sort((_Option a, _Option b) => b.value.compareTo(a.value));

    final List<Command> result = <Command>[];

    // Sometimes act on a whim instead of on the analysis.
    if (options.isNotEmpty && random.nextInt(10000) < noise) {
      final _Option whim = options[random.nextInt(options.length)];
      result.add(whim.command);
    }
    for (final _Option option in options) {
      if (option.value > 0) result.add(option.command);
    }
    result.add(pass);
    return result;
  }

  // ---------------------------------------------------------------- signals

  /// What the bot's own passive cards say about each company, in paise per
  /// share. Only the bot's own hand is used: other hands are hidden.
  static Map<String, int> _signals(PlayerView view) {
    final GameState game = view.publicState;
    final Map<String, int> signal = <String, int>{
      for (final Company c in game.companies) c.id: 0,
    };
    for (final GameCard card in view.myHand) {
      if (!card.isPassive) continue;
      for (final Company c in game.companies) {
        signal[c.id] =
            signal[c.id]! + card.effectOn(c, game.config.roundingMode).minor;
      }
    }
    return signal;
  }

  static List<_Option> _tradeOptions(
    PlayerView view,
    Player me,
    BotPersonality p,
    BotDifficulty difficulty,
    String Function() newId,
  ) {
    final GameState game = view.publicState;
    final Map<String, int> signal = _signals(view);
    final List<_Option> out = <_Option>[];

    // Hard bots keep more in reserve; easy bots are a bit reckless.
    final int reserveBp = switch (difficulty) {
      BotDifficulty.easy => p.reserveBp ~/ 2,
      BotDifficulty.medium => p.reserveBp,
      BotDifficulty.hard => p.reserveBp + 500,
    };
    final int spare = me.cash.minor - me.cash.minor * reserveBp ~/ 10000;

    for (final Company c in game.companies) {
      if (c.bankrupt || c.price.minor <= 0) continue;
      final int price = c.price.minor;
      final int perShare = signal[c.id]!;
      final int bp = perShare * 10000 ~/ price;

      // Buy when the bot expects the price to rise enough.
      if (bp >= p.buyThresholdBp && perShare > 0) {
        final int bank = game.availableShares(c.id);
        final int budget = spare * p.aggressionBp ~/ 10000;
        int qty = price == 0 ? 0 : budget ~/ price;
        if (qty > bank) qty = bank;
        if (qty > 0) {
          out.add(_Option(
            BuyShares(
              commandId: newId(),
              playerId: me.id,
              companyId: c.id,
              quantity: qty,
            ),
            perShare * qty,
          ));
        }
      }

      // Sell when the bot expects a fall.
      final int free = (me.holdings[c.id] ?? 0) - me.pledgedShares(c.id);
      if (free > 0 && perShare < 0 && -bp >= p.sellThresholdBp) {
        out.add(_Option(
          SellShares(
            commandId: newId(),
            playerId: me.id,
            companyId: c.id,
            quantity: free,
          ),
          -perShare * free,
        ));
      }
    }
    return out;
  }

  // ---------------------------------------------------------- action cards

  /// Round-end window: the cards this bot wants to play before prices are
  /// calculated, best first. Empty if none is worth playing.
  static List<Command> chooseRoundEnd({
    required PlayerView view,
    required BotPersonality personality,
    required BotDifficulty difficulty,
    required Random random,
    required String Function() newCommandId,
  }) {
    final GameState game = view.publicState;
    final Player? me = game.findPlayer(view.playerId);
    if (me == null || !me.isActive || difficulty == BotDifficulty.easy) {
      return <Command>[];
    }
    if (random.nextInt(10000) >= personality.actionBp) return <Command>[];
    final List<_Option> options = _actionOptions(
      view,
      me,
      newCommandId,
      only: ActionTiming.roundEnd,
    )..sort((_Option a, _Option b) => b.value.compareTo(a.value));
    return <Command>[
      for (final _Option o in options)
        if (o.value > 0) o.command,
    ];
  }

  static List<_Option> _actionOptions(
    PlayerView view,
    Player me,
    String Function() newId, {
    ActionTiming? only,
  }) {
    final GameState game = view.publicState;
    final List<_Option> out = <_Option>[];
    final int others = game.activePlayers.where((Player q) => q.id != me.id).length;
    if (others == 0) return out;

    for (final GameCard card in view.myHand) {
      final ActionKind? kind = card.action;
      if (kind == null) continue;
      if (only != null && kind.timing != only) continue;

      switch (kind) {
        case ActionKind.currencyUp:
          out.add(_Option(
            PlayActionCard(
                commandId: newId(), playerId: me.id, cardId: card.id),
            me.cash
                .percentBp(game.config.rules.currencyUpBp,
                    game.config.roundingMode)
                .minor,
          ));
        case ActionKind.currencyDown:
          int taken = 0;
          for (final Player q in game.activePlayers) {
            if (q.id == me.id) continue;
            taken += q.cash
                .percentBp(game.config.rules.currencyDownBp,
                    game.config.roundingMode)
                .minor;
          }
          // Hurting others only helps a little: count a quarter of it.
          out.add(_Option(
            PlayActionCard(
                commandId: newId(), playerId: me.id, cardId: card.id),
            taken ~/ 4,
          ));
        case ActionKind.dividend:
          Company? best;
          int bestNet = 0;
          for (final Company c in game.companies) {
            if (c.bankrupt) continue;
            final int mine = me.holdings[c.id] ?? 0;
            if (mine == 0) continue;
            final int perShare = c.price
                .percentBp(game.config.rules.dividendBp,
                    game.config.roundingMode)
                .minor;
            int rivals = 0;
            for (final Player q in game.activePlayers) {
              if (q.id != me.id) rivals += (q.holdings[c.id] ?? 0) * perShare;
            }
            // Count my gain minus the average rival's gain.
            final int net = mine * perShare - rivals ~/ others;
            if (net > bestNet) {
              bestNet = net;
              best = c;
            }
          }
          if (best != null) {
            out.add(_Option(
              PlayActionCard(
                commandId: newId(),
                playerId: me.id,
                cardId: card.id,
                companyId: best.id,
              ),
              bestNet,
            ));
          }
        case ActionKind.fraud:
          // Drag down a company the bot does not own.
          Company? target;
          int worth = 0;
          for (final Company c in game.companies) {
            if (c.bankrupt || (me.holdings[c.id] ?? 0) > 0) continue;
            int rivalShares = 0;
            for (final Player q in game.activePlayers) {
              if (q.id != me.id) rivalShares += q.holdings[c.id] ?? 0;
            }
            final int loss = c.price
                    .percentBp(game.config.rules.fraudBp,
                        game.config.roundingMode)
                    .minor *
                rivalShares;
            if (loss > worth) {
              worth = loss;
              target = c;
            }
          }
          if (target != null) {
            out.add(_Option(
              PlayActionCard(
                commandId: newId(),
                playerId: me.id,
                cardId: card.id,
                companyId: target.id,
              ),
              worth ~/ others,
            ));
          }
        case ActionKind.rightsIssue:
          // Shares are issued at a discount, so every extra share is an
          // instant gain. Pick the company where that gain is largest, keep
          // 20% of the cash back, and count a bad forecast against it.
          final ActionRules rules = game.config.rules;
          final Map<String, int> forecast = _signals(view);
          Company? rightsPick;
          int rightsQty = 0;
          int rightsValue = 0;
          for (final Company c in game.companies) {
            if (c.bankrupt || c.price.minor <= 0) continue;
            int qty = me.sharesOf(c.id) * rules.rightsMaxBp ~/ 10000;
            final int available = game.availableShares(c.id);
            if (qty > available) qty = available;
            final int issue = c.price
                .percentBp(10000 - rules.rightsDiscountBp,
                    game.config.roundingMode)
                .minor;
            if (issue <= 0) continue;
            final int affordable = me.cash.minor * 8 ~/ 10 ~/ issue;
            if (qty > affordable) qty = affordable;
            if (qty <= 0) continue;
            final int gain = (c.price.minor - issue) * qty;
            final int badForecast = min(0, forecast[c.id]!) * qty;
            final int value = gain + badForecast;
            if (value > rightsValue) {
              rightsValue = value;
              rightsQty = qty;
              rightsPick = c;
            }
          }
          if (rightsPick != null) {
            out.add(_Option(
              PlayActionCard(
                commandId: newId(),
                playerId: me.id,
                cardId: card.id,
                companyId: rightsPick.id,
                quantity: rightsQty,
              ),
              rightsValue,
            ));
          }
        case ActionKind.sellerCircuitFilter:
          // Protects shares the bot holds when its own cards predict a fall
          // bigger than the filter allows. The bot only knows its own cards,
          // so it counts half of the saving.
          final int floorBp = game.config.rules.sellerFloorBp;
          final Map<String, int> fall = _signals(view);
          Company? floorPick;
          int floorValue = 0;
          for (final Company c in game.companies) {
            if (c.bankrupt || c.price.minor <= 0) continue;
            final int held = me.sharesOf(c.id);
            final int drop = -fall[c.id]!;
            if (held == 0 || drop <= 0) continue;
            final int allowed = c.price.minor * floorBp ~/ 10000;
            final int saved = (drop - allowed) * held ~/ 2;
            if (saved > floorValue) {
              floorValue = saved;
              floorPick = c;
            }
          }
          if (floorPick != null) {
            out.add(_Option(
              PlayActionCard(
                commandId: newId(),
                playerId: me.id,
                cardId: card.id,
                companyId: floorPick.id,
              ),
              floorValue,
            ));
          }
        case ActionKind.priceRewind:
          // Undo a predicted fall in a company the bot holds. The bot only
          // knows its own cards, so it counts half of the saving.
          final Map<String, int> moves = _signals(view);
          Company? rewindPick;
          int rewindValue = 0;
          for (final Company c in game.companies) {
            if (c.bankrupt || c.price.minor <= 0) continue;
            final int heldR = me.sharesOf(c.id);
            final int dropR = -moves[c.id]!;
            if (heldR == 0 || dropR <= 0) continue;
            final int savedR = dropR * heldR ~/ 2;
            if (savedR > rewindValue) {
              rewindValue = savedR;
              rewindPick = c;
            }
          }
          if (rewindPick != null) {
            out.add(_Option(
              PlayActionCard(
                commandId: newId(),
                playerId: me.id,
                cardId: card.id,
                companyId: rewindPick.id,
              ),
              rewindValue,
            ));
          }
        case ActionKind.loanOnStock:
        case ActionKind.buyerCircuitFilter:
          // Not used by computer players: a loan needs repayment planning
          // across rounds, and a buyer filter needs knowledge of rivals'
          // hidden cards. A human can still use them.
          break;
      }
    }
    return out;
  }
}
