#!/usr/bin/env bash
#
# assert-ksp-selection.sh
#
# Checks the KSP version the library's android/build.gradle selected, from the
# lifecycle line its buildscript prints while Gradle configures the module:
#
#   [BackgroundLocation] SELECT agp=<agp> kgp=<kgp> (<source>) builtInKotlin=<bool> ksp=<ksp> via <reason>
#
# Used by scripts/run-android-compat.sh (CI job `android compat (<case>)`).
#
# Usage:
#   ./scripts/assert-ksp-selection.sh <gradle log> <expected ksp> [<check> ...]
#
#   <expected ksp>  exact value of the `ksp=` token, e.g. 2.3.14 or
#                   2.0.21-1.0.28 ("(root)" when the root build loads KSP)
#   <check>         optional, any of:
#                     agp=<version>         exact `agp=` token
#                     kgp=<version>         exact `kgp=` token (the loaded KGP)
#                     builtInKotlin=<bool>  exact `builtInKotlin=` token
#                     via=<prefix>          the reason after " via " starts with <prefix>
#
# Fails when the log has no SELECT line or more than one (the module is
# configured once per build), or when a token differs. Matching is on whole
# tokens, so a version that only appears inside the reason text (Expo's
# rootProject.ext.kspVersion, for example) never satisfies `ksp=`.
#
# Exit codes:
#   0  The selection matches.
#   1  Usage error, no or several SELECT lines, or a mismatch.

set -euo pipefail

usage() {
  sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//' >&2
}

if [[ $# -lt 2 ]]; then
  usage
  exit 1
fi

log="$1"
expected_ksp="$2"
shift 2

if [[ ! -f "$log" ]]; then
  echo "FAIL: Gradle log not found: $log" >&2
  exit 1
fi

marker='[BackgroundLocation] SELECT '
lines="$(grep -F -- "$marker" "$log" || true)"
count=0
[[ -n "$lines" ]] && count="$(printf '%s\n' "$lines" | wc -l | tr -d ' ')"
if [[ "$count" -ne 1 ]]; then
  echo "FAIL: expected exactly one '${marker}' line in $log, found $count" >&2
  [[ -n "$lines" ]] && printf '%s\n' "$lines" >&2
  exit 1
fi

line="${lines#*"$marker"}"
echo "$marker$line"

# Value of a whitespace-delimited `name=value` token, before the " via " reason.
head_part="${line%% via *}"
read -r -a head_tokens <<<"$head_part"
token() {
  local name="$1" t
  for t in "${head_tokens[@]}"; do
    if [[ "$t" == "$name="* ]]; then
      printf '%s' "${t#"$name="}"
      return 0
    fi
  done
  return 1
}
reason=""
[[ "$line" == *" via "* ]] && reason="${line#* via }"

failures=0
check_token() {
  local name="$1" want="$2" got
  got="$(token "$name" || true)"
  if [[ "$got" != "$want" ]]; then
    echo "FAIL: $name=${got:-<missing>}, expected $name=$want" >&2
    failures=$((failures + 1))
  fi
}

check_token ksp "$expected_ksp"
for check in "$@"; do
  case "$check" in
    agp=* | kgp=* | builtInKotlin=*)
      check_token "${check%%=*}" "${check#*=}"
      ;;
    via=*)
      want="${check#via=}"
      if [[ "$reason" != "$want"* ]]; then
        echo "FAIL: reason '${reason:-<missing>}' does not start with '$want'" >&2
        failures=$((failures + 1))
      fi
      ;;
    *)
      echo "FAIL: unknown check '$check'" >&2
      usage
      exit 1
      ;;
  esac
done

if [[ "$failures" -gt 0 ]]; then
  exit 1
fi
echo "OK: KSP selection ksp=$expected_ksp${*:+ ($*)}"
