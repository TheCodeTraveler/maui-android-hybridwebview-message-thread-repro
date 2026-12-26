#!/usr/bin/env bash
# Runs each case on the booted emulator: a *-null case must crash with ArgumentNullException, every other case must load its page and stay up
set -u -o pipefail

[ $# -gt 0 ] || { echo "usage: run-android.sh <case>..."; exit 2; }
package="com.example.hybridthreadrepro"
mkdir -p results

apk=$(find bin/Release -name "$package-Signed.apk" | head -1)
[ -n "$apk" ] || { echo "No signed APK found."; exit 1; }
timeout_command=$(command -v timeout || true)
${timeout_command:+$timeout_command 300} adb install -r "$apk" || { sleep 10; ${timeout_command:+$timeout_command 300} adb install -r "$apk"; } || exit 1

adb logcat -G 16M
{ echo "API $(adb shell getprop ro.build.version.sdk | tr -d '\r')"; adb shell getprop ro.build.fingerprint | tr -d '\r'; } | tee results/device.txt

logcat=""
trap '[ -z "$logcat" ] || kill "$logcat" 2> /dev/null' EXIT

failed=0
for case in "$@"; do
    log="results/android-$case.log"
    adb shell am force-stop "$package"
    adb logcat -c
    # Streamed to the file, because a dump of the whole buffer can be cut off mid-line on a busy emulator
    adb logcat -v threadtime > "$log" &
    logcat=$!
    adb shell am start -W -n "$package/.MainActivity" -e case "$case"

    for _ in $(seq 1 60); do
        sleep 2
        if grep -aqE "E AndroidRuntime: +Process: $package," "$log" || grep -aq "HYBRIDREPRO case=$case ALIVE" "$log"; then break; fi
    done
    sleep 3
    adb exec-out screencap -p > "results/android-$case.png"
    kill "$logcat"
    wait "$logcat" 2> /dev/null

    echo "--- $case"
    grep -a "HYBRIDREPRO" "$log"
    grep -a "E AndroidRuntime" "$log" | head -20

    crash=$(grep -a "E AndroidRuntime" "$log")
    if [[ $case == *-null ]]; then
        if grep -q "Process: $package" <<< "$crash" &&
            grep -q "ArgumentNullException" <<< "$crash" &&
            grep -q "System.IO.Path.Combine" <<< "$crash" &&
            grep -q "MauiHybridWebViewClient.GetResponse" <<< "$crash"; then
            result="AS EXPECTED: crashed with ArgumentNullException"
        else
            result="NOT AS EXPECTED: expected a crash with ArgumentNullException"
            failed=1
        fi
    elif grep -aq "HYBRIDREPRO case=$case PAGE " "$log" &&
        grep -aq "HYBRIDREPRO case=$case ALIVE" "$log" &&
        ! grep -q "Process: $package" <<< "$crash" &&
        [ -n "$(adb shell pidof "$package")" ]; then
        result="AS EXPECTED: the page loaded and the app is running"
    else
        result="NOT AS EXPECTED: expected the page to load and the app to stay up"
        failed=1
    fi
    echo "RESULT android case=$case $result" | tee -a results/android-results.txt
done

exit "$failed"
