#!/usr/bin/env bash
# Turns this checkout into the F-Droid flavour of the app: no Firebase. The push
# notifications come through UnifiedPush, from the distributor installed on the device (ntfy,
# for instance); without one the app checks for new notifications every 15 minutes in
# background, and shows them live while it is open.
#
#   tool/fdroid-prepare.sh
#
# It changes the files in place: run it on a clean checkout used only for the build, as the
# F-Droid build server (metadata/eu.nerdz.app.yml, prebuild) and tool/fdroid-build.sh do.
#   - lib/state/push_unifiedpush.dart replaces lib/state/push.dart;
#   - the firebase_* packages leave pubspec.yaml (pubspec.lock follows at the next pub get);
#   - the Firebase settings leave the Android manifest;
#   - release builds without android/key.properties are unsigned, not signed with the debug key.
set -euo pipefail
cd "$(dirname "$0")/.."

cp lib/state/push_unifiedpush.dart lib/state/push.dart
sed -i '/^  firebase_[a-z_]*:/d' pubspec.yaml
# the <meta-data> entries of com.google.firebase: three lines each
sed -i '/<meta-data$/{N;/com\.google\.firebase/{N;d}}' android/app/src/main/AndroidManifest.xml
# without android/key.properties the APK stays unsigned, for F-Droid to sign, instead of
# being signed with the debug key
sed -i 's/signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")/signingConfigs.findByName("release")/' \
  android/app/build.gradle.kts
grep -q 'signingConfig = signingConfigs.findByName("release")$' android/app/build.gradle.kts ||
  { echo "fdroid-prepare: the release signing of android/app/build.gradle.kts changed" >&2; exit 1; }

# imports, packages and Android settings, not the comments that name it
left=$(grep -rnE 'package:firebase_|^  firebase_|com\.google\.firebase' pubspec.yaml lib android/app/src || true)
if [[ -n $left ]]; then
  echo "$left" >&2
  echo "fdroid-prepare: Firebase is still referenced" >&2
  exit 1
fi
echo "fdroid-prepare: Firebase removed"
