# Market Mayhem

A free stock-market board game for Android and iPhone, built with Flutter.
Play against computer opponents, pass one phone around, play with friends on the same Wi-Fi, or play in an online room.

**Cost: ₹0.** No paid service, no credit card, no Firebase, no database server. Everything works offline except the optional "Online Room", which needs a small free relay you deploy yourself (Part 6).

> **Be honest about the status.** I wrote this code in a workspace where I could not install Flutter, so I have **never compiled or run it myself**. Phases 1 to 7 were tested by you on a Pixel (225 engine tests and 30 app tests passed). Phases 7.5 to 11 (table feel, online rooms, saving, feedback, soak tests) are written but **not yet run by anyone**. Part 3 tells you how to check them in a few minutes, and Part 9 lists what I could not verify.

## Contents

1. What is in the project
2. First-time setup on your computer
3. Run the tests
4. Run and debug the game
5. Put the project on GitHub (from your computer)
6. External connections: what is needed, and the optional online relay
7. Install the game on your phone and friends' phones
8. How to play (quick start)
9. Honest status and known limits
10. Troubleshooting table

---

## 1. What is in the project

```
market_mayhem/
  packages/mm_engine/   the game rules (pure Dart, no Flutter). Fully unit-tested.
  app/                  the Flutter app (screens, bots, LAN, online, saving)
  relay/                the tiny online relay (Cloudflare Worker, optional)
  docs/                 RULES_DEFAULTS.md (rules I assumed), ROUND_CALCULATION.md, PHASE_LOG.md (history of every phase)
  .github/workflows/    ci.yml: runs all tests on GitHub for free
```

Game modes: Single Player (vs computer, offline), Pass & Play (one phone, offline), LAN (same Wi-Fi or hotspot, no internet), Online Room (through the relay).

How multiplayer works: one phone (the host) runs the whole game. Other phones only send "I want to buy 5 shares" and receive what they are allowed to see. Hidden cards never leave the host's phone. The relay, if used, only forwards messages.

## 2. First-time setup on your computer

You probably did most of this already; follow it again only for the missing parts.

1. **Install Flutter** (free): https://docs.flutter.dev/get-started/install and choose your operating system and Android.
2. **Install Android Studio** (free) for the Android SDK. Accept the Android licences: `flutter doctor --android-licenses`.
3. Run `flutter doctor`. Fix everything marked with an X for Android. (iOS needs a Mac with Xcode; see Part 7.)
4. **Install Git** (free): https://git-scm.com/downloads.
5. **Only for Online Room:** install Node.js LTS (free): https://nodejs.org.
6. The `app/` folder in this project has only `lib/`, `test/` and `pubspec.yaml`. If your `app/` folder does not yet have `android/` and `ios/` folders, create them **once**:
   ```
   cd app
   flutter create . --org com.marketmayhem --project-name market_mayhem --platforms=android,ios
   ```
   This adds the Android and iOS folders around my files. (If a prompt or message says files exist, keep my `lib/`, `test/` and `pubspec.yaml`.)
7. **Android permissions (needed for LAN and Online in an installed app).** Open `app/android/app/src/main/AndroidManifest.xml` and add these lines inside `<manifest ...>`, above `<application ...>`:
   ```xml
   <uses-permission android:name="android.permission.INTERNET"/>
   <uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>
   <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
   ```
   Debug builds already include INTERNET, but a release build (the APK you give friends) does not. Without it, LAN and online play fail silently.
8. **iPhone only:** open `app/ios/Runner/Info.plist` and add inside the top `<dict>`:
   ```xml
   <key>NSLocalNetworkUsageDescription</key>
   <string>Market Mayhem uses your local network to play with friends on the same Wi-Fi.</string>
   ```
9. Get the packages: `cd app` then `flutter pub get` (needs internet once). The only extra package besides Riverpod is `shared_preferences` (free, official; it saves settings and games on the phone).

## 3. Run the tests

Do this first, because Phases 7.5 to 11 have never been run. Each command should end with "All tests passed" (or "No issues found").

```
cd packages/mm_engine
dart pub get
dart analyze
dart test            # about 236 tests, including the 120-game soak test

cd ../../app
flutter pub get
flutter analyze
flutter test         # about 79 tests

cd ../relay
node test/relay_test.mjs   # 11 tests, optional, needs Node
```

If something fails, copy the **exact message** (test name plus error) to me and I will fix it. Most likely trouble spots are small typos from code I could not compile.

Free automatic testing: once the project is on GitHub (Part 5), the file `.github/workflows/ci.yml` runs all of this on GitHub's servers after every push. Open your repository, click the **Actions** tab, and you will see a green tick or a red cross per job.

