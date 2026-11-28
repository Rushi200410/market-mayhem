# End-of-round calculation (implemented in `round_resolver.dart`)

This is the exact order the engine uses. It is deterministic: the same game state always gives the same prices on every device. All money is whole paise; percentages use basis points (100 bp = 1%) and the rounding mode in `GameConfig.roundingMode` (default: halves round away from zero). Rounding happens at the paise level, so the difference is never more than one paisa per percentage calculation, and the chosen mode is part of the config so everyone uses the same one.

## When it runs

1. All players finish their trading opportunities. Phase becomes `roundEnd` and trading is frozen.
2. **Reveal.** Every passive card in every hand is now public (`PlayerView.revealedCards`). Unplayed action cards stay hidden.
3. **Chairman selection.** The Chairman of each company may send `CancelNegativeCard` (one card, one company, once per round). The UI highlights the card from `RoundResolver.greatestNegativeEffect`.
4. The host calls `RoundResolver.resolve` (or `GameEngine.startNextRound`, which does it automatically). With `autoChairman: true` any Chairman who has not chosen gets their company's greatest negative card cancelled, which is what AI players and timeouts use.

## Calculation order, per company

| # | Step | Detail |
|---|---|---|
| 1 | Collect effects | Each revealed passive card gives an amount for the company: company cards use their fixed amount, market cards use a percentage of the current price. Order: seating order, then hand order. |
| 2 | Sum | Positive and negative totals are kept separately for the summary. |
| 3a | Chairman cancellation | The chosen negative card is removed from the total. Only a negative effect on that company is eligible. |
| 3b | Fraud | Each fraud card played on the company subtracts `fraudBp` (default 10%) of the current price. |
| 3c | Circuit filters | A buyer filter caps the net movement at `+buyerCapBp` (default 20%) of the current price; a seller filter limits it to `-sellerFloorBp` (default 20%). The amount added or removed is recorded. |
| 4 | Company limits | New price = old price + net movement. Above the maximum: capped at the maximum. At or below zero when the minimum is zero: the company goes bankrupt (price 0, frozen, shares worthless). Below a minimum above zero: raised to the minimum. |
| 5 | Loans | Interest is added to every open loan. Loans that are `loanMaxRounds` (default 3) rounds old default. |
| 6 | Cleanup | Revealed passive cards go to the discard pile, fraud and filter cards are cleared, Chairman choices are cleared. |
| 7 | Summary | `RoundSummary` records every step per company and every player's new net worth. |

Steps 3a, 3b and 3c can be re-ordered through `GameConfig.roundSteps`, with one rule: Chairman cancellation must stay before the circuit filters. Example with price ₹100, a +₹50 card, a buyer filter and a fraud card:

- fraud first (default): +50 - 10 = +40, capped at +20, final ₹120
- filter first: +50 capped to +20, then fraud -10, final ₹110

## Loans

- Taking a loan: lender gives `loanLtvBp` (default 50%) of the value of the pledged shares. The shares stay in your holdings (they still count for Chairman and net worth) but cannot be sold.
- Interest: `loanInterestBp` (default 10%) of the amount owed is added at the end of every round.
- Repayment: any amount, any time trading is open, and it does not use up an opportunity. Paying everything releases the collateral.
- Default: the pledged shares are taken by the bank (returned to the unsold pool). If the pledged shares are worth less than what is owed, the shortfall stays as a liability. If they are worth more, the excess is not returned. This is deliberately harsh to make loans a real risk and is easy to change.

## Not yet implemented

- Serialising state to JSON (needed for saving and networking).
- Game-ending vote and final leaderboard flow (Phase 5).
