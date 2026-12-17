#!/usr/bin/env bash
# Attaches files to the GitHub release of a tag, creating the release if needed:
#
#   GH_TOKEN=… tool/github-release.sh vX.Y.Z FILE...
#
# The notes are the changelog of the version (fastlane/…/changelogs/<10*CODE + 3>.txt, see
# "F-Droid" in the README), or GitHub's generated notes without it. Several jobs of the release
# workflow run it at the same time: if another one created the release first, it is used.
set -euo pipefail
cd "$(dirname "$0")/.."

tag="${1:?usage: $0 TAG FILE...}"
shift
(($# > 0)) || { echo "usage: $0 TAG FILE..." >&2; exit 2; }

if ! gh release view "$tag" >/dev/null 2>&1; then
  code=$(tool/version.sh | cut -d' ' -f2)
  notes="fastlane/metadata/android/en-US/changelogs/$((code * 10 + 3)).txt"
  if [[ -f $notes ]]; then
    args=(--notes-file "$notes")
  else
    args=(--generate-notes)
  fi
  # fails if another job created it in the meantime: then it exists
  gh release create "$tag" --verify-tag --title "$tag" "${args[@]}" ||
    gh release view "$tag" >/dev/null
fi
gh release upload "$tag" "$@" --clobber
