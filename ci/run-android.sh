#!/usr/bin/env bash
# Runs each case on the booted emulator: label and alert must crash because the event is on a background thread, every other case must handle the message and stay up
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
        if grep -aqE "E AndroidRuntime: +Process: $package,|E DOTNET +: Unhandled exception|HYBRIDREPRO case=$case ALIVE" "$log"; then break; fi
    done
    sleep 3
    adb exec-out screencap -p > "results/android-$case.png"
    alert_shown=no
    if [[ $case == alert* ]]; then
        adb shell uiautomator dump /sdcard/window.xml > /dev/null
        adb shell cat /sdcard/window.xml | grep -q "Raw Message Received" && alert_shown=yes
    fi
    running=$(adb shell pidof "$package" | tr -d '\r')
    kill "$logcat"
    wait "$logcat" 2> /dev/null

    echo "--- $case"
    grep -a "HYBRIDREPRO" "$log"
    grep -a "E AndroidRuntime\|E DOTNET" "$log" | head -40

    passed=no
    case $case in
        label)
            expected="crashed with CalledFromWrongThreadException"
            grep -aq "HYBRIDREPRO case=$case RECEIVED mainThread=False" "$log" &&
                grep -aqE "E AndroidRuntime: +Process: $package," "$log" &&
                grep -aq "E AndroidRuntime.*CalledFromWrongThreadException" "$log" &&
                grep -aq "E AndroidRuntime.*MauiHybridWebViewClient" "$log" &&
                passed=yes
            ;;
        alert)
            expected="crashed when DisplayAlertAsync created the dialog"
            grep -aq "HYBRIDREPRO case=$case RECEIVED mainThread=False" "$log" &&
                grep -aq "E DOTNET.*Unhandled exception.*Can't create handler inside thread" "$log" &&
                grep -aq "E DOTNET.*Repro.WebPage.ShowAlert" "$log" &&
                [ -z "$running" ] &&
                passed=yes
            ;;
        *)
            expected="the message was handled and the app is running"
            grep -aq "HYBRIDREPRO case=$case RECEIVED mainThread=False" "$log" &&
                grep -aq "HYBRIDREPRO case=$case ALIVE" "$log" &&
                ! grep -aqE "E AndroidRuntime: +Process: $package,|E DOTNET +: Unhandled exception" "$log" &&
                [ -n "$running" ] &&
                if [[ $case == alert* ]]; then [ $alert_shown = yes ]; else grep -aq "HYBRIDREPRO case=$case HANDLED" "$log"; fi &&
                passed=yes
            ;;
    esac
    if [ $passed = yes ]; then
        result="AS EXPECTED: $expected"
    else
        result="NOT AS EXPECTED: expected: $expected"
        failed=1
    fi
    echo "RESULT android case=$case $result" | tee -a results/android-results.txt
done

exit "$failed"
