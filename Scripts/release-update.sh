#!/bin/bash
# Trägt ein gebautes Update in die Update-Liste für Sparkle ein (appcast.xml im Repository).
#
#   Scripts/package-app.sh                       # baut dist/Organizer-<Version>.dmg
#   Scripts/release-update.sh <Version> <Notizen.md>
#
# Signiert die DMG mit dem EdDSA-Schlüssel aus dem Schlüsselbund (Konto „de.pascallupo.Organizer“,
# angelegt mit Sparkles generate_keys) und fügt oben in appcast.xml einen Eintrag ein. Danach:
# appcast.xml committen und pushen, die DMG beim GitHub-Release v<Version> hochladen.
# Wichtig: CURRENT_PROJECT_VERSION (Build-Nummer) muss bei jeder Version steigen – Sparkle vergleicht sie.
set -euo pipefail

VERSION="${1:?Version angeben, z. B. 2.1}"
NOTES="${2:?Datei mit Release-Notizen (Markdown-Liste) angeben}"
PROJECT="$(cd "$(dirname "$0")/.." && pwd)"
DMG="$PROJECT/dist/Organizer-$VERSION.dmg"
APP="$PROJECT/build/Package/DerivedData/Build/Products/Release/Organizer.app"
SIGN_UPDATE="$(find "$PROJECT/build" -path "*/artifacts/sparkle/Sparkle/bin/sign_update" -type f | head -1)"

[ -f "$DMG" ] || { echo "Fehlt: $DMG (erst Scripts/package-app.sh)"; exit 1; }
[ -x "$SIGN_UPDATE" ] || { echo "sign_update nicht gefunden (Projekt einmal bauen, damit Sparkle geladen wird)"; exit 1; }
BUILT_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP/Contents/Info.plist")
[ "$BUILT_VERSION" = "$VERSION" ] || { echo "Gebaut ist $BUILT_VERSION, nicht $VERSION"; exit 1; }

SIGNATURE=$("$SIGN_UPDATE" --account de.pascallupo.Organizer "$DMG")
echo "Signiert: $SIGNATURE"

python3 - "$PROJECT/appcast.xml" "$VERSION" "$BUILD" "$SIGNATURE" "$NOTES" <<'PY'
import html, re, sys
from email.utils import formatdate
path, version, build, signature, notes_path = sys.argv[1:]

# Markdown-Liste → einfaches HTML für das Update-Fenster
items, paragraphs = [], []
for line in open(notes_path, encoding="utf-8").read().splitlines():
    line = line.strip()
    if not line:
        continue
    is_item = re.match(r"^[-*]\s+", line) is not None
    text = html.escape(re.sub(r"^[-*]\s+", "", line))
    text = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", text)
    text = re.sub(r"`(.+?)`", r"<code>\1</code>", text)
    (items if is_item else paragraphs).append(text)
body = "".join(f"<p>{p}</p>" for p in paragraphs) + ("<ul>" + "".join(f"<li>{i}</li>" for i in items) + "</ul>" if items else "")

url = f"https://github.com/Pascal12892/Organizer/releases/download/v{version}/Organizer-{version}.dmg"
item = f"""    <item>
      <title>Organizer {version}</title>
      <pubDate>{formatdate(localtime=False, usegmt=True)}</pubDate>
      <sparkle:version>{build}</sparkle:version>
      <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
      <description><![CDATA[{body}]]></description>
      <enclosure url="{url}" type="application/octet-stream" {signature} />
    </item>
"""

try:
    xml = open(path, encoding="utf-8").read()
except FileNotFoundError:
    xml = """<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Organizer</title>
    <link>https://github.com/Pascal12892/Organizer</link>
    <description>Updates für Organizer</description>
    <language>de</language>
  </channel>
</rss>
"""
if f"<sparkle:shortVersionString>{version}</sparkle:shortVersionString>" in xml:
    sys.exit(f"Version {version} steht schon in appcast.xml")
marker = "    <language>de</language>\n"
xml = xml.replace(marker, marker + item, 1)
open(path, "w", encoding="utf-8").write(xml)
print(f"appcast.xml: Organizer {version} (Build {build}) eingetragen")
PY
