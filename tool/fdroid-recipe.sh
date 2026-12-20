#!/usr/bin/env bash
# Prints the F-Droid recipe (metadata/eu.nerdz.app.yml of fdroiddata) for the version in
# pubspec.yaml, built from a commit.
#
#   tool/fdroid-recipe.sh                    the commit of HEAD, the repository on GitHub
#   tool/fdroid-recipe.sh --commit HASH      another commit (a full hash: fdroiddata wants it)
#   tool/fdroid-recipe.sh --repo URL_OR_PATH another git repository (tool/fdroid-build.sh)
#
# One build per ABI, each with its own version code: 10*CODE + 1 (armeabi-v7a), 2 (arm64-v8a),
# 3 (x86_64), where CODE is the code of pubspec.yaml. A single --target-platform keeps the
# version code as given (Flutter adds 1000*ABI only with --split-per-abi), so the codes of the
# APKs grow with the version and never collide.
#
# The app shows the commit it was built from (Settings → About). The build reads it from the
# checkout (git rev-parse HEAD), not from the recipe, whose commit F-Droid's autoupdate may write
# as the tag name. Both builds check out the same commit, so the APKs stay the same.
#
# The builds are reproducible: F-Droid publishes the APKs signed by NERDZ, downloaded from the
# GitHub release of the tag (Binaries), when its own unsigned build matches them.
set -euo pipefail
cd "$(dirname "$0")/.."

commit=""
repo="https://github.com/nerdzeu/nerdz-app.git"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --commit) commit="${2:?--commit needs a hash}"; shift 2 ;;
    --repo) repo="${2:?--repo needs a URL or a path}"; shift 2 ;;
    *) echo "usage: $0 [--commit HASH] [--repo URL]" >&2; exit 2 ;;
  esac
done

read -r name code < <(tool/version.sh)
[[ -n $commit ]] || commit=$(git rev-parse HEAD)
[[ $commit =~ ^[0-9a-f]{40}$ ]] || { echo "error: the commit must be a full hash, not '$commit'" >&2; exit 1; }
# the Flutter of the release workflow, so that our builds and F-Droid's are the same
flutter=$(sed -n 's/^ *flutter-version: *//p' .github/workflows/release.yml | sort -u)
[[ $flutter =~ ^[0-9.]+$ ]] || { echo "error: release.yml must pin one flutter-version, not '$flutter'" >&2; exit 1; }

cat <<EOF
Categories:
  - Forum
  - Social Network
License: AGPL-3.0-or-later
AuthorName: NERDZ
WebSite: https://www.nerdz.eu
SourceCode: https://github.com/nerdzeu/nerdz-app
IssueTracker: https://github.com/nerdzeu/nerdz-app/issues

AutoName: NERDZ

RepoType: git
Repo: $repo
Binaries: https://github.com/nerdzeu/nerdz-app/releases/download/v%v/eu.nerdz.app_%c.apk

Builds:
EOF
n=0
for platform in android-arm android-arm64 android-x64; do
  n=$((n + 1))
  cat <<EOF
  - versionName: $name
    versionCode: $((code * 10 + n))
    commit: $commit
    output: build/app/outputs/flutter-apk/app-release.apk
    srclibs:
      - flutter@$flutter
    rm:
      - ios
      - linux
    prebuild:
      - tool/fdroid-prepare.sh
      - export PUB_CACHE=\$(pwd)/.pub-cache
      - \$\$flutter\$\$/bin/flutter config --no-analytics
      - \$\$flutter\$\$/bin/flutter pub get
    scandelete:
      - .pub-cache
    build:
      - export PUB_CACHE=\$(pwd)/.pub-cache
      - \$\$flutter\$\$/bin/flutter build apk --release --target-platform=$platform
        --build-name=\$\$VERSION\$\$ --build-number=\$\$VERCODE\$\$
        --dart-define=NERDZ_COMMIT=\$(git rev-parse HEAD)

EOF
done

cat <<EOF
AllowedAPKSigningKeys: c8f7e370803c782276e9bdeb1ba3f3ab22d8722971207da71097915434af47df

AutoUpdateMode: Version
UpdateCheckMode: Tags ^v[0-9.]+\$
VercodeOperation:
  - 10*%c + 1
  - 10*%c + 2
  - 10*%c + 3
UpdateCheckData: pubspec.yaml|version:\s.+\+(\d+)|.|version:\s(.+)\+
CurrentVersion: $name
CurrentVersionCode: $((code * 10 + 3))
EOF
