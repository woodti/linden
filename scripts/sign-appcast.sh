#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${VERSION:?Set VERSION}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
archive="Linden-$VERSION-arm64.dmg"
tools=".build/artifacts/sparkle/Sparkle/bin"
account="app.woodti.linden"
[[ "$(cat Resources/SparklePublicKey.txt)" == "$("$tools/generate_keys" --account "$account" -p)" ]]
xcrun stapler validate "dist/$archive"
codesign --verify --strict "dist/$archive"
signer=("$tools/sign_update" --account "$account")
signature="$("${signer[@]}" -p "dist/$archive")"
"${signer[@]}" --verify "dist/$archive" "$signature"
length="$(stat -f %z "dist/$archive")"
url="https://github.com/woodti/linden/releases/download/v$VERSION/$archive"
cat >dist/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>林登思维导图</title>
    <sparkle:bundleIdentifier>$account</sparkle:bundleIdentifier>
    <item>
      <title>Linden $VERSION</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$VERSION</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
      <enclosure url="$url" length="$length" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
XML
"${signer[@]}" dist/appcast.xml
"${signer[@]}" --verify dist/appcast.xml
xmllint --noout dist/appcast.xml
