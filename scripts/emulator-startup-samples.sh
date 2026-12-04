#!/usr/bin/env bash
set -euo pipefail

evidence=$1
package=com.hongguo.android
activity="$package/.MainActivity"
apk=app/build/outputs/apk/debug/app-debug.apk

if [[ "$(adb shell getprop ro.kernel.qemu | tr -d '\r')" != 1 ]]; then
  printf 'Startup sampling requires a disposable Android emulator.\n' >&2
  exit 1
fi

adb install -r "$apk" >/dev/null
if [[ "$(adb shell pm clear "$package" | tr -d '\r')" != Success ]]; then
  printf 'Could not reset emulator app data; startup sample skipped.\n' >&2
  exit 1
fi

{
  printf 'Scope: offline debug app initial activity display, app data reset before priming.\n'
  printf 'Cold samples restart the process. Warm attempts recreate the task and verify the process.\n'
  printf 'Ready feed content and production app runtime are outside this measurement.\n'
  printf '\nPriming launch (excluded)\n'
  adb shell am start -W -n "$activity"
  for iteration in {1..5}; do
    printf '\nSample %s, cold request\n' "$iteration"
    adb shell am force-stop "$package"
    adb shell am start -W -n "$activity"
    before=$(adb shell pidof "$package" | tr -d '\r')
    printf '\nSample %s, warm request\n' "$iteration"
    adb shell am start -W -f 0x10008000 -n "$activity"
    after=$(adb shell pidof "$package" | tr -d '\r')
    printf 'pid_before=%s pid_after=%s\n' "$before" "$after"
  done
  adb shell am force-stop "$package"
} 2>&1 | tee "$evidence/startup-samples.txt"
