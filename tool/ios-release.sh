#!/usr/bin/env bash
# Builds the signed iOS app (.ipa) to upload to App Store Connect. Needs macOS with Xcode.
#
#   tool/ios-release.sh --profile FILE    the App Store provisioning profile (.mobileprovision)
#                       --defines FILE    another --dart-define-from-file than release.json
#
# The certificate of the profile (Apple Distribution) and its private key must be in the
# keychain. The defines are those of tool/release.sh, but Firebase has another FCM_API_KEY and
# FCM_APP_ID for its iOS app.
#
# The version and the build number come from pubspec.yaml (tool/version.sh): App Store Connect
# refuses a build number it has already seen, so each upload needs a new version.
set -euo pipefail
cd "$(dirname "$0")/.."
source tool/flutter_env.sh

bundle_id=eu.nerdz.app
profile=""
defines="release.json"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile) profile="${2:?--profile needs a file}"; shift 2 ;;
    --defines) defines="${2:?--defines needs a file}"; shift 2 ;;
    *) echo "usage: $0 --profile FILE [--defines FILE]" >&2; exit 2 ;;
  esac
done

fail() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }

[[ -f $profile ]] || fail "the provisioning profile is missing: --profile FILE"
[[ -f $defines ]] || fail "$defines is missing: copy release.example.json and fill it in"
grep -q '"NERDZ_CLIENT_ID"' "$defines" || fail "$defines has no NERDZ_CLIENT_ID"

numbers=$(tool/version.sh)
read -r version code <<< "$numbers"

tmp=$(mktemp -d)
# ios/Flutter/Release.xcconfig includes it when it exists: it must not outlive this build
signing=ios/Flutter/Signing.xcconfig
trap 'rm -rf "$tmp" "$signing"' EXIT

step "provisioning profile"
security cms -D -i "$profile" > "$tmp/profile.plist"
value() { /usr/libexec/PlistBuddy -c "Print :$1" "$tmp/profile.plist" 2>/dev/null; }
team=$(value TeamIdentifier:0) || fail "$profile has no team"
uuid=$(value UUID) || fail "$profile has no UUID"
app=$(value Entitlements:application-identifier) || fail "$profile has no app"
[[ $app == *".$bundle_id" ]] || fail "$profile is for $app, not for $bundle_id"
if value ProvisionedDevices >/dev/null; then
  fail "$profile is for registered devices: create one of type App Store Connect"
fi
value Entitlements:aps-environment >/dev/null ||
  fail "$profile has no push notifications: enable them for the App ID, then create the profile again"
echo "$(value Name), team $team, expires $(value ExpirationDate)"

profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$profiles"
cp "$profile" "$profiles/$uuid.mobileprovision"

# Only for the Runner target: on the command line of xcodebuild these settings would reach the
# Swift packages of the plugins too, which refuse a provisioning profile.
cat > "$signing" <<XCCONFIG
CODE_SIGN_STYLE = Manual
DEVELOPMENT_TEAM = $team
CODE_SIGN_IDENTITY[sdk=iphoneos*] = Apple Distribution
PROVISIONING_PROFILE_SPECIFIER = $uuid
CODE_SIGN_ENTITLEMENTS = Runner/Release.entitlements
XCCONFIG

cat > "$tmp/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>teamID</key>
	<string>$team</string>
	<key>signingStyle</key>
	<string>manual</string>
	<key>signingCertificate</key>
	<string>Apple Distribution</string>
	<key>provisioningProfiles</key>
	<dict>
		<key>$bundle_id</key>
		<string>$uuid</string>
	</dict>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
	<key>uploadSymbols</key>
	<true/>
</dict>
</plist>
PLIST

step "iOS app $version ($code)"
rm -rf build/ios/ipa
flutter build ipa --release \
  --build-name="$version" --build-number="$code" \
  --export-options-plist="$tmp/ExportOptions.plist" \
  --dart-define-from-file="$defines" \
  --dart-define=NERDZ_COMMIT="$(git rev-parse HEAD)"

# flutter build ipa succeeds even when Xcode archives the app but cannot export the .ipa
ipas=(build/ios/ipa/*.ipa)
[[ -f ${ipas[0]} ]] || fail "Xcode did not export the .ipa: see its errors above"

step "done: ${ipas[0]}"
