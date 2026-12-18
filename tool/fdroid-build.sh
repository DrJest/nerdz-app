#!/usr/bin/env bash
# Builds the F-Droid APKs, one per ABI, as F-Droid's build server does: `fdroid build` of the
# recipe (tool/fdroid-recipe.sh), in F-Droid's build server image, from /home/vagrant, so the
# source is in /home/vagrant/build/eu.nerdz.app and Flutter in /home/vagrant/build/srclib/flutter.
# The paths end up in the compiled code: in any other folder the APKs would differ from
# F-Droid's, and F-Droid could not publish our signed ones (reproducible builds).
#
#   tool/fdroid-build.sh           unsigned APKs in build/fdroid/unsigned/
#   tool/fdroid-build.sh --sign    also signed with the APK key, in build/fdroid/:
#                                  FDROID_APK_KEYSTORE (path) and FDROID_APK_PASSWORD
#
# It builds the commit of HEAD, as F-Droid builds the commit of a tag: uncommitted changes are
# not built. The APKs are named eu.nerdz.app_<version code>.apk.
set -euo pipefail
cd "$(dirname "$0")/.."

image=registry.gitlab.com/fdroid/fdroidserver:buildserver-trixie
sign=0
for arg in "$@"; do
  case "$arg" in
    --sign) sign=1 ;;
    *) echo "usage: $0 [--sign]" >&2; exit 2 ;;
  esac
done

fail() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }

if ((sign)); then
  keystore="${FDROID_APK_KEYSTORE:?the path of the APK keystore}"
  : "${FDROID_APK_PASSWORD:?the password of the APK keystore}"
  [[ -f $keystore ]] || fail "$keystore is missing"
fi
[[ -z $(git status --porcelain --untracked-files=no) ]] ||
  echo "warning: uncommitted changes are not built, only the commit of HEAD" >&2

read -r name code < <(tool/version.sh)
codes=("$((code * 10 + 1))" "$((code * 10 + 2))" "$((code * 10 + 3))")

work=$(mktemp -d)
# the image writes as root: remove its files from inside it
trap 'docker run --rm --entrypoint rm -v "$work:/work" "$image" -rf /work/out 2>/dev/null; rm -rf "$work"' EXIT
mkdir -p "$work/home/metadata" "$work/home/srclibs" "$work/out" "$work/keys"
tool/fdroid-recipe.sh --repo /src > "$work/home/metadata/eu.nerdz.app.yml"
printf 'RepoType: git\nRepo: https://github.com/flutter/flutter.git\n' > "$work/home/srclibs/flutter.yml"
printf 'sdk_path: /opt/android-sdk\n' > "$work/home/config.yml"
chmod 600 "$work/home/config.yml"
if ((sign)); then cp "$keystore" "$work/keys/apk.jks"; fi

cat > "$work/build.sh" <<'EOF'
#!/usr/bin/env bash
# runs in the image, as root
set -euo pipefail
source /etc/profile.d/bsenv.sh
git clone -q --depth 1 https://gitlab.com/fdroid/fdroidserver.git "$fdroidserver"
cp -a /work/home/. /home/vagrant/
chown -R vagrant:vagrant /home/vagrant
cd /home/vagrant
# /src belongs to whoever runs the script (on GitHub, the runner: uid 1001), not to vagrant:
# git refuses to clone a repository of another user. safe.directory in the system config, the
# one that every git command reads, also the ones fdroid starts and their subprocesses
git config --system --add safe.directory '*'
apps=()
for c in $CODES; do apps+=("eu.nerdz.app:$c"); done
runuser -u vagrant -- env HOME=/home/vagrant PATH="$fdroidserver:$PATH" PYTHONPATH="$fdroidserver:$fdroidserver/examples" \
  PYTHONUNBUFFERED=true ANDROID_HOME=/opt/android-sdk \
  fdroid build --verbose --no-tarball "${apps[@]}"
mkdir -p /work/out/unsigned
cp unsigned/eu.nerdz.app_*.apk /work/out/unsigned/
if [[ -f /work/keys/apk.jks ]]; then
  apksigner=$(ls -d /opt/android-sdk/build-tools/*/apksigner | sort -V | tail -1)
  # As F-Droid checks it: apksigcopier copies our signature onto its own unsigned build, which
  # must then be our APK byte for byte. So the layout of the APK stays as Gradle made it
  # (--alignment-preserved: it is already aligned, 16 KB pages included), and no v1 signature
  # (minSdk 24 does not need it, and apksigcopier rewrites its files with other ZIP flags).
  for apk in /work/out/unsigned/*.apk; do
    "$apksigner" sign --v1-signing-enabled false --alignment-preserved \
      --ks /work/keys/apk.jks --ks-key-alias nerdz-fdroid \
      --ks-pass env:FDROID_APK_PASSWORD --key-pass env:FDROID_APK_PASSWORD \
      --out "/work/out/$(basename "$apk")" "$apk"
  done
  rm -f /work/out/*.idsig
fi
chown -R "$OWNER" /work/out
EOF

echo "== F-Droid build of $name: ${codes[*]}"
docker run --rm -e CODES="${codes[*]}" -e OWNER="$(id -u):$(id -g)" -e FDROID_APK_PASSWORD \
  -v "$PWD:/src:ro" -v "$work:/work" "$image" bash /work/build.sh

mkdir -p build/fdroid/unsigned
rm -f build/fdroid/*.apk build/fdroid/unsigned/*.apk
cp "$work"/out/unsigned/*.apk build/fdroid/unsigned/
if ((sign)); then cp "$work"/out/*.apk build/fdroid/; fi
ls -l build/fdroid/unsigned/*.apk
if ((sign)); then ls -l build/fdroid/*.apk; fi
