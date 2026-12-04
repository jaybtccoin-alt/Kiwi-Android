#!/usr/bin/env bash
set -euo pipefail

classes=(
  HomeRegressionTest
  EpisodeLoadingIndicatorTest
  LocalMediaQueueTest
  PlayerControlsTest
  PlayerHoldSpeedGestureTest
)
tests=$(printf 'com.hongguo.android.%s,' "${classes[@]}")
tests=${tests%,}

evidence=app/build/kiwi-emulator
mkdir -p "$evidence"

# A constrained guest can report boot completion before Telephony is registered.
for attempt in {1..20}; do
  if adb shell service check phone | tr -d '\r' | grep -q 'Service phone: found'; then
    break
  fi
  sleep 2
done
adb shell service check phone | tr -d '\r' | grep 'Service phone: found'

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
  printf 'guest_cpu_count='
  adb shell 'grep -c "^processor" /proc/cpuinfo'
  adb shell 'grep "^MemTotal:" /proc/meminfo'
  printf 'network=airplane mode, Wi-Fi and mobile data disabled\n'
  printf 'cache=new emulator without snapshots\n'
  printf 'runs=1 regression suite; within-process queue experiment repeats=5 per design\n'
  printf 'tests=%s\n' "$tests"
  sha256sum app/build.gradle.kts build.gradle.kts gradle/wrapper/gradle-wrapper.properties \
    app/src/androidTest/java/com/hongguo/android/{HomeRegressionTest,EpisodeLoadingIndicatorTest,LocalMediaQueueTest,PlayerControlsTest,PlayerHoldSpeedGestureTest}.kt \
    app/src/androidTest/assets/kiwi/*.mp4
} 2>&1 | tee "$evidence/manifest.txt"

bash gradlew --no-daemon testDebugUnitTest assembleDebug assembleDebugAndroidTest
find app/build/outputs/apk/debug -type f -name '*.apk' -printf '%f %s bytes\n' | tee "$evidence/apk-size.txt"
status=0
bash gradlew --no-daemon connectedDebugAndroidTest \
  "-Pandroid.testInstrumentationRunnerArguments.class=$tests" \
  -Pandroid.testInstrumentationRunnerArguments.live=false || status=$?
adb logcat -d -v brief -s KiwiQueueExperiment:I '*:S' | tee "$evidence/queue-samples.txt"
exit "$status"
