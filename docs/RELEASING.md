# Publishing downloads on GitHub (APK for Android, IPA for iPhone)

The "buttons" you saw on other repos are the **Releases** section on the right
side of the repo page. A release is a tag plus files people can download.
`.github/workflows/release.yml` builds the files on GitHub's free servers and
attaches them, so you never build on your own computer.

## Make a release (about 15 minutes of waiting)
1. Copy `.github/workflows/release.yml` into your repo, then:
   `git add . && git commit -m "Add release workflow" && git push`
2. Create and push a tag:
   `git tag v0.1.0`
   `git push origin v0.1.0`
   (or: GitHub > Actions > release > Run workflow, type `v0.1.0`)
3. Wait for the green tick on the Actions tab. Open **Releases**: the files
   `MarketMayhem-android.apk` and `MarketMayhem-ios-unsigned.ipa` are there.
4. Share the link `https://github.com/Rushi200410/market-mayhem/releases/latest`.
   New version later: tag `v0.1.1` and push.

## Android friends
Open the Releases link on the phone, download the `.apk`, tap it, allow
"Install unknown apps" for the browser when asked. No computer needed.
Each release is signed with a temporary key, so to install a newer version
they must first uninstall the old one.

## iPhone friends (honest limits)
Apple does not allow installing apps from a download link without Apple's
approval. The `.ipa` here is **unsigned**, so it cannot be tapped and
installed. Options, from free to paid:
- Free: friend uses **AltStore** or **Sideloadly** on a computer once with their
  own Apple ID. The app works for 7 days, then must be refreshed.
- US$99 per year: Apple Developer Program gives TestFlight, where friends tap
  an invite link. This is the only no-computer route for iPhone and it is not
  free, so it is optional.
- Another free route: friends use the Android version, or play LAN/online
  with you hosting.

## App icon (logo)
The new logo (rising candlesticks and arrow) is at `app/assets/icon/icon.png`.
To put it on the phone's home screen, run once in `app/`:
`flutter pub get`
`dart run flutter_launcher_icons`
This rewrites the icons inside your `android/` and `ios/` folders. Commit them.
