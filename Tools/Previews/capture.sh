#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
out="$PWD/build/previews"
mkdir -p "$out"
work="$(mktemp -d)"
cp -R App Shared Widget project.yml "$work/"
cp Tools/Previews/WidgetBoard.swift "$work/App/"
cd "$work"
# Select a starting tab and export a SwiftUI contact sheet in this copy only.
python3 - <<'PY'
from pathlib import Path
p = Path("App/PeekApp.swift")
s = p.read_text()
assert s.count("@State private var selected = CordTab.home") == 1
assert s.count("RootView().onOpenURL") == 1
s = s.replace("@State private var selected = CordTab.home",
              '@State private var selected = CordTab(rawValue: UserDefaults.standard.integer(forKey: "previewTab")) ?? .home')
s = s.replace("RootView().onOpenURL", 'RootView().task { if UserDefaults.standard.bool(forKey: "exportCover") { try? await renderReadmeCover() } }.onOpenURL')
p.write_text(s)
# Give one demo profile a banner in the temporary build. Other rows exercise
# the plain fallback, and the screenshots never need a real Discord account.
p = Path("Shared/Activity.swift")
s = p.read_text()
anchor = "listening_to_spotify: true), demo: true)"
assert s.count(anchor) == 1
p.write_text("import UIKit\n" + s.replace(anchor,
    'listening_to_spotify: true), banner: UIImage(named: "NightRidge")?.cgImage, demo: true)'))
# Exercise long display names without changing the app's bundled sample profiles.
for path in ("Shared/Activity.swift", "Shared/Server.swift"):
    p = Path(path)
    p.write_text(p.read_text().replace('"Ren"', '"Ren • Midnight Observatory"'))
PY

runtime=com.apple.CoreSimulator.SimRuntime.iOS-26-2
device=$(xcrun simctl create CordPeekPreview com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro "$runtime")
trap 'xcrun simctl delete "$device" || true' EXIT
xcrun simctl boot "$device"
xcodegen generate
xcodebuild -quiet -project CordPeek.xcodeproj -scheme CordPeek -configuration Debug \
    -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$work/DerivedData" build
xcrun simctl bootstatus "$device" -b
app="$work/DerivedData/Build/Products/Debug-iphonesimulator/CordPeek.app"
bundle=dev.personal.discordpeek
xcrun simctl install "$device" "$app"
xcrun simctl status_bar "$device" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4
# A fresh simulator can report booted before SpringBoard accepts launches.
# Do not request a termination when starting the app for the first time.
running=false
launch_screen() {
    local attempt
    if [[ "$running" == true ]]; then
        xcrun simctl terminate "$device" "$bundle" || true
    fi
    for attempt in 1 2 3; do
        if xcrun simctl launch "$device" "$bundle" \
            -AppleLanguages "($lang)" -AppleLocale "$locale" -language "$lang" -appTheme "$theme" -previewTab "$tab" -exportCover "$exportCover"; then
            running=true
            return 0
        fi
        sleep "$((attempt * 5))"
        xcrun simctl bootstatus "$device" -b
    done
    return 1
}

for lang in ja en; do
    locale=ja_JP
    if [[ "$lang" == en ]]; then locale=en_US; fi
    xcrun simctl ui "$device" appearance dark
    tab=0
    for screen in home servers widgets settings light servers-light; do
        exportCover=NO
        theme=system
        if [[ "$screen" == home ]]; then exportCover=YES; fi
        # Force both app themes against the opposite simulator appearance.
        if [[ "$screen" == settings ]]; then
            xcrun simctl ui "$device" appearance light
            theme=dark
        fi
        if [[ "$screen" == light || "$screen" == servers-light ]]; then
            xcrun simctl ui "$device" appearance dark
            theme=light
            tab=0
            if [[ "$screen" == servers-light ]]; then tab=1; fi
        fi
        echo "Capturing $lang / $screen"
        launch_screen
        if [[ "$screen" == home ]]; then
            container=$(xcrun simctl get_app_container "$device" "$bundle" data)
            for _ in {1..60}; do
                [[ -s "$container/Documents/cover.png" ]] && break
                sleep 1
            done
            if [[ -s "$container/Documents/cover.png" ]]; then
                mv "$container/Documents/music.png" "$out/music-$lang.png"
                mv "$container/Documents/music-expanded.png" "$out/music-expanded-$lang.png"
                mv "$container/Documents/inbox.png" "$out/inbox-$lang.png"
                mv "$container/Documents/inbox-vertical.png" "$out/inbox-vertical-$lang.png"
                mv "$container/Documents/channels.png" "$out/channels-$lang.png"
                mv "$container/Documents/cover.png" "$out/cover-$lang.png"
            else
                echo "::warning::No widget cover exported for $lang"
            fi
        fi
        sleep 4
        xcrun simctl io "$device" screenshot "$out/$screen-$lang.png"
        tab=$((tab+1))
    done
done
test -s "$out/cover-ja.png"
test -s "$out/cover-en.png"
test -s "$out/inbox-ja.png"
test -s "$out/inbox-vertical-ja.png"
test -s "$out/music-ja.png"
test -s "$out/music-expanded-ja.png"
