#!/usr/bin/env bash
# The version of the app, from pubspec.yaml (version: X.Y.Z+CODE).
#
#   tool/version.sh               prints "X.Y.Z CODE"
#   tool/version.sh --check X.Y.Z fails unless pubspec.yaml holds version X.Y.Z and its code,
#                                 MAJOR*1000000 + MINOR*1000 + PATCH (the release workflow runs it
#                                 on the tag: F-Droid reads the version from pubspec.yaml)
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "error: $*" >&2; exit 1; }

line=$(sed -n 's/^version: *//p' pubspec.yaml)
[[ $line =~ ^(([0-9]+)\.([0-9]+)\.([0-9]+))\+([0-9]+)$ ]] || fail "pubspec.yaml: the version must be X.Y.Z+CODE, not '$line'"
name=${BASH_REMATCH[1]} code=${BASH_REMATCH[5]}
want=$((10#${BASH_REMATCH[2]} * 1000000 + 10#${BASH_REMATCH[3]} * 1000 + 10#${BASH_REMATCH[4]}))
((code == want)) || fail "pubspec.yaml: the build number of $name must be $want, not $code"

case "${1:-}" in
  "") echo "$name $code" ;;
  --check)
    [[ ${2:-} == "$name" ]] || fail "pubspec.yaml has version $name, not ${2:-}: bump it before tagging v${2:-}"
    echo "pubspec.yaml: $name ($code)" ;;
  *) echo "usage: $0 [--check X.Y.Z]" >&2; exit 2 ;;
esac
