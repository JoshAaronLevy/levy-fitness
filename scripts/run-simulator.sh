#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

developer_dir=$(xcode-select --print-path)
device_hub="$developer_dir/../Applications/DeviceHub.app"
simulator_app="$developer_dir/Applications/Simulator.app"
simulator_id=$(xcrun simctl list -j devices available | node -e '
  const { devices } = JSON.parse(require("node:fs").readFileSync(0, "utf8"));
  const iphones = Object.entries(devices)
    .filter(([runtime]) => Number(runtime.match(/\.iOS-(\d+)(?:-|$)/)?.[1]) >= 17)
    .sort(([a], [b]) => b.localeCompare(a, "en", { numeric: true }))
    .flatMap(([, simulators]) => simulators)
    .filter(({ deviceTypeIdentifier }) => deviceTypeIdentifier?.startsWith("com.apple.CoreSimulator.SimDeviceType.iPhone-"));
  const simulator = iphones.find(({ state }) => state === "Booted") ?? iphones[0];
  if (!simulator) {
    console.error("Add an iPhone simulator with iOS 17 or newer in Xcode.");
    process.exit(1);
  }
  console.log(simulator.udid);
')

api_log=$(mktemp)
api_pid=
cleanup() {
  if [[ -n "$api_pid" ]]; then
    kill -- "-$api_pid" 2>/dev/null || true
    wait "$api_pid" 2>/dev/null || true
  fi
  rm -f "$api_log"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

# Give npm and its watch process their own group so cleanup stops both.
set -m
npm run dev > >(tee "$api_log") 2>&1 &
api_pid=$!
set +m

# Wait for this API process to bind, using the address it reports from its config.
api_deadline=$((SECONDS + 30))
until grep -q '^Levy Fitness API listening on ' "$api_log"; do
  if ! kill -0 "$api_pid" 2>/dev/null ||
    grep -q '^Could not start the Levy Fitness API:' "$api_log" ||
    (( SECONDS >= api_deadline )); then
    echo "The local API did not start. See the API output above." >&2
    exit 1
  fi
  sleep 0.2
done

derived_data="$PWD/DerivedData/RunSimulator"
xcodebuild -project ios/LevyFitness.xcodeproj \
  -scheme LevyFitness \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$simulator_id" \
  -derivedDataPath "$derived_data" \
  clean build

app_path="$derived_data/Build/Products/Debug-iphonesimulator/LevyFitness.app"
bundle_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app_path/Info.plist")

xcrun simctl bootstatus "$simulator_id" -b
xcrun simctl install "$simulator_id" "$app_path"
xcrun simctl launch --terminate-running-process "$simulator_id" "$bundle_id"

if [[ -d "$device_hub" ]]; then
  open -a "$device_hub" "devices://device/open?id=$simulator_id"
else
  open -a "$simulator_app" --args -CurrentDeviceUDID "$simulator_id"
fi

echo "Press Ctrl+C to stop the local API."
wait "$api_pid"
