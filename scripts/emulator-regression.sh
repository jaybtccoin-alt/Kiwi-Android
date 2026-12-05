#!/usr/bin/env bash
set -euo pipefail

classes=(
  HomeRegressionTest
  NavigationFlowTest
  EpisodeLoadingIndicatorTest
  LocalMediaQueueTest
  PlayerControlsTest
  PlayerHoldSpeedGestureTest
)
tests=$(printf 'com.hongguo.android.%s,' "${classes[@]}")
tests=${tests%,}

evidence=app/build/kiwi-emulator
mkdir -p "$evidence"

# The guest has no live accounts or network access during the selected tests.
adb shell cmd connectivity airplane-mode enable
adb shell svc wifi disable
adb shell svc data disable
test "$(adb shell settings get global airplane_mode_on | tr -d '\r')" = 1

{
  printf 'source=%s\n' "$(git rev-parse HEAD)"
  java -version
  adb version
  sdk_root=${ANDROID_SDK_ROOT:-${ANDROID_HOME:?Android SDK path is required}}
  for package in emulator platform-tools platforms/android-36 build-tools/36.0.0 system-images/android-36/google_apis/x86_64; do
    printf '\n[%s]\n' "$package"
    cat "$sdk_root/$package/source.properties"
  done
  adb shell getprop ro.build.fingerprint
  adb shell wm size
  adb shell wm density
  printf 'network=airplane mode, Wi-Fi and mobile data disabled\n'
  printf 'cache=new emulator without snapshots\n'
  printf 'regression suites=1, startup requests=5 cold and 5 warm\n'
  printf 'tests=%s\n' "$tests"
  sha256sum app/build.gradle.kts build.gradle.kts gradle/wrapper/gradle-wrapper.properties \
    app/src/androidTest/java/com/hongguo/android/{HomeRegressionTest,NavigationFlowTest,EpisodeLoadingIndicatorTest,LocalMediaQueueTest,PlayerControlsTest,PlayerHoldSpeedGestureTest}.kt \
    app/src/androidTest/assets/kiwi/*.mp4
} 2>&1 | tee "$evidence/manifest.txt"

version_args=(-PappVersionName=1.0.0-rc1)
bash gradlew --no-daemon "${version_args[@]}" testDebugUnitTest assembleDebug assembleDebugAndroidTest lintDebug
find app/build/outputs/apk/debug -type f -name '*.apk' -printf '%f %s bytes\n' | tee "$evidence/apk-size.txt"
bash gradlew --no-daemon "${version_args[@]}" connectedDebugAndroidTest \
  "-Pandroid.testInstrumentationRunnerArguments.class=$tests" \
  -Pandroid.testInstrumentationRunnerArguments.live=false

# Gradle removes test packages at the end of connectedDebugAndroidTest.
# Reinstall these same APKs and rerun the offline screenshot fixture before collection.
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb install -r app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk
adb shell am instrument -w -r \
  -e class 'com.hongguo.android.HomeRegressionTest#warmBannerDoesNotRepeatInThePosterGrid' \
  com.hongguo.android.test/com.hongguo.android.HongguoTestRunner | tee "$evidence/screenshot-test.txt"
grep -F 'OK (1 test)' "$evidence/screenshot-test.txt"
adb exec-out run-as com.hongguo.android cat files/home-regression-warm.png >"$evidence/home-regression-warm.png"
python3 - "$evidence/home-regression-warm.png" <<'PNG'
from pathlib import Path
import struct
import sys

with Path(sys.argv[1]).open("rb") as screenshot:
    header = screenshot.read(24)
if header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
    raise SystemExit("Home regression screenshot is missing or invalid")
width, height = struct.unpack(">II", header[16:24])
if width < 320 or height < 320:
    raise SystemExit("Home regression screenshot has unexpected dimensions")
print(f"Home regression screenshot: {width}x{height}")
PNG

# Startup timing is diagnostic and must not fail a passing regression suite.
bash scripts/emulator-startup-samples.sh "$evidence" ||
  printf 'Startup sampling did not complete. See the run output.\n' >&2
