# Market Mayhem — Phase 1 setup (step by step)

IMPORTANT: I could not run Flutter in my workspace (the Dart SDK download was blocked), so these files are **written but not compiled or tested**. Steps 6-8 below are the real verification. If anything fails, paste the exact error to me and I'll fix it.

## What is in this folder

```
app/
  pubspec.yaml                      dependencies (only flutter_riverpod + lints)
  lib/main.dart                     app entry
  lib/core/theme/app_colors.dart    navy / gold / bull-green / bear-red palette
  lib/core/theme/app_theme.dart     dark theme
  lib/core/widgets/market_scaffold.dart   gradient screen shell, tablet-width limit
  lib/core/widgets/gold_button.dart       primary button
  lib/core/widgets/trend_badge.dart       green/red change pill
  lib/features/home/home_screen.dart      home screen (sample data, placeholder buttons)
  test/home_screen_test.dart        2 widget tests
```

## Steps

1. Install Flutter (free): https://docs.flutter.dev/get-started/install , choose your OS, Android target.
2. Install Android Studio (free) for the Android SDK, and create or plug in an Android device/emulator.
3. In a terminal run `flutter doctor` and fix anything marked with an X for Android. (iOS needs a Mac; skip for now.)
4. Create the real project, which generates the android/ and ios/ folders:

   ```
   flutter create --org com.marketmayhem --project-name market_mayhem --platforms=android,ios app
   ```

5. Copy my files over the generated ones:
   - replace `app/pubspec.yaml` with mine
   - replace the whole `app/lib/` folder with mine
   - replace the whole `app/test/` folder with mine (this removes the default `widget_test.dart`, which would fail because it expects a class called `MyApp`)
6. In the `app` folder run `flutter pub get`.
7. Run `flutter analyze` then `flutter test`. Expected: no errors, 2 tests pass.
8. Run `flutter run` with a device attached. Expected: navy screen, gold "MARKET MAYHEM" title, four sample quote chips, four gold buttons; tapping a button shows a "coming in a later phase" message.

If `flutter pub get` complains about the SDK constraint, tell me the output of `flutter --version`.

---

# Phase 2 — UI foundation (also NOT compiled or tested by me)

What changed since Phase 1:
- `lib/features/home/home_screen.dart` and `test/home_screen_test.dart` are **deleted**. Delete them from your copy too, otherwise `flutter analyze` fails.
- New: splash screen, main menu (Play / Player Profile / Settings), game mode screen (4 modes, 1 column on phones, 2 on tablets), player profile (name + avatar, in memory only), simple fade navigation in `lib/core/routing/app_routes.dart`.
- New tests in `test/navigation_test.dart` (5 tests).
- Mode buttons and Settings still only show "coming in a later phase".
- The profile is not saved when the app closes. SQLite saving comes later.

How to apply it to your project, step by step:
1. In your `app/` folder delete `lib/` and `test/`.
2. Copy `lib/` and `test/` from this zip into `app/`.
3. Run `flutter pub get`, `flutter analyze`, `flutter test`. Expected: 5 tests pass.
4. Run `flutter run`. Expected flow: splash (1.5 s) → menu → Play → mode list; Player Profile → change name/avatar → Save → menu shows "Welcome, <name>".
5. Rotate the phone, and try a tablet or wide emulator, to check the layout adapts.

---

# Phase 3 — Game engine (NOT compiled or tested by me)

New folder `packages/mm_engine/`: a pure Dart package (no Flutter) with the game rules, plus unit tests in `packages/mm_engine/test/`. The assumptions I made for rules you haven't specified are in `docs/RULES_DEFAULTS.md`. Please read it and correct anything.

What it contains: `Money` (integer paise, explicit rounding), companies, players, config, immutable `GameState`, commands (`BuyShares`, `SellShares`, `PassTurn`, `LeaveGame`), validation with clear rejection codes, duplicate-command protection, transaction history, turn order, trading opportunities, rotating starter, round progression, leaving, Chairman detection, net worth and leaderboard.

Not in it yet (later phases): cards, end-of-round price calculation, game-ending vote, saving state to JSON, hidden-card views.

To run the tests (step by step, from the project folder):
1. `cd packages/mm_engine`
2. `dart pub get`
3. `dart analyze`
4. `dart test`

Expected: no analyzer errors and all tests pass. Paste any failure output to me and I'll fix the code or the test.

The Flutter app does not use the engine yet; it is connected in Phase 5.


---

# Phase 4 — Card engine (NOT compiled or tested by me)

