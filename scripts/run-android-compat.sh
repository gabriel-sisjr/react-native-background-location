#!/usr/bin/env bash
#
# run-android-compat.sh
#
# Builds the library's android/ module inside the consumer-root fixture
# ci/android-compat for one toolchain case and checks the result. Used by the
# CI job `android compat (<case>)` in .github/workflows/ci.yml; runs the same
# way locally.
#
# Usage:
#   ./scripts/run-android-compat.sh <case> [<extra gradle args> ...]
#
#   <case>  a file name (without .properties) in ci/android-compat/cases:
#           rn077, rn088-builtin-off, rn088-builtin-on, expo058-builtin-on
#   extra   appended to the Gradle command line after the case's -P flags, so a
#           later -P wins (e.g. -Pcompat.compileSdk=36 when platform 37 is not
#           installed, or --project-cache-dir <dir>)
#
# Steps:
#   1. Checks that the `gradle` in use is the case's compat.gradleVersion.
#   2. Generates the TurboModule Java spec with React Native codegen from the
#      repository's node_modules (as the React Native Gradle plugin would) into
#      ci/android-compat/build/<case>/codegen.
#   3. Runs compat.tasks with every case line passed as -P<key>=<value>.
#   4. Asserts the library's KSP selection (scripts/assert-ksp-selection.sh),
#      that the KSP plugin actually loaded is that version, that nothing was
#      written to <library>/schemas, and, when the case runs unit tests, the
#      JUnit results (scripts/assert-junit-results.sh).
#
# Requirements: JDK 17, ANDROID_HOME (or ANDROID_SDK_ROOT), node and the
# repository's node_modules (`yarn`).
#
# Environment:
#   GRADLE           Gradle executable (default: `gradle` on PATH; CI installs
#                    the case's version with gradle/actions/setup-gradle)
#   COMPAT_LIB_DIR   library module to build (default: <repo>/android)
#
# Output: ci/android-compat/build/<case>/gradle.log, the library outputs in
# ci/android-compat/build/<case>/lib (test results under
# lib/test-results/testDebugUnitTest).
#
# Exit codes:
#   0  Build and every assertion passed.
#   1  Usage error, failed build or failed assertion.

set -euo pipefail

usage() {
  sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//' >&2
}

if [[ $# -lt 1 ]]; then
  usage
  exit 1
fi
case_name="$1"
shift

repo="$(cd "$(dirname "$0")/.." && pwd)"
fixture="$repo/ci/android-compat"
case_file="$fixture/cases/$case_name.properties"
gradle_bin="${GRADLE:-gradle}"
lib_dir="$(cd "${COMPAT_LIB_DIR:-$repo/android}" && pwd)"
out_dir="$fixture/build/$case_name"
log="$out_dir/gradle.log"

if [[ ! -f "$case_file" ]]; then
  echo "FAIL: unknown case '$case_name' (no $case_file). Cases:" >&2
  ls "$fixture/cases" | sed -n 's/\.properties$//p' | sed 's/^/  /' >&2
  exit 1
fi

# Last value of a key in the case file (empty when absent).
prop() {
  sed -n "s/^$1=//p" "$case_file" | tail -n 1
}

# Every non-comment `key=value` line becomes -Pkey=value.
gradle_props=()
while IFS= read -r line || [[ -n "$line" ]]; do
  case "$line" in
    '' | '#'*) continue ;;
    *=*) gradle_props+=("-P$line") ;;
  esac
done <"$case_file"

expected_gradle="$(prop compat.gradleVersion)"
tasks="$(prop compat.tasks)"
expected_ksp="$(prop compat.expectedKsp)"
if [[ -z "$expected_gradle" || -z "$tasks" || -z "$expected_ksp" ]]; then
  echo "FAIL: $case_file needs compat.gradleVersion, compat.tasks and compat.expectedKsp" >&2
  exit 1
fi

echo "== android compat: $case_name"
echo "   library: $lib_dir"

# 1. Gradle version
actual_gradle="$("$gradle_bin" --version 2>/dev/null | sed -n 's/^Gradle //p' | head -n 1)"
if [[ "$actual_gradle" != "$expected_gradle" ]]; then
  echo "FAIL: $gradle_bin is Gradle '${actual_gradle:-?}', the case needs $expected_gradle (set GRADLE=<path>)" >&2
  exit 1
fi

