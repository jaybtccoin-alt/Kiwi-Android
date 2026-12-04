#!/usr/bin/env bash
set -euo pipefail

classes=(
  HomeRegressionTest
  EpisodeLoadingIndicatorTest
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
  emulator -version
  sdkmanager --list_installed
  adb shell getprop ro.build.fingerprint
  adb shell wm size
  adb shell wm density
  printf 'network=airplane mode, Wi-Fi and mobile data disabled\n'
  printf 'cache=new emulator without snapshots\n'
  printf 'runs=1; regression only\n'
  printf 'tests=%s\n' "$tests"
  sha256sum app/build.gradle.kts build.gradle.kts gradle/wrapper/gradle-wrapper.properties \
    app/src/androidTest/java/com/hongguo/android/{HomeRegressionTest,EpisodeLoadingIndicatorTest,PlayerControlsTest,PlayerHoldSpeedGestureTest}.kt
} > "$evidence/manifest.txt" 2>&1

bash gradlew --no-daemon testDebugUnitTest assembleDebug assembleDebugAndroidTest \
  connectedDebugAndroidTest \
  "-Pandroid.testInstrumentationRunnerArguments.class=$tests" \
  -Pandroid.testInstrumentationRunnerArguments.live=false
find app/build/outputs/apk/debug -type f -name '*.apk' -printf '%f %s bytes\n' > "$evidence/apk-size.txt"
