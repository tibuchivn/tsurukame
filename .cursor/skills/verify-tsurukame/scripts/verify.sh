#!/usr/bin/env bash
# Headless driver for the Tsurukame iOS app on a private simulator clone.
# Usage: verify.sh <up|doctor|link|tap|type|labels|shot|logs|down> [args]
#   up [SOURCE_SIM_NAME]   build app, clone SOURCE sim (default "iPhone 17"), install, launch
#   doctor                 read-only health check
#   link <path>            open tsurukame://x/<path> (e.g. subject/440, kanji/水) and confirm iOS "Open in Tsurukame?"
#   tap <label>            tap the element whose accessibility label is exactly <label> (needs axe)
#   type <text>            type into the focused field (needs axe)
#   labels                 list accessibility labels on screen (needs axe)
#   shot <name>            screenshot to $EVIDENCE/<name>.png
#   logs [seconds]         app log for the last N seconds (default 60)
#   down                   shut down and delete the clone (evidence is kept)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
STATE="$REPO/.build/verify-tsurukame"
EVIDENCE="$STATE/evidence"
DD="$STATE/DerivedData"
APP="$DD/Build/Products/Debug-iphonesimulator/Tsurukame.app"
BUNDLE_ID="com.tungtram.wanikani"
CLONE_NAME="tsurukame-verify"
mkdir -p "$EVIDENCE"

udid() { cat "$STATE/udid" 2>/dev/null || { echo "no clone; run: verify.sh up" >&2; exit 1; }; }

case "${1:-}" in
  up)
    SRC="${2:-iPhone 17}"
    [[ -f "$STATE/udid" ]] && { echo "clone already exists ($(cat "$STATE/udid")); run down first" >&2; exit 1; }
    SRC_UDID="$(xcrun simctl list devices available | grep -F "    $SRC (" | head -1 | grep -oE '[0-9A-F-]{36}')"
    [[ -n "$SRC_UDID" ]] || { echo "source sim '$SRC' not found" >&2; exit 1; }
    xcrun simctl shutdown "$SRC_UDID" 2>/dev/null || true # clone requires a shutdown source
    xcodebuild -workspace "$REPO/ios/Tsurukame.xcworkspace" -scheme Tsurukame \
      -destination "platform=iOS Simulator,id=$SRC_UDID" -derivedDataPath "$DD" \
      CODE_SIGNING_ALLOWED=NO build >"$STATE/build.log" 2>&1 || { tail -30 "$STATE/build.log"; exit 1; }
    U="$(xcrun simctl clone "$SRC_UDID" "$CLONE_NAME")"
    echo "$U" >"$STATE/udid"
    xcrun simctl boot "$U"
    xcrun simctl bootstatus "$U" -b >/dev/null
    xcrun simctl install "$U" "$APP"
    xcrun simctl launch "$U" "$BUNDLE_ID"
    echo "clone $U up; wait ~10s for the dashboard, then: verify.sh shot launch"
    ;;
  doctor)
    U="$(udid)"
    xcrun simctl list devices | grep -F "$U" | grep >/dev/null Booted && echo "OK sim booted: $U" || { echo "FAIL sim not booted"; exit 1; }
    xcrun simctl listapps "$U" | grep >/dev/null "$BUNDLE_ID" && echo "OK app installed" || { echo "FAIL app not installed"; exit 1; }
    xcrun simctl spawn "$U" launchctl list | grep >/dev/null "UIKitApplication:$BUNDLE_ID" && echo "OK app running" || { echo "FAIL app not running (verify.sh up / simctl launch)"; exit 1; }
    [[ "$APP/Tsurukame" -nt "$REPO/ios/AppDelegate.swift" ]] && echo "OK build newer than AppDelegate.swift" || echo "WARN build may be stale; rerun down+up after source edits"
    command -v axe >/dev/null && echo "OK axe installed" || echo "WARN axe missing: brew install cameroncooke/axe/axe (needed for tap/labels/link)"
    echo "Take a screenshot to see whether you are on the dashboard (logged in) or the login screen."
    ;;
  link)
    U="$(udid)"
    xcrun simctl openurl "$U" "tsurukame://x/${2:?path required}"
    sleep 2
    # SpringBoard asks "Open in Tsurukame?" on the first link only; headless sims can't dismiss it otherwise
    axe tap --label "Open" --udid "$U" >/dev/null 2>&1 && echo "confirmed Open prompt" || echo "no Open prompt"
    ;;
  tap)
    axe tap --label "${2:?label required}" --udid "$(udid)"
    ;;
  type)
    axe type "${2:?text required}" --udid "$(udid)"
    ;;
  labels)
    axe describe-ui --udid "$(udid)" | grep -o '"AXLabel" : "[^"]*"' | sed 's/"AXLabel" : //' | sort -u
    ;;
  shot)
    xcrun simctl io "$(udid)" screenshot "$EVIDENCE/${2:?name required}.png" 2>&1 | tail -1
    ;;
  logs)
    xcrun simctl spawn "$(udid)" log show --last "${2:-60}s" --predicate 'process == "Tsurukame"' --style compact
    ;;
  down)
    if [[ -f "$STATE/udid" ]]; then
      U="$(cat "$STATE/udid")"
      xcrun simctl shutdown "$U" 2>/dev/null || true
      xcrun simctl delete "$U"
      rm -f "$STATE/udid"
    fi
    echo "evidence kept in $EVIDENCE"
    ;;
  *)
    sed -n 2,15p "$0"; exit 2
    ;;
esac