Still inside `packages/mm_engine/`. Added: cards (company moves, market-wide moves, 8 action kinds), a ready-made deck builder, seeded shuffling and dealing, hidden hands, the `viewFor` filter that hides other players' cards, reveal at round end, Chairman cancellation (`CancelNegativeCard`), circuit filters, fraud, the end-of-round price pipeline with company min/max and bankruptcy, dividends, rights issues, currency cards, and loans with interest, repayment and default.

Read these two documents first; they list every number I assumed, so you can correct me:
- `docs/ROUND_CALCULATION.md` (the exact calculation order)
- `docs/RULES_DEFAULTS.md` (all assumed rules)

Same test steps as Phase 3, from `packages/mm_engine`:
1. `dart pub get`
2. `dart analyze`
3. `dart test`

Expected: no analyzer errors and 184 tests pass. If any fail, paste the first failure (test name plus message) and I will fix it. A failing test can mean my code or my test is wrong; I'll tell you which.


---

# Phase 5 — Playable offline game: Single Player and Pass & Play (NOT compiled or tested by me)

What is new: the Flutter app is now connected to the engine. From Play → Choose Game Mode, **Single Player** (you vs computer players) and **Pass & Play** (several people, one device, with a "pass the device" screen that hides cards between turns) open a setup screen, then the full game: market board, buy/sell, pass, your cards and action cards, loans and repayment, players/leaderboard, end-game vote, Chairman card cancellation, round results, final winner screen.

Honest limits:
- **Computer players only pass for now.** Real AI comes in Phase 6.
- LAN and Online are still "coming soon".
- Games are not saved yet; quitting loses the game.
- Nothing has been compiled or run by me (no Dart/Flutter SDK was available to me). Expect a few small compile errors; paste them and I will fix them.

Steps to test:
1. Engine first: `cd packages/mm_engine`, then `dart pub get`, `dart analyze`, `dart test`. Expected: about 208 tests pass.
2. App: `cd ../../app`, then `flutter pub get`, `flutter analyze`, `flutter test`. New tests: `format_test`, `game_controller_test`, `game_screen_test` (plus the older navigation tests).
3. Run it: `flutter run` (a connected phone, an emulator, or `-d chrome`).
4. Try: Play → Single Player → Start game. Buy a few shares, tap **Pass** until the round ends, tap **Calculate prices**, read the results, tap **Next round**.
5. Try Pass & Play with 3 players: confirm that each new turn starts on the "Pass the device to…" screen and that cards are hidden until you tap Show.
6. Try Players → "Vote to end the game" in Single Player; the game should finish and show the winner.

Paste any analyzer error or failing test (name plus message) and I will fix it.


---

# Phase 6 — Computer players (NOT compiled or tested by me)

Single Player opponents now play for real: they read their own cards, buy companies that look set to rise, sell ones that look set to fall, and use some action cards. Pick Easy, Medium or Hard on the setup screen (1 to 7 opponents, each with its own personality). They never see your cards.

New files: `packages/mm_engine/lib/src/bot.dart` and `packages/mm_engine/test/bot_test.dart` (10 new engine tests, including a test that plays whole bots-only games for several seeds and checks they always finish).

Steps (same as before, from the project folder):
1. `cd packages/mm_engine`, then `dart pub get`, `dart analyze`, `dart test` (about 218 tests expected).
2. `cd ../../app`, then `flutter pub get`, `flutter analyze`, `flutter test`.
3. `flutter run`, start Single Player on Hard with 3 opponents and watch how the leaderboard (Players button) changes.

Details of the bot rules are in `docs/RULES_DEFAULTS.md`. Paste any error and I will fix it.


---

# Phase 7 — LAN multiplayer (NOT compiled or tested by me)

