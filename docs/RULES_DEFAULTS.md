# Rules defaults used by the engine

You asked me not to stop for rule questions that don't block progress. So where your master prompt leaves a rule open, I picked a default, made it configurable where practical, and listed it here. **Correct any of these and I will change the engine.** The numbers are the Phase 0 question numbers.

Status key: IMPLEMENTED = in the engine now. PLANNED = will be decided when that phase is built.

## Money and shares (Q1-Q4)

| # | Assumption | Status |
|---|---|---|
| 1 | Money is stored as whole paise (integers); shown as ₹. No floating point anywhere. | IMPLEMENTED |
| 2 | Starting cash default ₹1,00,000 (`GameConfig.startingCash`). Sample companies have 1,000 shares each, prices ₹100 and ₹500 in tests. Real company list comes with the app data. | IMPLEMENTED |
| 3 | Players trade only with the bank (no player-to-player trades). | IMPLEMENTED |
| 4 | Buy and sell at the company's current price. No per-trade quantity cap other than shares available / owned and cash. | IMPLEMENTED |

## Turns (Q21-Q24 partly)

| Assumption | Status |
|---|---|
| Players: 2 to 8. | IMPLEMENTED |
| Each player gets `tradesPerRound` opportunities (default 3) per round. Order is seating order starting from that round's starter; opportunity N+1 begins only after everyone finished opportunity N. | IMPLEMENTED |
| A pass uses up an opportunity and is recorded in the history. | IMPLEMENTED |
| The starter rotates to the next active seat each round; seats of players who left are skipped. | IMPLEMENTED |
| A player may leave at any time, even out of turn. Their net worth and rank are recorded at that moment; their shares go back to the bank; they stay on the leaderboard with the recorded net worth. | IMPLEMENTED |
| The game finishes automatically when fewer than 2 active players remain. | IMPLEMENTED |
| `maxRounds` (optional) ends the game when the last round is over; null means unlimited. | IMPLEMENTED |
| Online disconnect timer / auto-pass (Q22): 60 seconds then auto-pass. | PLANNED (network phases) |
| Voting to end the game: more than 50% of active players, configurable. | PLANNED (Phase 5) |

## Chairman (Q16-Q18)

| Assumption | Status |
|---|---|
| Chairman = owns at least 51% of a company's TOTAL outstanding shares (`chairmanMinPercent`, must be above 50 so there can only be one Chairman). | IMPLEMENTED |
| Status is recalculated from holdings every time it is asked, so it changes immediately when shares change hands, and a player who leaves loses it. | IMPLEMENTED |
| If nobody has 51%, the company has no Chairman. | IMPLEMENTED |
| "Greatest negative impact" = the negative card with the largest price effect in ₹ for that company (a market-wide bearish card counts, using its effect on that company). Ties: first revealed. | IMPLEMENTED |
| The Chairman cancels at most one card per company per round, and must still be Chairman when trading closes. Chairmen who do not choose lose the chance (unless `autoChairman` is used for AI/timeouts). | IMPLEMENTED |

## Prices and rounding (Q19-Q20)

| Assumption | Status |
|---|---|
| Every company has a min and max price. Prices outside the range are rejected at game setup. | IMPLEMENTED |
| A company priced at ₹0 cannot be bought or sold. | IMPLEMENTED |
| Rounding is always explicit (floor, ceil, or half away from zero) via `GameConfig.roundingMode`, default half away from zero. Rounding happens at the paise level; the engine does NOT record the sub-paisa remainder (I earlier said it would; that was dropped to keep the engine simple, and the error is at most one paisa per percentage calculation). | IMPLEMENTED |
| Bankruptcy: when the new price is at or below zero AND the company's minimum price is zero, the company goes bankrupt: price 0, frozen for the rest of the game, shares worthless. Companies with a minimum above zero can never go bankrupt (they stop at the minimum). | IMPLEMENTED |
| Max price reached: price is capped at the maximum. | IMPLEMENTED |

## Cards and actions (Q5-Q15)

All IMPLEMENTED in Phase 4. The numbers are invented placeholders in `ActionRules` (config.dart); change any of them.