What the soak test checks (`packages/mm_engine/test/soak_test.dart`): 120 complete bot-only games with 2 to 8 players, checking after every move that nobody owns more shares than exist, prices stay inside their limits, nobody holds negative shares, and every game ends. A second test saves the game at the end of each round, reloads it, and proves the finished game is identical to an uninterrupted one.

## 4. Run and debug the game

**Run on a phone** (USB debugging on, or an emulator):
```
cd app
flutter devices          # your phone should be listed
flutter run              # debug build, hot reload with the "r" key
```
Do not use `flutter run -d chrome` for LAN or online: web browsers cannot open server sockets.

**Where to look when something is wrong**

| What you see | What to do |
| --- | --- |
| Red error text in the terminal while running | Copy the first 10 lines of the error to me |
| A yellow-black striped bar in the app ("overflowed by 68 pixels") | A layout is too big for your screen. Send me the number, the screen name and your phone model |
| `flutter analyze` shows a problem | Send the file name, line number and message |
| Game behaves wrongly | Note the steps; if it is a rule, check `docs/RULES_DEFAULTS.md`, because it may be an assumption I made |
| Phone cannot be found | `flutter doctor`, replug USB, accept the "allow USB debugging" prompt |

**Useful commands**
```
flutter run -v                 # very detailed log
flutter logs                   # live log of the running app
flutter clean && flutter pub get   # fixes many strange build errors
flutter test test/lan_test.dart    # run one test file
flutter test --name "resumed"      # run tests whose name contains "resumed"
dart test test/soak_test.dart      # (in packages/mm_engine) run the soak test only
```
Android system log: `adb logcat | grep flutter`. Flutter DevTools (layout inspector, performance): run `dart devtools` or use the link `flutter run` prints.

**Debugging LAN play**
1. Both phones on the same Wi-Fi, or one phone's mobile hotspot with the other phone connected to it.
2. Host: Play, LAN Game, Host a game. Note the room code and the address shown (for example `192.168.1.5`).
3. Player: Play, LAN Game, Join a game. If the game does not appear, type the address and code by hand.
4. Still failing? Public, school or office Wi-Fi often blocks phones from talking to each other. Use a hotspot from one phone. VPN apps can also block it; turn them off.

**Debugging Online Room**: Part 6, "If online does not work".

**Reset saved data** (settings, profile, autosave, history): Android Settings, Apps, Market Mayhem, Storage, Clear data. Or uninstall the app.

## 5. Put the project on GitHub (from your computer)

GitHub is free. You need an account at https://github.com.

1. **Create an empty repository** on GitHub: click **New**, name it `market-mayhem`, choose Public (unlimited free test minutes) or Private, and **do not** tick "Add a README" or any other file.
2. **Open a terminal in the project's top folder** (the one that contains `app`, `packages`, `relay`, `README.md`).
3. **Check what will be uploaded**:
   ```
   git init
   git add .
   git status
   ```
   You should see `app/`, `packages/`, `relay/`, `docs/`, `.github/`, `.gitignore`, `README.md`. You should **not** see `build/`, `.dart_tool/`, `node_modules/` or any `.jks`/`.keystore` file (the `.gitignore` already excludes them). If you see one, do not commit; tell me.
4. **Set your name once** (only the first time on this computer):
   ```
   git config --global user.name "Your Name"
   git config --global user.email "you@example.com"
   ```
5. **Commit and connect** (replace `YOUR-USERNAME`):
   ```
   git commit -m "Market Mayhem: first upload"
   git branch -M main
   git remote add origin https://github.com/YOUR-USERNAME/market-mayhem.git
   git push -u origin main
   ```
6. **Logging in:** when Git asks for a password, GitHub does **not** accept your account password. Use either:
   - the free GitHub CLI: install it, run `gh auth login`, follow the prompts, then repeat `git push`; or
   - a Personal Access Token: GitHub, Settings, Developer settings, Personal access tokens, Tokens (classic), Generate new token, tick `repo`, copy it, and paste it as the password.
7. **Later changes:**
   ```
   git add .
   git commit -m "Describe what changed"
   git push
   ```
8. Open the **Actions** tab on GitHub to see the tests run.

Never upload passwords, signing keys, or Cloudflare tokens.

**Optional: share the APK from GitHub.** After building the APK (Part 7), open your repository, **Releases**, **Draft a new release**, attach `app-release.apk`, publish. Friends can download it from the link. (Apple phones cannot install an APK.)

## 6. External connections: what is needed

**Short answer: nothing is required.**

