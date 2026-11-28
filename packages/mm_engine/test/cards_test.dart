import 'package:mm_engine/mm_engine.dart';
import 'package:test/test.dart';

import 'card_helpers.dart';
import 'helpers.dart';

void main() {
  group('GameCard', () {
    test('company move affects only its own company', () {
      final List<Company> companies = defaultCompanies();
      final GameCard card = up('a', 'c1', 20);

      expect(card.effectOn(companies[0], RoundingMode.floor), Money.rupees(20));
      expect(card.effectOn(companies[1], RoundingMode.floor), Money.zero);
      expect(card.isPassive, isTrue);
      expect(card.isPositive, isTrue);
      expect(card.isNegative, isFalse);
      expect(card.isMarketWide, isFalse);
    });

    test('negative company move', () {
      final GameCard card = down('a', 'c1', 20);
      expect(
        card.effectOn(defaultCompanies()[0], RoundingMode.floor),
        Money.rupees(-20),
      );
      expect(card.isNegative, isTrue);
      expect(card.isPositive, isFalse);
    });

    test('market move is a percentage of every company price', () {
      final List<Company> companies = defaultCompanies();
      final GameCard bull = market('m', 1000);
      final GameCard bear = market('b', -500);

      expect(bull.effectOn(companies[0], RoundingMode.floor), Money.rupees(10));
      expect(bull.effectOn(companies[1], RoundingMode.floor), Money.rupees(50));
      expect(bear.effectOn(companies[0], RoundingMode.floor), Money.rupees(-5));
      expect(bear.effectOn(companies[1], RoundingMode.floor), Money.rupees(-25));
      expect(bull.isMarketWide, isTrue);
      expect(bear.isNegative, isTrue);
    });

    test('market move rounding follows the chosen mode', () {
      // 5% of ₹0.30 (30 paise) = 1.5 paise
      final Company tiny = Company(
        id: 't',
        name: 'Tiny',
        initialPrice: const Money(30),
        minPrice: Money.zero,
        maxPrice: Money.rupees(10),
        totalShares: 10,
      );
      final GameCard card = market('m', 500);
      expect(card.effectOn(tiny, RoundingMode.floor), const Money(1));
      expect(card.effectOn(tiny, RoundingMode.ceil), const Money(2));
      expect(card.effectOn(tiny, RoundingMode.halfAwayFromZero), const Money(2));
    });

    test('an action card has no price effect', () {
      final GameCard card = act('x', ActionKind.fraud);
      expect(card.isAction, isTrue);
      expect(card.isPassive, isFalse);
      expect(card.isPositive, isFalse);
      expect(
        card.effectOn(defaultCompanies()[0], RoundingMode.floor),
        Money.zero,
      );
    });
  });

  group('standard deck', () {
    List<Company> sixCompanies() => <Company>[
          for (int i = 1; i <= 6; i++) limitedCompany(id: 'c$i'),
        ];

    test('has the expected size and unique ids', () {
      final List<GameCard> deck = buildStandardDeck(sixCompanies());
      // 6 companies * 8 cards + 4 market cards + 8 action cards
      expect(deck, hasLength(60));
      expect(deck.map((GameCard c) => c.id).toSet(), hasLength(60));
      expect(deck.where((GameCard c) => c.isPassive), hasLength(52));
      expect(deck.where((GameCard c) => c.isAction), hasLength(8));
    });

    test('contains every action kind', () {
      final List<GameCard> deck = buildStandardDeck(sixCompanies());
      final Set<ActionKind> kinds = deck
          .where((GameCard c) => c.isAction)
          .map((GameCard c) => c.action!)
          .toSet();
      expect(kinds, ActionKind.values.toSet());
    });

    test('company cards move by 5, 10, 15 and 20 percent of the initial price',
        () {
      final List<GameCard> deck = buildStandardDeck(sixCompanies());
      final List<int> ups = deck
          .where((GameCard c) => c.companyId == 'c1' && c.isPositive)
          .map((GameCard c) => c.delta!.minor)
          .toList();
      final List<int> downs = deck
          .where((GameCard c) => c.companyId == 'c1' && c.isNegative)
          .map((GameCard c) => c.delta!.minor)
          .toList();
      // ₹100 initial price
      expect(ups, <int>[500, 1000, 1500, 2000]);
      expect(downs, <int>[-500, -1000, -1500, -2000]);
    });

    test('several sets keep ids unique', () {
      final List<GameCard> deck = buildStandardDeck(sixCompanies(), sets: 3);
      expect(deck, hasLength(180));
      expect(deck.map((GameCard c) => c.id).toSet(), hasLength(180));
    });

    test('the action list can be limited', () {
      final List<GameCard> deck = buildStandardDeck(
        sixCompanies(),
        actions: <ActionKind>[ActionKind.dividend],
      );
      expect(deck.where((GameCard c) => c.isAction), hasLength(1));
    });

    test('a standard deck can start a game', () {
      final GameState s = newCardGame(
        players: 4,
        config: const GameConfig(cardsPerPlayer: 6),
        companies: sixCompanies(),
        deck: buildStandardDeck(sixCompanies()),
      );
      for (final Player p in s.players) {
        expect(s.hands[p.id], hasLength(6));
      }
      expect(s.deck, hasLength(60 - 24));
    });
  });

  group('dealing', () {
    final List<GameCard> deck = <GameCard>[
      for (int i = 1; i <= 10; i++) up('d$i', 'c1', i),
    ];

    test('every player gets cardsPerPlayer distinct cards', () {
      final GameState s = newCardGame(
        players: 3,
        config: const GameConfig(cardsPerPlayer: 3),
        deck: deck,
      );
      final List<String> dealt = <String>[
        for (final Player p in s.players) ...ids(s.hands[p.id]!),
      ];
      expect(dealt, hasLength(9));
      expect(dealt.toSet(), hasLength(9));
      expect(s.deck, hasLength(1));

      // Nothing is lost: dealt + remaining deck = the original deck.
      expect(
        <String>{...dealt, ...ids(s.deck)},
        ids(deck).toSet(),
      );
    });

    test('the same seed gives the same deal', () {
      GameState build(int seed) => newCardGame(
            players: 2,
            config: const GameConfig(cardsPerPlayer: 4),
            deck: deck,
            seed: seed,
          );
      final GameState a = build(7);
      final GameState b = build(7);
      expect(ids(a.hands['p1']!), ids(b.hands['p1']!));
      expect(ids(a.hands['p2']!), ids(b.hands['p2']!));
      expect(ids(a.deck), ids(b.deck));
    });

    test('the deck is shuffled (not dealt in the original order)', () {
      // 10 cards: the chance that a shuffle leaves the order unchanged is tiny
      // and the seed is fixed, so this test is stable.
      final GameState s = newCardGame(
        players: 2,
        config: const GameConfig(cardsPerPlayer: 5),
        deck: deck,
        seed: 3,
      );
      final List<String> dealt = <String>[
        ...ids(s.hands['p1']!),
        ...ids(s.hands['p2']!),
      ];
      expect(dealt, isNot(ids(deck).sublist(0, 10)));
    });

    test('duplicate card ids are rejected', () {
      expect(
        () => newCardGame(
          config: const GameConfig(cardsPerPlayer: 1),
          deck: <GameCard>[up('x', 'c1', 1), up('x', 'c1', 2)],
        ),
        throwsArgumentError,
      );
    });

    test('players get fewer cards when the deck is too small', () {
      final GameState s = newCardGame(
        players: 2,
        config: const GameConfig(cardsPerPlayer: 2),
        deck: <GameCard>[up('a', 'c1', 1), up('b', 'c1', 2), up('c', 'c1', 3)],
      );
      expect(s.hands['p1'], hasLength(2));
      expect(s.hands['p2'], hasLength(1));
      expect(s.deck, isEmpty);
    });

    test('the discard pile is reshuffled when the deck runs out', () {
      final GameState base = newCardGame(
        players: 2,
        config: const GameConfig(cardsPerPlayer: 2),
      );
      final GameState withDiscard = base.copyWith(
        discard: <GameCard>[
          up('a', 'c1', 1),
          up('b', 'c1', 2),
          up('c', 'c1', 3),
          up('d', 'c1', 4),
        ],
      );
      final GameState dealt = Dealer.topUp(withDiscard);

      expect(dealt.hands['p1'], hasLength(2));
      expect(dealt.hands['p2'], hasLength(2));
      expect(dealt.deck, isEmpty);
      expect(dealt.discard, isEmpty);
      expect(
        <String>{...ids(dealt.hands['p1']!), ...ids(dealt.hands['p2']!)},
        <String>{'a', 'b', 'c', 'd'},
      );
    });

    test('topUp only fills hands up to cardsPerPlayer', () {
      final GameState base = newCardGame(
        players: 2,
        config: const GameConfig(cardsPerPlayer: 2),
        deck: deck,
      );
      final GameState again = Dealer.topUp(base);
      expect(ids(again.hands['p1']!), ids(base.hands['p1']!));
      expect(again.deck, hasLength(base.deck.length));
    });
  });

  group('hidden cards (PlayerView)', () {
    GameState dealtGame() => newCardGame(
          players: 3,
          config: const GameConfig(cardsPerPlayer: 2, tradesPerRound: 1),
          deck: <GameCard>[
            for (int i = 1; i <= 12; i++) up('d$i', 'c1', i),
          ],
        );

    test('a player sees only their own cards', () {
      final GameState s = dealtGame();
      final PlayerView view = viewFor(s, 'p2');

      expect(ids(view.myHand), ids(s.hands['p2']!));
      expect(view.publicState.hands, isEmpty);
      expect(view.publicState.deck, isEmpty);
      expect(view.publicState.seed, 0);
    });

    test('no other player card id appears anywhere in the view', () {
      final GameState s = dealtGame();
      final PlayerView view = viewFor(s, 'p1');

      final Set<String> mine = ids(view.myHand).toSet();
      final Set<String> others = <String>{
        ...ids(s.hands['p2']!),
        ...ids(s.hands['p3']!),
        ...ids(s.deck),
      };
      expect(mine.intersection(others), isEmpty);

      final Set<String> visible = <String>{
        ...ids(view.myHand),
        ...ids(view.publicState.discard),
        for (final List<GameCard> cards in view.revealedCards.values)
          ...ids(cards),
      };
      expect(visible.intersection(others), isEmpty);
    });

    test('everyone can see how many cards each player holds', () {
      final PlayerView view = viewFor(dealtGame(), 'p1');
      expect(view.handSizes, <String, int>{'p1': 2, 'p2': 2, 'p3': 2});
      expect(view.deckSize, 6);
    });

    test('cards are revealed to everyone only at the end of the round', () {
      GameState s = dealtGame();
      expect(viewFor(s, 'p1').revealedCards, isEmpty);

      s = passUntilRoundEnd(s);
      final PlayerView view = viewFor(s, 'p1');
      expect(view.revealedCards.keys, <String>['p1', 'p2', 'p3']);
      expect(
        ids(view.revealedCards['p2']!),
        ids(s.hands['p2']!),
      );

      // After the prices are calculated the cards are discarded, not hidden.
      final GameState after = resolved(s);
      expect(viewFor(after, 'p1').revealedCards, isEmpty);
      expect(viewFor(after, 'p1').publicState.lastSummary, isNotNull);
    });

    test('unplayed action cards stay hidden at reveal time', () {
      GameState s = newCardGame(
        hands: <String, List<GameCard>>{
          'p1': <GameCard>[act('secret', ActionKind.fraud), up('a', 'c1', 5)],
          'p2': <GameCard>[],
        },
      );
      s = passUntilRoundEnd(s);
      final PlayerView view = viewFor(s, 'p2');
      expect(ids(view.revealedCards['p1']!), <String>['a']);
    });
  });
}
