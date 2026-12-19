#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.7.0}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 2
mkdir -p Resources docs dist
swift scripts/make-icon.swift
swift build -c release --arch arm64
bin="$(swift build -c release --arch arm64 --show-bin-path)"
scripts/test-cli.sh "$bin/LindenCLI"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/Linden.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
mkdir -p "$contents/Helpers"
cp "$bin/LindenCLI" "$contents/Helpers/linden"
cp "$bin/Linden" "$contents/MacOS/"
cp -R Resources/{AppIcon.icns,zh-Hans.lproj,en.lproj} "$contents/Resources/"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist.template > "$contents/Info.plist"
identity="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)}"
identity="${identity:--}"
sign=(codesign --force --options runtime --sign "$identity")
if [[ "${RELEASE:-0}" == 1 ]]; then
  [[ "$identity" != "-" ]]
  : "${NOTARY_PROFILE:?}"
  sign+=(--timestamp)
else
  sign+=(--timestamp=none)
fi
sparkle="$PWD/.build/artifacts/sparkle/Sparkle"
account="app.woodti.linden"
feed="${APPCAST_URL:-https://raw.githubusercontent.com/woodti/linden/main/appcast.xml}"
[[ "$feed" == https://* ]]
public_key="$(cat Resources/SparklePublicKey.txt)"
if [[ "${RELEASE:-0}" == 1 ]]; then
  [[ "$public_key" == "$("$sparkle/bin/generate_keys" --account "$account" -p)" ]]
fi
plutil -insert SUFeedURL -string "$feed" "$contents/Info.plist"
plutil -insert SUPublicEDKey -string "$public_key" "$contents/Info.plist"
for key in SUEnableAutomaticChecks SUAutomaticallyUpdate SUVerifyUpdateBeforeExtraction SURequireSignedFeed SURequireFeedBundleIdentifier; do
  plutil -insert "$key" -bool YES "$contents/Info.plist"
done
plutil -insert SUScheduledCheckInterval -integer 86400 "$contents/Info.plist"
cp .build/checkouts/SwiftTerm/LICENSE "$contents/Resources/SwiftTerm-LICENSE.txt"
cp "$sparkle/LICENSE" "$contents/Resources/Sparkle-LICENSE.txt"
mkdir -p "$contents/Frameworks"
framework="$contents/Frameworks/Sparkle.framework"
ditto "$bin/Sparkle.framework" "$framework"
exe="$contents/MacOS/Linden"
while read -r path; do
  install_name_tool -delete_rpath "$path" "$exe"
done < <(otool -l "$exe" | awk '/cmd LC_RPATH/{getline; getline; if ($2 ~ /^\//) print $2}')
install_name_tool -add_rpath @executable_path/../Frameworks "$exe"
for item in "$framework"/Versions/Current/XPCServices/*.xpc "$framework"/Versions/Current/{Autoupdate,Updater.app} "$framework"; do
  "${sign[@]}" "$item"
done

notarize() {
  local input="$1" target="$2" label="$3"
  xcrun notarytool submit "$input" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json >"dist/$label-notary.json"
  plutil -extract status raw "dist/$label-notary.json" | grep -qx Accepted
  xcrun stapler staple "$target"
  xcrun stapler validate "$target"
}
plutil -lint "$contents/Info.plist"
"${sign[@]}" "$contents/Helpers/linden"
"${sign[@]}" "$app"
codesign --verify --strict --deep "$app"
if [[ "${RELEASE:-0}" == 1 ]]; then
  ditto -c -k --keepParent "$app" "$stage/App.zip"
  notarize "$stage/App.zip" "$app" app
fi
if [[ -e dist/Linden.app ]]; then mv dist/Linden.app "$stage/previous.app"; fi
ditto "$app" dist/Linden.app
if [[ "${BUILD_DMG:-1}" == 1 ]]; then
  mkdir "$stage/disk"
  mv "$app" "$stage/disk/"
  ln -s /Applications "$stage/disk/Applications"
  dmg="$PWD/dist/Linden-$VERSION-arm64.dmg"
  hdiutil create -quiet -volname "Linden $VERSION" -srcfolder "$stage/disk" -format UDZO -ov "$dmg"
  "${sign[@]}" "$dmg"
  if [[ "${RELEASE:-0}" == 1 ]]; then
    notarize "$dmg" "$dmg" dmg
    VERSION="$VERSION" scripts/sign-appcast.sh
  fi
  shasum -a 256 "$dmg"
fi
