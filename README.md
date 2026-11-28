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
