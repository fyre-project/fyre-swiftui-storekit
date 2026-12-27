#!/usr/bin/env bash
# Takes the pictures of the README again. They show the pages in Example/Sources/ExamplePages/Pages with what the test store sells.
#
#   ./scripts/screenshots.sh                 Build the tests, and take all pictures
#   ./scripts/screenshots.sh take iphone     Only take the pictures of one device, with what test-simulators.sh has built: iphone, ipad, tv or vision
#
# A test shows the pages, because only a test and Xcode have a test store. Every device is a simulator of its own, "Fyre pictures …", without a window. The
# script makes it if it is not there. SIMULATOR names another one. There is no picture of a Mac: a view of StoreKit would ask the App Store there, on the account of whoever runs this.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

DERIVED_DATA="${DERIVED_DATA:-.build/simulators}"

# Prints the simulator with this name, and makes it first if there is none.
simulator() {
  local name="$1" type="$2" system="$3" udid runtime
  udid="$(xcrun simctl list devices available | sed -n "s/^ *$name (\([0-9A-F-]*\)).*/\1/p" | head -1)"
  if [[ -z "$udid" ]]; then
    runtime="$(xcrun simctl list runtimes available | sed -n "s/^$system .* - \(com.apple.*\)$/\1/p" | tail -1)"
    udid="$(xcrun simctl create "$name" "$type" "$runtime")"
  fi
  echo "$udid"
}

take() {
  # The first page has a picture from every device, and the others only from an iPhone.
  local device="$1" udid system products pages=magazine looks=light test sign
  local name type
  case "$device" in
    iphone) name="iPhone" type="iPhone 18 Pro" system=iOS products=iphone pages="magazine shop" looks="light dark" ;;
    ipad) name="iPad" type="iPad Pro 11-inch (M5)" system=iOS products=iphone ;;
    tv) name="TV" type="Apple TV 4K (4th generation)" system=tvOS products=tv ;;
    vision) name="Vision" type="Apple Vision Pro" system=visionOS products=vision ;;
    *) echo "There is no device '$device'." >&2; exit 1 ;;
  esac
  udid="${SIMULATOR:-$(simulator "Fyre pictures $name" "$type" "$system")}"
  work="$(mktemp -d)"
  trap 'rm -rf "$work"; xcrun simctl shutdown "'"$udid"'" 2> /dev/null || true' EXIT
  cp Example/Sources/ExamplePages/Pages/*.vml "$work"
  xcrun simctl bootstatus "$udid" -b > /dev/null
  # Not every system has a status bar.
  xcrun simctl status_bar "$udid" override --time 9:41 --batteryState discharging --batteryLevel 100 --wifiBars 3 --cellularBars 4 2> /dev/null || true
  TEST_RUNNER_FYRE_PICTURES="$work" TEST_RUNNER_FYRE_PAGES="$pages" TEST_RUNNER_FYRE_LOOKS="$looks" \
    xcodebuild -project Example/Example.xcodeproj -scheme FyreStoreKitTests -destination "platform=$system Simulator,id=$udid" \
    -derivedDataPath "$DERIVED_DATA/$products" -parallel-testing-enabled NO -only-testing:FyreStoreKitTests/PictureTests test-without-building > "$work/log" 2>&1 &
  test=$!
  mkdir -p docs/images
  while kill -0 "$test" 2> /dev/null; do
    for sign in "$work"/*.ready; do
      [[ -e "$sign" ]] || continue
      name="$(basename "$sign" .ready)"
      xcrun simctl io "$udid" screenshot "$work/$name.png" 2> /dev/null
      if [[ "$name" == *-dark ]]; then name="${name%-dark}-$device-dark"; else name="$name-$device"; fi
      sips -s format jpeg -s formatOptions 82 -Z 1200 "$work/$(basename "$sign" .ready).png" --out "docs/images/$name.jpg" > /dev/null
      rm "$sign"
    done
    sleep 0.5
  done
  wait "$test" || { grep -E "error:|✘" "$work/log" >&2 || tail -20 "$work/log" >&2; exit 1; }
}

case "${1:-all}" in
  take) take "$2" ;;
  all)
    for device in iphone tv vision; do ./scripts/test-simulators.sh build "$device"; done
    for device in iphone ipad tv vision; do "$0" take "$device"; done ;;
  *) sed -n '2,8p' "$0"; exit 1 ;;
esac