# 2. Codegen (what the React Native Gradle plugin generates for a library)
rm -rf "$out_dir"
mkdir -p "$out_dir/codegen"
codegen_cli="$repo/node_modules/@react-native/codegen/lib/cli/combine/combine-js-to-schema-cli.js"
specs_cli="$repo/node_modules/react-native/scripts/generate-specs-cli.js"
for f in "$codegen_cli" "$specs_cli"; do
  [[ -f "$f" ]] || {
    echo "FAIL: $f not found; run \`yarn\` in $repo first" >&2
    exit 1
  }
done
read_codegen() {
  node -e 'const c=require(process.argv[1]).codegenConfig;process.stdout.write(String(process.argv[2].split(".").reduce((o,k)=>o&&o[k],c)||""))' "$repo/package.json" "$1"
}
library_name="$(read_codegen name)"
java_package="$(read_codegen android.javaPackageName)"
js_srcs="$(read_codegen jsSrcsDir)"
node "$codegen_cli" --platform android --libraryName "$library_name" \
  "$out_dir/codegen/schema.json" "$repo/$js_srcs"
node "$specs_cli" --platform android --libraryType modules \
  --schemaPath "$out_dir/codegen/schema.json" --outputDir "$out_dir/codegen" \
  --javaPackageName "$java_package" --libraryName "$library_name" >/dev/null
echo "   codegen: $(cd "$out_dir/codegen" && find java -name '*.java' | tr '\n' ' ')"

# 3. Build (schemas snapshot first: a consumer build must not touch them)
schemas_snapshot() {
  if [[ -d "$lib_dir/schemas" ]]; then
    (cd "$lib_dir/schemas" && find . -type f -print0 | sort -z | xargs -0 shasum -a 256)
  fi
}
schemas_before="$(schemas_snapshot)"

set +e
# shellcheck disable=SC2086 # compat.tasks is a space-separated task list
"$gradle_bin" -p "$fixture" --no-daemon --console=plain --stacktrace \
  "${gradle_props[@]}" \
  "-Pcompat.case=$case_name" \
  "-Pcompat.libDir=$lib_dir" \
  "-Pcompat.codegenDir=$out_dir/codegen/java" \
  "$@" $tasks 2>&1 | tee "$log"
gradle_status="${PIPESTATUS[0]}"
set -e

# 4. Assertions (the SELECT line is printed even when a later task fails)
failed=0
checks=()
for key in Agp Kgp BuiltInKotlin KspVia; do
  value="$(prop "compat.expected$key")"
  [[ -n "$value" ]] || continue
  case "$key" in
    Agp) checks+=("agp=$value") ;;
    Kgp) checks+=("kgp=$value") ;;
    BuiltInKotlin) checks+=("builtInKotlin=$value") ;;
    KspVia) checks+=("via=$value") ;;
  esac
done
echo "== KSP selection"
bash "$repo/scripts/assert-ksp-selection.sh" "$log" "$expected_ksp" ${checks[@]+"${checks[@]}"} || failed=1

if [[ "$gradle_status" -ne 0 ]]; then
  echo "FAIL: Gradle exited with $gradle_status (log: $log)" >&2
  exit 1
fi

echo "== Loaded KSP plugin"
loaded="$(grep -F '[android-compat] LOADED ksp=' "$log" || true)"
echo "${loaded:-<no LOADED line>}"
if [[ "$expected_ksp" != "(root)" && "$loaded" != *"symbol-processing-gradle-plugin-$expected_ksp.jar"* ]]; then
  echo "FAIL: the library build did not load symbol-processing-gradle-plugin-$expected_ksp.jar" >&2
  failed=1
fi

echo "== Room schemas untouched"
if [[ "$(schemas_snapshot)" != "$schemas_before" ]]; then
  echo "FAIL: the build wrote into $lib_dir/schemas (consumer builds must not export Room schemas)" >&2
  diff <(printf '%s\n' "$schemas_before") <(schemas_snapshot) >&2 || true
  failed=1
else
  echo "OK: $lib_dir/schemas unchanged"
fi

if [[ " $tasks " == *":testDebugUnitTest "* ]]; then
  echo "== JUnit results"
  bash "$repo/scripts/assert-junit-results.sh" "$out_dir/lib/test-results/testDebugUnitTest" \
    LocationDatabaseMigrationTest LocationStorageTest MotionGateTest MotionSessionTest || failed=1
fi

if [[ "$failed" -ne 0 ]]; then
  echo "FAIL: android compat $case_name" >&2
  exit 1
fi
echo "OK: android compat $case_name"
