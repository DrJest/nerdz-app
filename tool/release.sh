#!/usr/bin/env bash
# Builds the signed Android App Bundle (.aab) to upload to Google Play.
#
#   tool/release.sh                        version from pubspec.yaml, defines from release.json
#   tool/release.sh --version 1.2.3       override the version (CI passes the tag)
#   tool/release.sh --defines FILE        another --dart-define-from-file
#   tool/release.sh --skip-checks         don't run tool/check.sh first
#
# Needs android/key.properties (the upload key, see the README) and a defines file with the
# production NERDZ_CLIENT_ID and, for push notifications, the FCM_* values: see
# release.example.json.
#
# The commit of HEAD goes into the app (Settings → About), with a link to its source code.
#
# The version code is derived from the version, MAJOR*1000000 + MINOR*1000 + PATCH, so it grows
# whenever the version does and every build of one version gets the same code: Play refuses a
# code it has already seen, so each upload needs a new version.
set -euo pipefail
cd "$(dirname "$0")/.."
source tool/flutter_env.sh

version=""
defines="release.json"
checks=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) version="${2:?--version needs a value}"; shift 2 ;;
    --defines) defines="${2:?--defines needs a file}"; shift 2 ;;
    --skip-checks) checks=0; shift ;;
    *) echo "usage: $0 [--version X.Y.Z] [--defines FILE] [--skip-checks]" >&2; exit 2 ;;
  esac
done

fail() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }

[[ -f android/key.properties ]] ||
  fail "android/key.properties is missing: without it the bundle would be signed with the debug key"
[[ -f "$defines" ]] || fail "$defines is missing: copy release.example.json and fill it in"
grep -q '"NERDZ_CLIENT_ID"' "$defines" || fail "$defines has no NERDZ_CLIENT_ID"

if [[ -z $version ]]; then
  version=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
fi
[[ $version =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] || fail "the version must be MAJOR.MINOR.PATCH, not '$version'"
major=${BASH_REMATCH[1]} minor=${BASH_REMATCH[2]} patch=${BASH_REMATCH[3]}
((minor < 1000 && patch < 1000)) || fail "MINOR and PATCH must be below 1000"
code=$((10#$major * 1000000 + 10#$minor * 1000 + 10#$patch))

if [[ $checks == 1 ]]; then
  tool/check.sh
fi

step "Android App Bundle $version ($code)"
flutter build appbundle --release \
  --build-name="$version" --build-number="$code" \
  --dart-define-from-file="$defines" \
  --dart-define=NERDZ_COMMIT="$(git rev-parse HEAD)"

aab=build/app/outputs/bundle/release/app-release.aab
step "signature"
keytool -printcert -jarfile "$aab" | grep -E 'Owner|SHA256:' | head -2
if keytool -printcert -jarfile "$aab" | grep -q 'CN=Android Debug'; then
  fail "$aab is signed with the debug key"
fi

step "done: $aab"
