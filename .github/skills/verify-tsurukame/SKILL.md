---
name: verify-tsurukame
description: Build, launch and drive the real Tsurukame iOS app (WaniKani client) headlessly on an iOS Simulator clone, with screenshots and accessibility-tree evidence. Use to verify a UI or behaviour change in the dashboard, subject details, search, reviews or lessons screens, or to reproduce a bug in the running app.
---

# Verify Tsurukame (iOS, Simulator)

Surface: a native iOS app (Swift/UIKit, workspace `ios/Tsurukame.xcworkspace`, scheme `Tsurukame`, bundle id `com.tungtram.wanikani`, URL scheme `tsurukame://`). Everything goes through one helper, `scripts/verify.sh` (run from the repo root; all paths below are relative to `.github/skills/verify-tsurukame/`).

Other harness in the repo: `ios/scripts/snapshot-tests.sh` renders screens with a fake client (offline, deterministic). Use it for pixel regressions; use this skill when you need the real app, real data or real navigation.

## Prerequisites
- Xcode with an iPhone simulator named `iPhone 17` (or pass another name to `up`) that **already has Tsurukame installed and logged in**. The app needs a WaniKani API token; no fake/offline mode exists in the app binary, and the source sim's data is the only seed. A fresh sim shows the login screen only (`LoginViewController`: email/password or API token).
- `axe` for taps/typing/accessibility labels: `brew install cameroncooke/axe/axe`. This machine has no `Simulator.app`, so `simctl` alone cannot tap.

## Launch
```
.github/skills/verify-tsurukame/scripts/verify.sh up            # or: up "iPhone 18 Pro"
```
Builds with `CODE_SIGNING_ALLOWED=NO` into `.build/verify-tsurukame/DerivedData` (about 3-5 min cold; log in `.build/verify-tsurukame/build.log`), **clones** the source sim as `tsurukame-verify` (so the original sim and its session are untouched; the source is shut down first), installs and launches. Ready = `shot` shows the dashboard with the user name, review/lesson counts and upcoming-reviews graph (takes ~10 s after launch while it syncs). If you see the login screen instead, the source sim wasn't logged in.

Safety: the clone is a real WaniKani account. **Never submit review or lesson answers**; they upload to the real account. Start/Back out only, or stay on read-only screens.

Only one clone at a time (`up` refuses if `.build/verify-tsurukame/udid` exists).

## Doctor
```
scripts/verify.sh doctor
```
Read-only: sim booted, app installed and running, build newer than source, axe present. Run it first whenever a drive misbehaves.

## Drive
All via helper subcommands (stable handles are accessibility labels):
- `link <path>`: deep link `tsurukame://x/<path>`; paths from `SceneDelegate.handleApplink`: `subject/<id>`, `kanji/<char>`, `vocabulary/<word>`, `radical/<name>`, `reviews`, `lessons`, `wrap-up`. Only works when signed in. iOS shows "Open in Tsurukame?" on the first link; the helper taps "Open".
- `labels`: lists every accessibility label on screen (use for assertions instead of OCR).
- `tap <label>`: exact-label tap, e.g. `Search`, `Settings`, `Back`, `Cancel`, `Pick`, `Lesson picker`. Ids that exist in code: `homeLessonsLimitSettingsButton`, `lessonPickerOptionsButton`, `lessonPickerFilterBanner`, `avatar.*` (use `axe tap --id <id> --udid $(cat .build/verify-tsurukame/udid)`).
- `type <text>`: types into the focused field.
- Navigation stacks accumulate (each `link` pushes); tap `Back` until the dashboard before a new journey.
- Animations take ~3-5 s on the simulator; `sleep 5` before `shot` or the screenshot shows the previous screen.

## Evidence
Everything lands in `.build/verify-tsurukame/evidence/` (gitignored; survives `down`):
- `scripts/verify.sh shot <name>` → `<name>.png`; view it.
- `scripts/verify.sh labels > evidence/<name>.labels.txt` for the textual end state.
- `scripts/verify.sh logs 60` for app logs (noisy; grep for `error`, `Unsupported applink`).
Proof standard: take a screenshot before the action, perform it through the real UI path (tap/type/link), then capture the resulting screen **and** its labels. For data changes check the label values (counts, text), not just that a screen appeared.

## Cleanup
```
scripts/verify.sh down
```
Shuts down and deletes only the `tsurukame-verify` clone recorded in `.build/verify-tsurukame/udid`; the source sim and evidence are kept. If a run died mid-way, run `down` too. Never `killall` simulators.

## Features
Feature map: `features/README.md`. Cover every feature relevant to the change, not just one entry point.
