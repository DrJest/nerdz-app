#!/usr/bin/env bash
# Builds the Linux app and packs it for the GitHub release:
# build/linux/nerdz-<version>-linux-x64.tar.gz, with the app (nerdz/), its desktop entry and
# icon, and install.sh, which installs it for the current user (in ~/.local, no root):
#
#   tar xf nerdz-1.0.6-linux-x64.tar.gz && nerdz/install.sh
#
# The app needs GTK 3, WebKitGTK 4.1 (the login page), GStreamer with its "good" plugins (the
# videos: without them they only open in the browser; gst-libav for the ones of other hosts) and a keyring (Secret Service) at run time.
set -euo pipefail
cd "$(dirname "$0")/.."
source tool/flutter_env.sh

read -r name code < <(tool/version.sh)
# the commit of HEAD goes into the app: Settings → About links its source code
flutter build linux --release --build-name="$name" --build-number="$code" \
  --dart-define=NERDZ_COMMIT="$(git rev-parse HEAD)"

out=build/linux/package
rm -rf "$out"
mkdir -p "$out/nerdz"
cp -R build/linux/x64/release/bundle/. "$out/nerdz/"
cp android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png "$out/nerdz/eu.nerdz.app.png"
cat > "$out/nerdz/eu.nerdz.app.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=NERDZ
Comment=A community for people who love technology: part forum, part social network
Exec=nerdz
Icon=eu.nerdz.app
Terminal=false
Categories=Network;Chat;
StartupWMClass=eu.nerdz.app
EOF
cat > "$out/nerdz/install.sh" <<'EOF'
#!/bin/sh
# Installs NERDZ for the current user: the app in ~/.local/opt/nerdz, a link in ~/.local/bin,
# the menu entry and the icon. Run it again to update; remove those paths to uninstall.
set -eu
src=$(cd "$(dirname "$0")" && pwd)
data=${XDG_DATA_HOME:-$HOME/.local/share}
dest=$HOME/.local/opt/nerdz
if [ "$src" != "$dest" ]; then
  rm -rf "$dest"
  mkdir -p "$dest"
  cp -R "$src/." "$dest/"
fi
mkdir -p "$HOME/.local/bin" "$data/applications" "$data/icons/hicolor/192x192/apps"
ln -sf "$dest/nerdz" "$HOME/.local/bin/nerdz"
cp "$dest/eu.nerdz.app.png" "$data/icons/hicolor/192x192/apps/eu.nerdz.app.png"
sed "s|^Exec=.*|Exec=$dest/nerdz|" "$dest/eu.nerdz.app.desktop" > "$data/applications/eu.nerdz.app.desktop"
command -v update-desktop-database >/dev/null && update-desktop-database "$data/applications" || true
echo "NERDZ installed in $dest: find it in the applications menu, or run nerdz"
EOF
chmod +x "$out/nerdz/install.sh"

tarball="build/linux/nerdz-$name-linux-x64.tar.gz"
tar -C "$out" --owner=0 --group=0 -czf "$tarball" nerdz
echo "Linux package $name ($code): $tarball"