| Feature | Needs internet? | Needs a server or account? |
| --- | --- | --- |
| Single Player | No | No |
| Pass & Play | No | No |
| LAN (same Wi-Fi/hotspot) | No (just a local network) | No |
| Saving, history, settings | No | No (stored on the phone) |
| **Online Room** | **Yes** | **Yes, one free relay you deploy once (below)** |

You do **not** need Firebase, a database, a login system or any paid service. If you never use Online Room, skip this whole part.

### Setting up the online relay (free Cloudflare Worker)

The relay is a few dozen lines of code in `relay/src/index.js`. It forwards messages between phones in a room and stores nothing.

> **Unverified by me:** I could not confirm whether Cloudflare asks for a credit or debit card when you sign up or enable Durable Objects. **If it asks for a card, stop.** The plan for this project is no card; use LAN instead (one phone's hotspot works anywhere without internet), or tell me and we will look for another free option.

1. Create a free account: https://dash.cloudflare.com/sign-up.
2. In a terminal:
   ```
   cd relay
   npm install --save-dev wrangler
   npx wrangler login        # opens a browser; approve access
   npx wrangler deploy
   ```
3. The last command prints an address like `https://market-mayhem-relay.YOUR-NAME.workers.dev`. Open it in a browser: you should read "Market Mayhem relay is running."
4. **Connect the app to it.** Either:
   - on each phone: Settings, "Online relay address", paste the address (with or without `https://`); or
   - build the app with the address built in, so friends type nothing:
     ```
     flutter build apk --release --dart-define=MM_RELAY_URL=market-mayhem-relay.YOUR-NAME.workers.dev
     ```
5. **Play online:** one player taps Play, Online Room, Host a game and tells the 6-character code to friends. Friends tap Play, Online Room, Join a game and type it. Everyone needs internet.

**Free-plan limits** (from Cloudflare's Durable Objects pricing page, read on 2026-11-29; limits can change, so check the page): 100,000 requests per day and 13,000 GB-seconds of compute per day on the free plan, and free-plan Durable Objects must be SQLite-backed (this project already is). Incoming WebSocket messages count 20 to 1 and outgoing messages are free. If a limit is exceeded, connections fail until 00:00 UTC. Normal play with friends should stay far below this, but I have not measured it.

**If online does not work**
- "Online rooms need a relay": the relay address in Settings is empty.
- "Could not reach the relay": no internet, a typo in the address, or the relay is not deployed. Open the address in the phone's browser.
- "No game found with that code": the host closed the room, or the code was typed wrong (letters are not case-sensitive).
- To watch the relay live: in `relay/`, run `npx wrangler tail`.
- To test without Cloudflare: `cd relay && npx wrangler dev` runs it on your computer (usually `http://localhost:8787`). Phones on the same Wi-Fi can use `http://YOUR-PC-IP:8787` as the relay address.

## 7. Install the game on your phone and friends' phones

### Android (free, easiest)

**On your own phone (from the computer):** plug in the phone and run `flutter run --release` or `flutter install`.

**Make an APK to share:**
```
cd app
flutter build apk --release
```
The file is `app/build/app/outputs/flutter-apk/app-release.apk`. (Add `--dart-define=MM_RELAY_URL=...` if you set up the relay.) A release APK built this way is signed with a debug key, which is fine for sharing with friends. It cannot be uploaded to the Play Store; that needs your own signing key and a $25 Google fee, which is not part of this plan.

**Install it on a friend's phone:**
1. Send the APK file (WhatsApp, Google Drive, USB, or a GitHub Release link from Part 5).
2. The friend opens it. Android says "Install unknown apps": tap Settings, allow it for the app they used (Files, Chrome, WhatsApp), go back and tap Install.
3. Google Play Protect may show "unrecognised app": tap More details, Install anyway. This is normal for apps not from the Play Store.
4. On first LAN play Android may ask about nearby devices or Wi-Fi: allow.

If a friend's install fails with "App not installed", uninstall any older copy first and install again.

### iPhone (needs a Mac, and it is not free to distribute)

- Apple allows building only on a Mac with Xcode (free). Windows and Linux cannot build iOS apps.
- With a free Apple ID you can run the app on **your own** iPhone through Xcode (`flutter run` with the phone plugged in, after setting the Team in Xcode, Signing & Capabilities). The app stops opening after 7 days and must be re-installed from Xcode.
- Giving it to friends' iPhones needs TestFlight or the App Store, which costs $99 per year. That is outside the zero-budget plan.
- Free alternative for iPhone friends: they can join LAN or online games only if they have the app installed; otherwise play Pass & Play on one phone.
- iOS may block the automatic LAN search; typing the host's address always works. iPhones ask "allow local network access": tap Allow.

## 8. How to play (quick start)

1. Open the app. The first time you start a game, a short **on-screen tour** dims the board and points at Buy, Sell, Pass and the other buttons, with notes on what NOT to tap. You can skip it, and replay it from **How to play**. The **How to play** button on the main menu has picture lessons (drawn copies of the screens with numbered notes) and these rules, for friends who have never seen the game. Set your name in Player Profile, optionally open Settings (market India or Global, turn timer, bot speed, sounds).
2. Play, Single Player, pick opponents and options, Start game.
3. Each round has a few trading opportunities per player. On your turn: buy or sell shares from the company cards, play an action card from My cards, repay loans, or Pass.
4. When everyone has used their opportunities, the round closes. The Chairman of a company (largest holder) may cancel one negative card. Reveal results: company prices move by the combined cards.
5. After the last round the richest player (cash + share value - loans) wins. Finished games appear in History.
6. Quit from the pause menu any time; "Continue" on the main menu resumes Single Player and Pass & Play games.

The exact rules I assumed where you did not specify (starting prices, share limits, how loans and fraud cards work, ties) are in `docs/RULES_DEFAULTS.md`. Please read it and tell me what to change.

## 9. Honest status and known limits

**What was verified, and by whom**

| Part | Verified |
| --- | --- |
| Engine rules, bots, save format | Phases 1 to 7 ran on your machine (225 tests). Later engine tests, including the soak test, are **not yet run** |
| App screens through Phase 7 | Ran on your Pixel (30 tests) |
| Table-feel overhaul, online rooms, saving, feedback | **Written only, not compiled** |
| Relay logic | 11 checks pass in a simulated runtime (Node). **Never run on real Cloudflare** |
| iPhone build | **Never attempted** |
| Screen-reader support, performance on low-end phones | **Not checked** |

**Limits**
- If a phone loses connection during a LAN or online game, a computer player takes its seat. The player sees **Reconnect** on the "connection lost" screen and gets the seat back, if the host's phone and game are still running. Closing the app completely loses the way back (the secret that proves it is you lives only while the app is open).
- If the host's phone or its connection dies, the game for everyone ends.
- The online room code is the only protection. Share it only with friends.
- One autosave slot; LAN and online games are not saved.
- No music or recorded sound effects (only the phone's built-in click and vibration), and no custom artwork or app icon yet.
- Company names (Reliance, Apple and so on) are real brand names used for fun like in a board game, with invented prices and events. If you ever publish on a store, check the store's rules on using real company names first; the safe choice is the fictional list.
- Computer players do not use Loan on Stock or the Buyer Circuit Filter (they need planning or knowledge of hidden cards); they do use Rights Issue and the Seller Circuit Filter.
- The turn timer is enforced by the host only. The pause menu does not pause it.

## 10. Troubleshooting table

| Problem | Likely cause | Fix |
| --- | --- | --- |
| `flutter pub get` fails | No internet, or SDK too old | Check `flutter --version`; run `flutter upgrade` |
| Test fails with a message I do not understand | Code I could not compile | Send me the full message |
| App runs in debug but LAN fails in the installed APK | Missing INTERNET permission | Part 2, step 7, then rebuild |
| Friend was disconnected mid-game | Wi-Fi blip or phone slept | Tap Reconnect on the "connection lost" screen |
| Friend cannot see the LAN game | Wi-Fi blocks device-to-device traffic, or a VPN is on | Use a phone hotspot; type the address by hand |
| Online: "Could not reach the relay" | Relay not deployed, typo, or no internet | Open the relay address in a browser |
| Online worked yesterday, fails today | Free daily limit reached | Wait until 00:00 UTC (5:30 AM India time) |
| Friend: "App not installed" | An older or differently signed copy exists | Uninstall it first |
| Text looks cut off or overlaps | A layout I could not see | Send a screenshot and the phone model |
| `git push` asks for a password and rejects it | GitHub needs a token, not a password | Part 5, step 6 |
| Something crashed or looks wrong | Any error | Settings, "Copy problem report", paste it in a message to me |
| Saved game will not load | Format changed after an update | Start a new game; the app says so and carries on |


## New in this version
- Type the number of shares to buy or sell (plus slider and quick buttons).
- Action cards explain themselves; round-end cards (Fraud, filters, Currency, Price Rewind) are played in a window after the last trade.
- Emoji reactions, a livelier background and a new logo. Run `dart run flutter_launcher_icons` once to put the logo on your phone (docs/RELEASING.md).

## Downloads for friends
See [docs/RELEASING.md](docs/RELEASING.md): push a tag like `v0.1.0` and GitHub builds an Android APK and an iOS file on the Releases page.
