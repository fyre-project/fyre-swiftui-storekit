#!/usr/bin/env bash
# Runs the tests in simulators. Only there, with the test store of Store.storekit, does a page sell something. A Mac never shows a view of StoreKit.
#
#   ./scripts/test-simulators.sh                 Build the tests, and run them on an iPhone, an Apple TV and an Apple Vision Pro
#   ./scripts/test-simulators.sh build iphone    Only build them for one of these: iphone, tv or vision
#   ./scripts/test-simulators.sh run iphone      Only run what is built. SUITES="PurchaseTests ReadmeTests" runs only these
#
# Every device is a simulator of its own, "Fyre tests …", without a window. The script makes it if it is not there. SIMULATOR names another one. The test store
# needs version 27 or later. On an older one, the tests with it are skipped.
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

system() {
  case "$1" in
    iphone) echo iOS ;;
    tv) echo tvOS ;;
    vision) echo visionOS ;;
    *) echo "There is no device '$1'." >&2; exit 1 ;;
  esac
}

build() {
  xcodebuild -quiet -project Example/Example.xcodeproj -scheme FyreStoreKitTests -configuration Debug -destination "generic/platform=$(system "$1") Simulator" \
    -derivedDataPath "$DERIVED_DATA/$1" ARCHS="$(uname -m)" build-for-testing
}

run() {
  local udid="${SIMULATOR:-}" suites=()
  if [[ -z "$udid" ]]; then
    case "$1" in
      iphone) udid="$(simulator "Fyre tests iPhone" "iPhone 18 Pro" iOS)" ;;
      tv) udid="$(simulator "Fyre tests TV" "Apple TV 4K (4th generation)" tvOS)" ;;
      vision) udid="$(simulator "Fyre tests Vision" "Apple Vision Pro" visionOS)" ;;
    esac
  fi
  for suite in ${SUITES:-}; do suites+=("-only-testing:FyreStoreKitTests/$suite"); done
  xcrun simctl bootstatus "$udid" -b > /dev/null
  trap 'xcrun simctl shutdown "'"$udid"'" 2> /dev/null || true' EXIT
  xcodebuild -project Example/Example.xcodeproj -scheme FyreStoreKitTests -destination "platform=$(system "$1") Simulator,id=$udid" \
    -derivedDataPath "$DERIVED_DATA/$1" -parallel-testing-enabled NO ${suites[@]+"${suites[@]}"} test-without-building
}

case "${1:-all}" in
  build) build "$2" ;;
  run) run "$2" ;;
  all)
    for device in iphone tv vision; do
      "$0" build "$device"
      "$0" run "$device"
    done ;;
  *) sed -n '2,9p' "$0"; exit 1 ;;
esac
