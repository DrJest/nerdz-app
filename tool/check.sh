#!/usr/bin/env bash
# Every quality check of the app, run locally and in CI (.github/workflows/ci.yml).
#
#   tool/check.sh          format, analyzers, tests
#   tool/check.sh --fix    apply `dart fix` and the formatter first
#   tool/check.sh --build  also build the Android debug APK
set -euo pipefail
cd "$(dirname "$0")/.."
source tool/flutter_env.sh

fix=0
build=0
for arg in "$@"; do
  case "$arg" in
    --fix) fix=1 ;;
    --build) build=1 ;;
    *) echo "usage: $0 [--fix] [--build]" >&2; exit 2 ;;
  esac
done

step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }

step "dependencies"
flutter pub get

if [[ $fix == 1 ]]; then
  step "dart fix"
  dart fix --apply
  dart format lib test
fi

step "format (dart format)"
dart format --output=none --set-exit-if-changed lib test

step "analyzer (very_good_analysis, strict types)"
flutter analyze --fatal-infos --fatal-warnings

step "code metrics and rules (dart_code_linter)"
dart run dart_code_linter:metrics analyze lib test --fatal-style --fatal-warnings --fatal-performance

step "unused code and files (dart_code_linter)"
# lib/state/push_unifiedpush.dart is used only by the F-Droid build, in place of push.dart
unused_exclude='{/**.g.dart,/**.freezed.dart,**/push_unifiedpush.dart}'
dart run dart_code_linter:metrics check-unused-code lib --fatal-unused --exclude="$unused_exclude"
dart run dart_code_linter:metrics check-unused-files lib --fatal-unused --exclude="$unused_exclude"

step "unnecessary nullable parameters (dart_code_linter)"
dart run dart_code_linter:metrics check-unnecessary-nullable lib --fatal-found

step "tests"
flutter test --coverage

if [[ $build == 1 ]]; then
  step "Android debug build"
  flutter build apk --debug
fi

step "all checks passed"
