import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/market_scaffold.dart';
import '../../core/widgets/screen_header.dart';
import '../tour/tour_provider.dart';
import 'how_to_play_visuals.dart';

class _Section {
  const _Section(this.title, this.lines);

  final String title;
  final List<String> lines;
}

/// The rules in plain words. Numbers match the defaults in
/// docs/RULES_DEFAULTS.md; if you change a rule in the engine, change it here.
const List<_Section> _sections = <_Section>[
  _Section('The goal', <String>[
    'End the game richer than everyone else. Your worth is your cash plus '
        'the value of your shares, minus any loans.',
  ]),
  _Section('A round', <String>[
    'Each round every player gets a few trading opportunities (3 by default), '
        'one at a time in turn order.',
    'On your turn you may do ONE thing: buy shares, sell shares, play an '
        'action card, or Pass. Repaying a loan is free.',
    'You trade only with the bank, at the current share price.',
  ]),
  _Section('Cards', <String>[
    'You hold hidden cards. Most are price cards: "+₹20 for Reliance" or '
        '"the whole market falls 5%".',
    'Nobody sees your cards until the round ends, so you know a little about '
        'where some prices are heading and your rivals do not.',
    'When all opportunities are used, everyone\'s price cards are revealed, '
        'added up per company, and the prices move.',
  ]),
  _Section('Chairman', <String>[
    'Own 51% or more of a company and you are its Chairman.',
    'Before prices are calculated, the Chairman may cancel the single worst '
        'card against that company.',
  ]),
  _Section('Action cards: when to play them', <String>[
    'Every action card shows a badge. Tap "How it works" on a card for a '
        'plain explanation, and you see the exact result before you confirm.',
    'YOUR TURN cards (use up your one action): Loan on Stock, Dividend, '
        'Rights Issue.',
    'ROUND END cards: Fraud, Buyer / Seller Circuit Filter, Currency +10% / '
        '-10% and Price Rewind. After the last trade you get a "Round-end '
        'cards" window. Play them there, then the host taps Reveal results.',
  ]),
  _Section('What each card does', <String>[
    'Loan on Stock: pledge shares, borrow 50% of their value. 10% interest '
        'is added each round and the bank takes the shares after 3 rounds '
        'unpaid. Pledged shares cannot be sold.',
    'Dividend: every holder of that company, rivals included, gets 5% of '
        'the value of their shares.',
    'Rights Issue: buy extra shares of a company you own at a 20% discount.',
    'Fraud: the company loses 10% this round.',
    'Buyer / Seller circuit filter: a company cannot rise / fall more than '
        '20% this round.',
    'Currency +10%: you gain 10% of your cash. Currency -10%: a chosen '
        'rival (or everyone else) loses 10% of their cash.',
    'Price Rewind: everything that happened to one company\'s price this '
        'round is undone. It stays at today\'s price.',
  ]),
  _Section('Buying and selling', <String>[
    'Type the number of shares in the box, drag the slider, or tap 25% / '
        '50% / 75% / Max. The +/- buttons change it by one.',
    'Tap the smiley by your seat to send an emoji to the table.',
  ]),
  _Section('Prices', <String>[
    'Every company has a lowest and highest price. A company with no '
        'minimum that drops to zero goes bankrupt: its shares are worthless '
        'and it can no longer be traded.',
  ]),
  _Section('Ending the game', <String>[
    'The game ends after the last round, or when more than half of the '
        'players vote to end it (Players menu), or when fewer than two '
        'players remain.',
    'The richest player wins. Ties share the win.',
  ]),
  _Section('Playing with friends', <String>[
    'Pass & Play: one phone goes around. Look away while the next player '
        'confirms they have the phone.',
    'LAN: same Wi-Fi or one phone\'s hotspot, no internet needed. The host '
        'shows a code; friends type it.',
    'Online Room: needs internet and a relay set up in Settings.',
    'If a friend disconnects, a computer player takes their seat.',
  ]),
];

class HowToPlayScreen extends ConsumerWidget {
  const HowToPlayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MarketScaffold(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const ScreenHeader(title: 'How to play'),
            const SizedBox(height: 8),
            const Text(
              'Quick start in pictures',
              style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 20,
                  fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            const Text(
              'The pictures are drawn copies of the real screens. The gold '
              'numbers match the notes under each one.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            LessonCard(
              number: 1,
              title: 'Read a company card',
              picture: const MockTile(),
              points: const <String>[
                '1  The company name. A crown means someone is its Chairman.',
                '2  Today\'s share price and how it moved last round '
                    '(green up, red down).',
                '3  How many shares you own, and how many the bank has left.',
                'Tap anywhere on the card (not a button) to see its details.',
              ],
            ),
            LessonCard(
              number: 2,
              title: 'Buy shares',
              picture: const MockTile(highlight: 'buy'),
              points: const <String>[
                'Tap Buy, choose how many shares, then confirm.',
                'The price is taken from your cash. Buy low, hope it rises.',
              ],
              dont: 'Buy is greyed out when it is not your turn, you lack '
                  'cash, or the bank has no shares left.',
            ),
            LessonCard(
              number: 3,
              title: 'Sell shares',
              picture: const MockTile(highlight: 'sell'),
              points: const <String>[
                'Tap Sell, choose how many, then confirm. You receive cash at '
                    'the current price.',
                'Sell stays greyed out until you own that company.',
              ],
              dont: 'Shares pledged for a loan cannot be sold.',
            ),
            const LessonCard(
              number: 4,
              title: 'The bottom bar',
              picture: MockActionBar(),
              points: <String>[
                '1  Pass: ends your turn. You get ONE action per turn.',
                '2  My cards: your hidden price and action cards.',
                '3  Players: everyone\'s worth, and the vote to end early.',
                '4  Loans: repay a loan (greyed out if you have none).',
              ],
              dont: 'Pass cannot be undone. Do not tap it if you still want '
                  'to buy or sell this turn.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('replayTour'),
              icon: const Icon(Icons.play_circle_outline),
              label: const Text('Replay the on-screen tour'),
              onPressed: () {
                ref.read(tourSeenProvider.notifier).replay();
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('The tour will show at the start of your '
                        'next game.')));
              },
            ),
            const SizedBox(height: 8),
            const Text(
              'The full rules',
              style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 20,
                  fontWeight: FontWeight.w900),
            ),
            for (final _Section s in _sections) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                s.title,
                style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              for (final String line in s.lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    line,
                    style: const TextStyle(
                        color: AppColors.textPrimary, height: 1.35),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