- Each player holds `cardsPerPlayer` cards (default 8). Passive cards are revealed and discarded every round; unplayed action cards stay in hand; each round players are topped up to `cardsPerPlayer`.
- Passive cards are either a fixed rupee move for one company (e.g. +₹20) or a market-wide percentage (bullish/bearish) applied to every company's price.
- Playing an action card is a turn action: it uses up the player's trading opportunity (like buying, selling or passing). Repaying a loan is free and does not use up an opportunity.
- Round-end order: reveal, group per company, sum, Chairman cancellation, fraud, circuit filters (those three re-orderable), company min/max limits, loan interest and defaults. See `ROUND_CALCULATION.md`.
- Buyer circuit filter: caps the company's net rise for the round at +20%. Seller circuit filter: limits its net fall to -20%.
- Currency +10%: the player who plays it gains 10% of their own cash. Currency -10%: the chosen player (or every other active player if none is chosen) loses 10% of their cash.
- Loan on Stock: pledge unpledged shares, receive 50% of their value, 10% interest added to the debt every round, default after 3 rounds (bank takes the pledged shares; any shortfall remains a liability). Pledged shares cannot be sold but still count for Chairman and net worth.
- Dividend: the player must own shares of the company; every holder (including opponents) receives 5% of the value of their shares.
- Rights Issue: buy up to as many extra shares as you already own, at a 20% discount to the current price, limited by shares still available and your cash.
- Fraud: the chosen company loses 10% of its price at round end (stacks if several are played).
- The ready-made deck (`buildStandardDeck`) has, per company, four rises and four falls (5%, 10%, 15%, 20% of the initial price), four market cards and one card of each action kind. With only a few companies the action cards are more than 5% of the deck; with ~20 companies they are about 5%.

## Game end (Q23-Q24)

All IMPLEMENTED in the engine (Phase 5a):