What is new: Play → LAN Game → **Host a game** or **Join a game**. One phone hosts (it runs the game rules); friends join on the same Wi-Fi or hotspot with a 4-digit room code. No internet, no Firebase, no server, no extra packages (it uses only Dart's built-in network code). Computer players can fill empty seats. If a friend's phone disconnects, a computer player takes their seat.

New files: engine `lib/src/codec.dart` (turns game state and commands into JSON; only what a player may see is ever sent), `test/codec_test.dart`; app `lib/net/*` (host server, client, discovery, lobby), `lib/features/game/lan_*_screen.dart`, `test/lan_test.dart` (real sockets on localhost: join, start, play, disconnect).

## One-time phone setup (needed once, after `flutter create`)

Android: open `app/android/app/src/main/AndroidManifest.xml` and add these lines inside `<manifest ...>`, above `<application ...>`:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
```

(Debug builds already have INTERNET, but a release/installed build does not, and LAN play would silently fail without it.)

iPhone: open `app/ios/Runner/Info.plist` and add, inside the top `<dict>`:

```xml
<key>NSLocalNetworkUsageDescription</key>
<string>Market Mayhem uses your local network to play with friends on the same Wi-Fi.</string>
```

iOS will ask "allow local network access"; players must tap Allow.

## Steps to test

1. Engine: `cd packages/mm_engine`, then `dart pub get`, `dart analyze`, `dart test` (about 225 tests).
2. App: `cd ../../app`, then `flutter pub get`, `flutter analyze`, `flutter test`. `lan_test.dart` opens real sockets on your computer; if a firewall asks, allow it.
3. Two real phones (or one phone plus one emulator) on the **same Wi-Fi**: on phone A choose LAN Game → Host a game. On phone B choose LAN Game → Join a game. Phone A's game should appear in the list; tap it, type the 4-digit code shown on phone A, tap Join.
4. If phone B cannot see the game: type phone A's address (shown under the room code, for example `192.168.1.5`) in the address box instead. That always works if the phones are on the same network.
5. On phone A tap Start game. Both phones should show the market. Play a round: only the host can press Calculate prices and Next round.
6. Turn off Wi-Fi on phone B in the middle of a game. Phone A should continue, with a computer player in B's seat.

Known limits: do not use `flutter run -d chrome` for LAN (browsers cannot open server sockets); a phone cannot rejoin after it disconnects; some public or school Wi-Fi blocks phones from talking to each other (use a mobile hotspot from one phone instead); iPhones need the Info.plist entry above, and broadcast discovery may not work on iPhones, so typing the address is the fallback.

Paste any analyzer error or failing test (name plus message) and I will fix it.


---

# Phase 7.5 — Table feel overhaul (NOT compiled or tested by me)

Changes you asked for after playing on your Pixel:

1. **Tabletop board.** Other players have seats around the table (name, avatar, cash, share chips like `RELI 120`, gold crown on a Chairman's chip, active-turn glow). Your seat is at the bottom. On a wide screen (tablet or landscape) seats stand down both sides; on a phone they sit in a row along the top. The market is in the middle.
2. **Live move visibility.** A banner shows the newest move ("Asha bought 20 × Reliance @ ₹250"), with older moves of the round under it. Cash and shares are public; cards stay face down.
3. **Bot pacing and turn timer.** Computer players "think" for 1.2–2.0 s (Settings: Instant, Fast, Normal, Slow) and the board shows "X is thinking…". Turn timer (Off, 20, 30, 45 s) shows a ring on the active seat and passes the turn when it runs out.
4. **Suspenseful round end.** Step 1: all cards face down, Chairmen may cancel a card. Step 2 ("Reveal results"): company by company, each player's card is flipped one at a time, a running up/down tally builds, the price counts up or crashes, then the next company. Skip jumps to the results.
5. **Board-game cards.** Thick borders, a coloured company band, big +/- impact, card backs for hidden cards.
6. **Settings screen** (Main menu → Settings, and the pause button in a game): Market (India NSE/BSE default, or Global/US), turn timer, bot speed.

Company names: the India preset uses Reliance, Tata Motors, TCS, ONGC, Infosys, HDFC Bank, Zomato and 13 more; the Global preset uses Apple, Microsoft, Amazon and others. These are real brand names used like in a board game. **Prices, cards and events are invented.** If you ever publish the game on a store, check the rules about using real company names first; the safe option is the fictional list.

Steps to test:
1. `cd packages/mm_engine`, then `dart pub get`, `dart analyze`, `dart test` (about 228 tests).
2. `cd ../../app`, then `flutter pub get`, `flutter analyze`, `flutter test` (about 48 tests).
3. `flutter run`. Start Single Player with 3 opponents. You should see: opponent seats on top, the market in the middle, "Bull Baron is thinking…" before each bot move, and a banner with the newest move.
4. Settings → Turn timer 20 s, start a new game, wait on your turn: the ring drains and you pass at 0.
5. Pass until the round ends, tap "Reveal results", watch the reveal, try Skip.
6. Open "My cards": cards look like cards; tap Hide to see the backs.

Known limits (honest list):
- Settings reset when the app closes (saving needs a storage package; planned with save games).
- The pause menu does not pause the turn timer.
- In a LAN game each phone plays the round-end animation on its own; the host can press Next round while a friend is still watching it. The friend's countdown ring is a close estimate; only the host enforces the time limit.
- Seats show a face-down card count only where the phone knows it (the host does, friends' phones do not).
- I could not look at the screens. Spacing on small or very large phones may need adjusting: tell me what looks cramped or overflows (a screenshot or the exact error helps).


---

# Phase 8 — Online rooms through a free relay (NOT compiled or tested by me)

**What it is.** Players on different networks join one room with a 6-character code. The host's phone still runs the whole game (same as LAN). A tiny "relay" program on the internet only passes messages between the phones. It never sees the rules, the deck or anyone's hidden cards.

**Do I need to do something outside the app? Yes, once, only for Online Room.** Single Player, Pass & Play and LAN never need the internet or the relay.

## One-time relay setup (free Cloudflare Workers account)

I could not deploy this for you (it needs your account), and I have not run it on Cloudflare. What I did verify: the relay's forwarding logic passes 11 checks in a simulated Cloudflare runtime (`cd relay && node test/relay_test.mjs`, needs Node 18+).

1. Create a Cloudflare account at https://dash.cloudflare.com/sign-up (free plan).
   - **Unverified:** I could not confirm whether Cloudflare asks for a card at sign-up or when enabling Durable Objects. If it does, stop; the plan is "no card", and we will use another route (for example a LAN-only game over a phone hotspot, or a different free host).
2. Install Node.js (https://nodejs.org, LTS). Then in a terminal:
   ```
   cd relay
   npm install --save-dev wrangler
   npx wrangler login
   npx wrangler deploy
   ```
3. `wrangler deploy` prints an address like `https://market-mayhem-relay.<your-name>.workers.dev`. Open it in a browser: you should see "Market Mayhem relay is running."
4. In the app: Settings → "Online relay address" → paste that address (with or without `https://`). Every phone that plays online needs the same address. To avoid typing it on friends' phones, build with it baked in:
   ```
   flutter build apk --dart-define=MM_RELAY_URL=market-mayhem-relay.<your-name>.workers.dev
   ```
5. Play: one player taps Play → Online Room → Host a game and reads out the code. Friends tap Online Room → Join a game and type it.

**Free-plan limits (from Cloudflare's Durable Objects pricing page, checked 2026-11-29; limits can change, so do not treat this as permanent):** 100,000 requests/day, 13,000 GB-s compute/day, Durable Objects on the free plan must be SQLite-backed (this project already is). Incoming WebSocket messages count 20 to 1, and outgoing messages are free. When a limit is exceeded, operations fail until the daily reset at 00:00 UTC. A game of friends uses a tiny part of that, but a day of many long games could hit it; the app then just fails to connect and you can try again tomorrow.

## What changed in the app
- New `relay/` folder (the Worker) with tests.
- `HostServer` abstraction: the LAN server and the new `RelayHostServer` share one lobby, so the game logic is untouched.
- Online Room menu item (Host / Join), 6-character room codes without look-alike letters, relay address in Settings (kept in memory only, or baked in with `--dart-define`).

## Steps to test
1. `cd packages/mm_engine && dart analyze && dart test`
2. `cd ../../app && flutter pub get && flutter analyze && flutter test` (new `test/online_test.dart` uses a fake relay on localhost, no internet needed; it replaces the old "coming soon" test).
3. `cd ../relay && node test/relay_test.mjs` (optional).
4. Local relay without Cloudflare's servers: `cd relay && npx wrangler dev` runs it on your PC (usually `http://localhost:8787`). Phones on the same Wi-Fi can use `http://<your-pc-ip>:8787` as the relay address (plain `http`/`ws` is accepted only for this kind of test).

## Known limits (honest list)
- If a phone loses connection it cannot rejoin; a computer player takes its seat (same as LAN).
- If the host's phone loses internet, the room ends: everyone else is disconnected, and the host can finish alone against computer players.
- The room code is the only protection. Anyone with the code and the relay address can try to join an open lobby, so share it only with friends. The host can see who joined before pressing Start.
- Phones on mobile data may be slower; the game sends small messages, so it should be fine, but I have not measured it.
- Everything here is written but not compiled by me. Paste any analyzer error or failing test and I will fix it.


---

# Phase 9 — Saving: settings, profile, autosave and history (NOT compiled or tested by me)

**What you get**
- **Settings and profile are remembered** (market, turn timer, bot speed, relay address, your name and avatar).
- **Autosave and Continue.** Single Player and Pass & Play games are saved after every move. The main menu shows "Continue · Single Player, round 3" when a save exists. Quitting from the pause menu keeps the save; a finished game removes it.
- **History** (main menu → History): your last 30 finished games with winner, rounds, date and final net worth of everyone.

**Where it is saved.** On the phone itself, in Android SharedPreferences / iOS UserDefaults, through the free official `shared_preferences` package. No internet, no account, no database server. Uninstalling the app deletes it.

**New dependency: `shared_preferences`.** Run `flutter pub get` in `app/` (it needs internet once). It is free and maintained by the Flutter team. I chose it over SQLite because everything here is one small JSON record per item; a database would add weight for no benefit. If you later want a stats database we can add one.

**Honest limits**
- One autosave slot. Starting a new game overwrites it as soon as the first move is made.
- LAN and online games are not saved (a phone cannot rejoin), but finished hosted games do appear in History.
- The save file contains every player's hidden cards and the deck, so it is only written on the phone that runs the game and never sent anywhere. In Pass & Play anyone with the phone's files could read it; that is the same trust as handing over the phone.
- Resuming at round end replays the end-of-round screens from the start.
- If a saved game cannot be read (for example after an update changes the format) the app tells you and carries on.

**Steps to test**
1. `cd packages/mm_engine`, then `dart test` (3 new save tests, about 231 total).
2. `cd ../../app`, then `flutter pub get`, `flutter analyze`, `flutter test` (new `test/persistence_test.dart`).
3. `flutter run`. Change Settings (turn timer 30 s), set your profile name, close the app fully and reopen: both are still set.
4. Start Single Player, make a buy, press the pause button → Quit, return to the menu: "Continue" appears. Tap it: same cash, shares and cards.
5. Finish a game (Rounds = 5, or use the end-game vote): the Continue button disappears and History shows the game.


---

# Phase 10 — Polish: feedback, safer text sizes (NOT compiled or tested by me)

**What changed**
- **Click sounds and vibration** (Settings → "Click sounds", "Vibration", both on by default, remembered). Cues: a short tick when your buy/sell/pass works, a stronger buzz when it becomes your turn, a heavy buzz when the game ends, a long buzz when a move is refused. Computer players' moves stay silent. They use the phone's built-in click and vibration only: no sound files and no extra packages.
- **Text size limit.** If the phone's system text size is very large, the game text now grows at most 1.3x, so the table does not overflow.
- Settings now has these two new switches next to Market, Turn timer, Bot speed and Relay.

**What I deliberately did NOT do (and why)**
- **No music or recorded sound effects.** That needs an audio package plus sound files whose licence I would have to guarantee; I will not guess. The built-in clicks are plain but free and safe. If you want real sounds later, tell me and we will add `audioplayers` with sounds I generate myself, so there is nothing to license.
- **No new artwork or app icon.** I cannot see screens or make final art. The app icon and name are set in the Android/iOS folders that `flutter create` generated (see the final guide).
- **No screen-reader pass yet.** I have not checked every widget with TalkBack. It needs a phone test; tell me what is unreadable.

**Steps to test**
1. `cd app && flutter pub get && flutter analyze && flutter test` (new `test/polish_test.dart`, 5 tests).
2. On your Pixel: start Single Player. You should feel a buzz when your turn begins and a tick when you buy. Try a buy you cannot afford: long buzz.
3. Settings → Vibration Off, Click sounds Off: silence.
4. Phone Settings → Display → Font size → Largest, open the game: text is bigger but the table should not break. If something overflows, send me the screen or the error text.

## Phase 12 (iPhone feedback)
- Fixed blank company tiles: a rounded box with a one-sided coloured border throws while painting in Flutter, so the content never drew. Tiles now use a uniform border plus a separate coloured bar.
- First-time tour (features/tour): dimmed overlay with a cut-out around Buy, Sell, Pass, My cards, Players, with "do not" warnings. Saved flag mm.tourSeen.v1; replay from How to play.
- How to play: picture lessons using drawn mock screens with numbered callouts. Real screenshots can be added later as assets.
- New tests: tour_test.dart (flag, skip, full walk-through, tile paint regression), one more in navigation_test.dart.

## Phase 13 (player feedback)
- Buy/Sell: type the quantity, slider, 25/50/75%, Max, +/-.
- Action cards: how-it-works text, timing badges, result preview; round-end card window; new Price Rewind card (engine `ActionTiming`, `strictTiming`, `chooseRoundEnd` for bots).
- Emoji reactions (10 emojis, shown on the seat for 3 seconds, shared in LAN/online).
- Lighter indigo palette, slowly moving background that changes colour each round, new drawn logo and app icon (`app/assets/icon/icon.png`), tidier company cards.
- New tests: engine `timing_test.dart`, app `improvements_test.dart`.
