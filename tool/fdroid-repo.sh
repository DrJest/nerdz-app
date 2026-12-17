#!/usr/bin/env bash
# Builds the F-Droid repository of https://fdroid.nerdz.eu/fdroid/repo: the signed APKs, with the
# index signed by the repository key. fdroidserver runs in Docker.
#
#   FDROID_REPO_KEYSTORE=~/nerdz-fdroid-repo.jks FDROID_REPO_PASSWORD=… \
#     tool/fdroid-repo.sh OUT_DIR APK...
#
# The APKs come from tool/fdroid-build.sh, signed with the APK key. OUT_DIR receives the repo/
# folder to serve as https://fdroid.nerdz.eu/fdroid/repo; its previous APKs, if any, stay in the repo
# (pass them again with the new one). The store listing comes from fastlane/metadata/android/.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }

image=registry.gitlab.com/fdroid/docker-executable-fdroidserver:master
out="${1:?usage: $0 OUT_DIR APK...}"
shift
(($# > 0)) || fail "no APK given"
keystore="${FDROID_REPO_KEYSTORE:?the path of the repository keystore}"
: "${FDROID_REPO_PASSWORD:?the password of the repository keystore}"
[[ -f $keystore ]] || fail "$keystore is missing"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/repo/icons" "$work/metadata/eu.nerdz.app" "$work/keys"
cp "$@" "$work/repo/"
cp "$keystore" "$work/keys/repo.jks"
cp android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png "$work/repo/icons/icon.png"
# the store listing, as fdroid update reads it for a binary repository
cp -r fastlane/metadata/android/. "$work/metadata/eu.nerdz.app/"
# the description of the app; the build recipe matters only to the F-Droid build server
sed '/^RepoType:/,$d' fdroid/metadata/eu.nerdz.app.yml > "$work/metadata/eu.nerdz.app.yml"

cat > "$work/config.yml" <<'EOF'
repo_url: https://fdroid.nerdz.eu/fdroid/repo
repo_name: NERDZ
repo_icon: icon.png
repo_description: >-
  The app of NERDZ, a community for people who love technology: part forum, part social
  network. Built from https://github.com/nerdzeu/nerdz-app and signed by NERDZ.
archive_older: 0
keystore: keys/repo.jks
repo_keyalias: nerdz-fdroid-repo
keystorepass: {env: FDROID_REPO_PASSWORD}
keypass: {env: FDROID_REPO_PASSWORD}
make_current_version_link: false
EOF
chmod 600 "$work/config.yml"

# as root, the user of the image: fdroidserver is in /home/vagrant, which only its owner (uid
# 1000) can enter, and the calling user may be another (as on GitHub's runners). The files are
# given back to the calling user afterwards.
docker run --rm -e FDROID_REPO_PASSWORD -v "$work:/repo" -w /repo "$image" update --pretty --use-date-from-apk
docker run --rm --entrypoint chown -v "$work:/repo" "$image" -R "$(id -u):$(id -g)" /repo

mkdir -p "$out"
rm -rf "$out/repo"
cp -r "$work/repo" "$out/repo"
echo "F-Droid repository: $out/repo"