- Ending by vote: any active player can vote to end the game, or take the vote back, at any time and without using an opportunity. The game ends when MORE than `endVotePercent`% of active players agree (default 50, so a strict majority: 2 of 3, 3 of 4, 2 of 2). Players who leave take their vote with them, and the remaining votes are re-checked.
- Ending by rounds: `maxRounds` (optional). Ending because fewer than two players remain.
- When the game ends by vote, trading stops, the round in progress is calculated immediately (every Chairman who has not chosen gets their company's greatest negative card cancelled automatically), then the final standings are built.
- Finalization: remaining shares are valued at the final price minus `finalizationHaircutBp` (default 0, i.e. full value; no forced sale). Loans (with interest) and other debts are subtracted. Net worth = cash + shares - liabilities.
- Leaderboard: richest first; equal net worth shares a rank (1, 2, 2, 4) and ties for first are joint winners. Players who left earlier stay on the leaderboard with the net worth recorded when they left, so a leaver can be the overall winner.
- Leaver's shares go back to the bank, their open loans are dropped (their debts are already inside the recorded net worth) and their cards go to the discard pile.


## Computer players (Phase 6) — IMPLEMENTED
- A bot sees only a `PlayerView` (its own cards plus public information), never other hands.
- It reads its own passive cards as a forecast per company (these cards are certain to be revealed at round end; other players' cards are unknown to it).
- It buys companies its cards say will rise (by at least its personality's buy threshold), sells unpledged shares its cards say will fall, and plays Currency +10%, Currency -10%, Dividend and Fraud when they look useful. It does not use Loan on Stock or the Buyer Circuit Filter.
- Difficulty: Easy (acts on whims 35% more, never plays action cards, spends more), Medium (personality as written), Hard (no whims, keeps 5% more cash in reserve).
- Seven personalities (Bull Baron, Bear Bella, Steady Sam, Quick Quinn, Lucky Lena, Risky Raj, Calm Chitra) differ in how much cash they commit, how big a signal they need, how often they act on a whim, and how much cash they keep back.
- Rights Issue: the bot picks the company where the 20% discount gains most (up to what it already owns, keeping 20% of its cash). Seller Circuit Filter: played on a company it holds when its own cards predict a fall larger than the filter allows.
- A bot proposes a list of commands, best first, ending with Pass; the first one the engine accepts is used.
- Computer Chairmen cancel the greatest negative effect on their company automatically.


## LAN multiplayer (Phase 7) — IMPLEMENTED
- One phone is the host and runs the engine. Other phones are clients: they send commands and show the game views the host sends back. The host is the only authority; a client cannot act for another seat (the host checks the seat on every command).
- A client is sent only its own `PlayerView`: public state, its own hand, and during the round-end reveal the other players' passive cards (the same information a human at the table would see). Other players' hands, the deck and the shuffle seed are never sent.
- Room code: 4 random digits, shown on the host's screen. A wrong code, a different game version, a full room (8 seats) or a started game is refused.
- Reconnect: when a player joins, the host gives them a secret token. If their connection drops mid-game, a computer player takes the seat; the player can tap Reconnect and, if the token matches, the seat is handed back at once. Anyone else is refused ("game already started"). Closing the app forgets the token.
- Seats: the host is p1. Computer players can fill any seat (host lobby: "Add computer player"). A player who joins during the lobby and disconnects loses their seat; a player who disconnects during the game is replaced by a computer player (no reconnect yet).
- Only the host calculates prices and starts the next round. Chairmen on other phones should choose a card to cancel before the host presses Calculate; a human Chairman who has not chosen loses that chance (same rule as Pass & Play).
- Computer players agree to an end-game vote once every person has voted yes (this also applies to Single Player).
- Discovery uses UDP broadcast on port 45454 (no internet, no extra package). Some Wi-Fi networks and iPhones block broadcast; typing the host's address always works. The game uses a WebSocket on port 45455 (or a free port if that is busy).
- Not encrypted and not for the internet: LAN play assumes a network you trust. The room code stops accidental joins, not attackers.

## Table feel (Phase 7.5) — IMPLEMENTED
- Board layout: other players' seats (name, avatar, cash, share chips, Chairman crown, face-down card count where known) are shown around the table; yours is at the bottom. Cash and shares are public; action/passive cards stay hidden until round end.
- Activity feed: the newest move is shown in a banner, older moves of the current round below it. It is built only from the public trade history.
- Computer players pause before each move (Settings: Instant / Fast 0.6–1.0 s / Normal 1.2–2.0 s / Slow 2.0–3.0 s) and the board shows "X is thinking…". Instant is used by the tests.
- Turn timer (Settings: Off / 20 / 30 / 45 s): the host (or the local game) passes the turn when time runs out. The value is stored in `GameConfig.turnSeconds` so every phone in a LAN game shows the same ring. The engine itself has no clock and does not enforce it. In Pass & Play the timer starts only after the next player confirms the handover. It is not paused by the pause menu.
- Round end is now two steps: (1) everything face down, Chairmen may cancel their company's worst card; (2) after "Reveal results", companies with cards are revealed one by one (a card every ~0.7 s, running up/down tally, price animation, ~2 s hold), with a Skip button. The calculation itself is unchanged and still happens in one step in the engine.
- Settings (saved on the phone since Phase 9): market preset India (default) or Global/US, turn timer, bot speed (later also sounds, vibration, relay address). Company names are real brands used for fun; prices, cards and events are invented.


## Online rooms (Phase 8)
- The host phone is the only place the game runs; the relay forwards messages and holds no game state.
- Room code: 6 characters from `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`, case-insensitive. Max 8 seats, protocol version 1 (same as LAN).
- A disconnected player is replaced by a computer player; there is no rejoin.


## Saving (Phase 9)
- One autosave slot for Single Player and Pass & Play. The engine's `Codec.saveToJson` includes hands, deck and seed; views sent to other phones still never do.
- History keeps the newest 30 finished games (including hosted LAN/online games).

## Action card timing (Phase 13)
- **Your turn** cards (use your one action): Loan on Stock, Dividend, Rights Issue.
- **Round end** cards: Fraud, Buyer and Seller Circuit Filter, Currency +10%, Currency -10%, and the new **Price Rewind** (one company's price move for the round is undone; it stays at today's price).
- After the last trade the game shows a round-end window. Anyone may play round-end cards (no turn is used up). Then the host taps Reveal results. Computer players play theirs just before the reveal.
- The engine rule is `ActionRules.strictTiming`. The app turns it on; it is off by default in the engine so older tests keep their meaning.
- Each action card now has a plain "How it works" text and a live result preview before you confirm.
