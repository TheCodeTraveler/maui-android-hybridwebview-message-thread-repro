#!/usr/bin/env bash
# Runs each case on a new simulator: a *-null case must crash with ArgumentNullException, every other case must load its page and stay up
set -u -o pipefail

[ $# -gt 0 ] || { echo "usage: run-ios.sh <case>..."; exit 2; }
bundle="com.example.hybridthreadrepro"
mkdir -p results
app=$(find bin/Release/net11.0-ios/iossimulator-arm64 -maxdepth 1 -name "*.app" | head -1)
[ -n "$app" ] || { echo "No app found."; exit 1; }

runtime="com.apple.CoreSimulator.SimRuntime.iOS-27-2"
device=$(xcrun simctl create "${SIMULATOR_NAME:-hybrid-null-repro}" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro "$runtime") || exit 1
trap 'xcrun simctl shutdown "$device"; xcrun simctl delete "$device"' EXIT
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app" || exit 1

failed=0
for case in "$@"; do
    log="results/ios-$case.log"
    SIMCTL_CHILD_REPRO_CASE="$case" xcrun simctl launch --console --terminate-running-process "$device" "$bundle" > "$log" 2>&1 &
    launch=$!
    for _ in $(seq 1 60); do
        sleep 2
        grep -aq "HYBRIDREPRO case=$case ALIVE" "$log" && break
        kill -0 "$launch" 2> /dev/null || break
    done

    echo "--- $case"
    grep -a "HYBRIDREPRO\|Exception\|   at " "$log" | head -30
    if [[ $case == *-null ]]; then
        sleep 3
        if ! kill -0 "$launch" 2> /dev/null &&
            grep -aq "System.ArgumentNullException" "$log" &&
            grep -aq "System.IO.Path.Combine" "$log" &&
            grep -aq "HybridWebViewHandler.SchemeHandler.GetResponseBytesAsync" "$log" &&
            ! grep -aq "HYBRIDREPRO case=$case PAGE " "$log"; then
            result="AS EXPECTED: crashed with ArgumentNullException"
        else
            result="NOT AS EXPECTED: expected a crash with ArgumentNullException"
            failed=1
        fi
    elif grep -aq "HYBRIDREPRO case=$case PAGE " "$log" &&
        grep -aq "HYBRIDREPRO case=$case ALIVE" "$log" &&
        kill -0 "$launch" 2> /dev/null; then
        result="AS EXPECTED: the page loaded and the app is running"
        xcrun simctl io "$device" screenshot "results/ios-$case.png"
    else
        result="NOT AS EXPECTED: expected the page to load and the app to stay up"
        failed=1
    fi
    echo "RESULT ios case=$case $result" | tee -a results/ios-results.txt
    xcrun simctl terminate "$device" "$bundle" > /dev/null 2>&1
    wait "$launch"
done

exit "$failed"
