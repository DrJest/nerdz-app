#!/usr/bin/env bash
# Builds the F-Droid flavour of the app (no Firebase, see tool/fdroid-prepare.sh) from the
# files of the checkout that git does not ignore, in a temporary copy: the checkout is not changed.
#
#   tool/fdroid-build.sh                          signed with android/key.properties
#   tool/fdroid-build.sh --key-properties FILE    signed with another key
#   tool/fdroid-build.sh --unsigned               unsigned, as the F-Droid build server makes it
#
# The version comes from pubspec.yaml (tool/version.sh). The APK is written to
# build/fdroid/eu.nerdz.app_<code>.apk, the name the F-Droid repository uses.
set -euo pipefail
cd "$(dirname "$0")/.."
source tool/flutter_env.sh

keyprops="android/key.properties"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --key-properties) keyprops="${2:?--key-properties needs a file}"; shift 2 ;;
    --unsigned) keyprops=""; shift ;;
    *) echo "usage: $0 [--key-properties FILE | --unsigned]" >&2; exit 2 ;;
  esac
done

fail() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }

read -r name code < <(tool/version.sh)
if [[ -n $keyprops ]]; then
  [[ -f $keyprops ]] || fail "$keyprops is missing (or pass --unsigned)"
  keyprops=$(realpath "$keyprops")
  grep -q '^storeFile=/' "$keyprops" || fail "$keyprops: storeFile must be an absolute path (the build runs in a copy)"
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git ls-files -z --cached --others --exclude-standard | xargs -0 cp --parents -t "$work"
[[ -n $keyprops ]] && cp "$keyprops" "$work/android/key.properties"

(
  cd "$work"
  tool/fdroid-prepare.sh
  flutter pub get
  flutter build apk --release --build-name="$name" --build-number="$code"
)

mkdir -p build/fdroid
out="build/fdroid/eu.nerdz.app_$code.apk"
cp "$work/build/app/outputs/flutter-apk/app-release.apk" "$out"
echo "F-Droid APK $name ($code)${keyprops:+, signed}: $out"
