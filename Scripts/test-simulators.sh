#!/bin/bash
# Runs on this Mac what the Simulators workflow runs on a build machine: the walk
# through the screens, and a whole session between two simulators. It takes a few
# minutes here, against half an hour there, so it is the check to make before
# pushing a change to the app.
#
# Usage: Scripts/test-simulators.sh [baby simulator name] [parent simulator name]
# Without names, the first two iPhones this Xcode has set up are used. With one
# name, the parent unit is the first iPhone that is not the baby unit.
set -u
cd "$(dirname "$0")/.."

# In the repository, where Git ignores it: the system empties its temporary folders
# after a few days, and a build folder that has lost files no longer builds.
derived=$PWD/DerivedData/simulators
app=$derived/Build/Products/Debug-iphonesimulator/Babyphone.app
mkdir -p "$derived"

# Runs a command, and stops it when it takes more than the given number of seconds.
within() {
  local seconds=$1
  shift
  "$@" &
  local command=$!
  ( sleep "$seconds"; kill "$command" ) > /dev/null 2>&1 &
  local guard=$!
  wait "$command"
  local status=$?
  # Waited for, so that the shell does not announce its end.
  kill "$guard" 2> /dev/null
  wait "$guard" 2> /dev/null
  return $status
}

# The identifier of the simulator called `$1`. Without a name, the first iPhone that is not `$2`.
simulator() {
  if [ -n "$1" ]; then
    xcrun simctl list devices available | grep -F "    $1 (" | head -1 | grep -oE '[0-9A-F-]{36}'
  else
    xcrun simctl list devices available | grep -E '^ +iPhone' | grep -oE '[0-9A-F-]{36}' | grep -vxF "$2" | head -1
  fi
}
baby=$(simulator "${1:-}" none)
parent=$(simulator "${2:-}" "$baby")
if [ -z "$baby" ] || [ -z "$parent" ]; then
  echo "Two iPhone simulators are needed. See: xcrun simctl list devices available"
  exit 1
fi
if [ "$baby" = "$parent" ]; then
  # On one simulator, launching the parent unit ends the baby unit.
  echo "The baby unit and the parent unit need two different simulators."
  exit 1
fi

echo "Building…"
xcodebuild build-for-testing \
  -project Babyphone.xcodeproj -scheme BabyphoneUITests \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$derived" \
  -skipPackagePluginValidation ARCHS=arm64 ONLY_ACTIVE_ARCH=NO > "$derived/build.log" 2>&1 \
  || { grep -E "error:" "$derived/build.log"; echo "The build failed. See $derived/build.log"; exit 1; }

# Runs the tests of one class on one simulator, and prints what failed. A quarter
# of an hour is several times what a run takes here: past it, the run is stuck.
run() {
  local name=$1 device=$2 log=$derived/$1.log
  within 900 xcodebuild test-without-building \
    -project Babyphone.xcodeproj -scheme BabyphoneUITests \
    -destination "id=$device" -derivedDataPath "$derived" \
    -only-testing:"BabyphoneUITests/$name" > "$log" 2>&1
  local status=$?
  grep -hE "error: -\[|Test Case .* (passed|failed)" "$log" | cut -c1-300
  return $status
}

status=0
Scripts/start-simulator.sh "$baby" "$app" 2> /dev/null || exit 1
Scripts/start-simulator.sh "$parent" "$app" 2> /dev/null || exit 1

echo "Walking the screens…"
run SmokeTests "$baby" || status=1

echo "Two devices, end to end…"
session=$(mktemp -d)
if Scripts/start-baby-unit.sh "$baby" "$app" "$session" > "$derived/baby-unit.log" 2>&1; then
  TEST_RUNNER_NUZZLECAM_SHARED_DIR="$session" run TwoDeviceTests "$parent" || status=1
  # A test that was skipped also ends well. Only the baby unit's last word says the session ran.
  [ -f "$session/baby-stopped" ] || { echo "The session did not run to its end."; status=1; }
else
  cat "$derived/baby-unit.log"
  status=1
fi

if [ $status -eq 0 ]; then echo "All passed."; else echo "Something failed. The logs are in $derived."; fi
exit $status
