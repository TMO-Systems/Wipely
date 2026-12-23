#!/usr/bin/env bash
#
# scripts/release.sh
# Baut aus dem letzten Xcode-Archive ein signiertes, notarisiertes,
# stapled DMG und generiert einen Appcast.xml-Eintrag mit EdDSA-
# Signatur für Sparkle.
#
# VORAUSSETZUNGEN (einmalig)
#   1. In Xcode: Product → Scheme → Edit Scheme… → Archive →
#      Build Configuration: Release
#   2. Notarization-Credentials im Keychain speichern:
#        xcrun notarytool store-credentials "WIPELY_NOTARY" \
#          --apple-id "mail@apple-id" --team-id 58F5KGXBWA \
#          --password "app-specific-password"
#   3. Xcode hat mindestens einmal das Projekt mit dem Sparkle-SPM-
#      Paket gebaut (damit `sign_update` im DerivedData-Ordner liegt).
#
# PRO RELEASE
#   1. Xcode → Product → Archive
#   2. Organizer schließt sich, oder Fenster einfach schließen
#   3. scripts/release.sh <version> <build>
#   4. DMG + Appcast-Eintrag liegen in build/
#   5. Beides auf wipely.tmo-systems.de/ hochladen,
#      appcast-entry.xml in appcast.xml einfügen
#
# USAGE
#   scripts/release.sh 1.0 1      → build/Wipely-1.0-b1.dmg
#   scripts/release.sh 1.1 3 ~/Library/Developer/Xcode/Archives/2026-04-24/Wipely-2026-04-24.xcarchive
#

set -euo pipefail

# ---------- Konfiguration (projekt-spezifisch) ------------------------------

APP_NAME="Wipely"
BUNDLE_ID="de.jeskekox.Wipely"
TEAM_ID="58F5KGXBWA"
NOTARY_KEYCHAIN_PROFILE="WIPELY_NOTARY"
DOWNLOAD_BASE_URL="https://wipely.tmo-systems.de"


# ---------- Args ------------------------------------------------------------

VERSION="${1:-}"
BUILD="${2:-}"
ARCHIVE_PATH="${3:-}"

if [ -z "$VERSION" ] || [ -z "$BUILD" ]; then
  echo "Usage: $0 <version> <build> [archive-path]"
  echo "Example: $0 1.0 1"
  exit 1
fi


# ---------- Paths -----------------------------------------------------------

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# Build-Output BEWUSST außerhalb des iCloud-Drive-Verzeichnisses
# (~/Documents/ wird von iCloud gesynct → File-Provider schreibt
# com.apple.FinderInfo-xattrs auf alle Build-Artefakte, und die
# brechen `codesign` mit "resource fork or similar detritus not
# allowed"). ~/Library/Caches ist der macOS-Standard für Build-
# Caches und wird nie synchronisiert.
BUILD_DIR="$HOME/Library/Caches/de.jeskekox.Wipely/build"
EXPORT_DIR="$BUILD_DIR/export"
TEMP_DMG_DIR="$BUILD_DIR/dmg-stage"

# Finales DMG + Appcast-Fragment wandern nach dem Durchlauf in das
# Projekt-Verzeichnis zurück, damit man sie wie gewohnt in build/
# findet (die Dateien werden einmalig hochgeladen, sind nicht mehr
# unter iCloud-Beobachtung und machen daher kein detritus).
OUT_DIR="$PROJECT_ROOT/build"

# Build-Nummer im Dateinamen: VERSION bleibt bei Hotfixes gleich (z. B. 1.0),
# sonst würde jedes Release das vorige DMG überschreiben.
DMG_NAME="${APP_NAME}-${VERSION}-b${BUILD}.dmg"
DMG_PATH="$BUILD_DIR/$DMG_NAME"
APPCAST_ENTRY="$BUILD_DIR/appcast-entry.xml"

mkdir -p "$BUILD_DIR" "$OUT_DIR"


# ---------- 1. Archiv ermitteln --------------------------------------------

if [ -z "$ARCHIVE_PATH" ]; then
  ARCHIVE_PATH=$(ls -td ~/Library/Developer/Xcode/Archives/*/*.xcarchive 2>/dev/null | head -1)
  echo "→ Using most recent archive: $ARCHIVE_PATH"
fi

if [ ! -d "$ARCHIVE_PATH" ]; then
  echo "❌ Archive not found at: $ARCHIVE_PATH"
  echo "   Run Xcode → Product → Archive first."
  exit 1
fi


# ---------- 2. Export-Options-Plist schreiben ------------------------------

# Developer-ID-signed Distribution. Automatic signing → Xcode sucht sich
# das richtige Developer-ID-Application-Zertifikat aus dem Keychain.
cat > "$BUILD_DIR/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>developer-id</string>
    <key>teamID</key>
    <string>$TEAM_ID</string>
    <key>signingStyle</key>
    <string>automatic</string>
</dict>
</plist>
EOF


# ---------- 3. App aus Archive exportieren ---------------------------------

rm -rf "$EXPORT_DIR"
echo "→ Exporting signed .app from archive…"
# `-allowProvisioningUpdates` ist Pflicht, sobald wir Capabilities ändern
# (z.B. iCloud-Container-IDs). Ohne das Flag verweigert xcodebuild den
# Export mit „No profiles for 'BUNDLE_ID' were found", auch wenn Auto-
# Signing in Xcode-GUI sauber läuft. Das Flag ist non-interaktiv und
# nutzt die in Xcode hinterlegten Apple-ID-Credentials.
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$BUILD_DIR/ExportOptions.plist" \
  -allowProvisioningUpdates \
  > "$BUILD_DIR/export.log" 2>&1

APP_PATH="$EXPORT_DIR/$APP_NAME.app"
if [ ! -d "$APP_PATH" ]; then
  echo "❌ App not exported. See $BUILD_DIR/export.log"
  exit 1
fi


# ---------- 3a. Info.plist: Sparkle-Keys patchen ---------------------------
#
# Xcode's GENERATE_INFOPLIST_FILE + INFOPLIST_KEY_<Name> unterstützt nur
# Apple-bekannte Info.plist-Keys. Custom-Keys wie `SUFeedURL` und
# `SUPublicEDKey` (Sparkle) werden ignoriert. Statt eine separate
# Info.plist einzuchecken, patchen wir diese Schlüssel hier per
# `plutil` direkt in der exportierten .app nach. Anschließend müssen
# wir das Bundle neu signieren — ein Info.plist-Edit macht die
# Codesignatur sonst invalide, und die Notarization würde scheitern.

INFO_PLIST="$APP_PATH/Contents/Info.plist"

echo "→ Patching Sparkle keys into Info.plist…"
plutil -replace SUFeedURL \
  -string "https://wipely.tmo-systems.de/appcast.xml" \
  "$INFO_PLIST"
plutil -replace SUPublicEDKey \
  -string "/hGJ6EiMwV6/W/GmTe07aqjdR/QoIvHPKAs5GhQhmDw=" \
  "$INFO_PLIST"
plutil -replace SUEnableAutomaticChecks -bool YES "$INFO_PLIST"
plutil -replace SUScheduledCheckInterval -integer 86400 "$INFO_PLIST"
plutil -replace SUAutomaticallyUpdate -bool NO "$INFO_PLIST"

# Re-sign. Wir signieren NUR die Haupt-App (nicht --deep), weil die
# Frameworks + Sparkle-XPC-Services bereits gültig aus dem Archive
# kommen und die Info.plist-Änderung ausschließlich das Outer-Bundle
# betrifft. `xattr -cr` vorher, weil sonst "resource fork, Finder
# information, or similar detritus not allowed" auftaucht (extended
# attributes, die Spotlight/Finder manchmal auf exportierte Bundles
# schreiben).
echo "→ Cleaning extended attributes + re-signing app bundle…"
xattr -cr "$APP_PATH"
codesign --force --sign "Developer ID Application: Jeske & Kox GbR ($TEAM_ID)" \
  --options runtime \
  --timestamp \
  "$APP_PATH" 2>&1 | tail -5


# ---------- 4. DMG bauen ----------------------------------------------------

echo "→ Building DMG…"
rm -f "$DMG_PATH"
rm -rf "$TEMP_DMG_DIR"
mkdir -p "$TEMP_DMG_DIR"

# Die .app und ein Applications-Symlink ins Staging-Verzeichnis,
# sodass im geöffneten DMG per Drag & Drop installiert werden kann.
cp -R "$APP_PATH" "$TEMP_DMG_DIR/"
ln -s /Applications "$TEMP_DMG_DIR/Applications"

# UDZO = komprimiertes, read-only Format. Standard für Distribution.
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$TEMP_DMG_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH" > /dev/null

rm -rf "$TEMP_DMG_DIR"


# ---------- 5. DMG notarisieren --------------------------------------------

echo "→ Submitting DMG to Apple Notary Service (this can take 2–10 min)…"
xcrun notarytool submit "$DMG_PATH" \
  --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" \
  --wait


# ---------- 6. Notary-Ticket stapeln ---------------------------------------

# Ohne stapler würde Gatekeeper bei Offline-Installationen
# „cannot verify" zeigen. Staple hängt das Ticket an die DMG.
echo "→ Stapling notary ticket to DMG…"
xcrun stapler staple "$DMG_PATH"

# ---------- 6a. Post-Notarization-Verifikation -----------------------------
#
# Enterprise-Audit-Anforderung A4. WICHTIG: DMG selbst ist nicht
# code-signed (Apple-Standard für Direct-Distribution-DMGs), trägt
# nur das Notary-Ticket via Stapler. Daher prüfen wir BEIDES separat:
#   1. `stapler validate` — Notary-Ticket korrekt angeheftet
#   2. `spctl --assess` auf die App INNERHALB des DMG — die ist
#      Developer-ID-signiert + notarisiert
echo "→ Verifying notary staple on DMG…"
xcrun stapler validate "$DMG_PATH" > /dev/null 2>&1 || {
    echo "❌ Notary-Staple auf DMG ungültig — Stapler-Schritt war kaputt."
    exit 1
}
echo "  Stapler OK"

echo "→ Verifying app signature inside DMG (Gatekeeper-Simulation)…"
MOUNT_POINT="/tmp/wipely-verify-$$"
mkdir -p "$MOUNT_POINT"
hdiutil attach -nobrowse -quiet "$DMG_PATH" -mountpoint "$MOUNT_POINT"
VERIFY_RESULT=$(spctl --assess --type execute --verbose \
  "$MOUNT_POINT/$APP_NAME.app" 2>&1)
hdiutil detach -quiet "$MOUNT_POINT"
rmdir "$MOUNT_POINT" 2>/dev/null
echo "  $VERIFY_RESULT"
if ! echo "$VERIFY_RESULT" | grep -q "Notarized Developer ID"; then
    echo "❌ Gatekeeper-Verifikation gescheitert. DMG NICHT verteilen."
    exit 1
fi

# Codesign-Identität ausdrucken — Audit-Trail
echo "→ Codesign-Identität:"
codesign --display --verbose=2 "$APP_PATH" 2>&1 | \
  grep -E "Authority|TeamIdentifier|Identifier|Sealed" | head -10


# ---------- 7. Sparkle EdDSA-Signatur erzeugen -----------------------------

# WICHTIG: Sparkle hat ZWEI `sign_update`-Binaries im DerivedData-Pfad:
#   - `SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update`       (EdDSA — der richtige)
#   - `SourcePackages/checkouts/Sparkle/bin/old_dsa_scripts/sign_update` (legacy DSA — FALSCH)
# Der einfache `find ... | head -1` greift gerne den falschen.
# Wir filtern explizit auf den `artifacts/`-Pfad mit dem korrekten EdDSA-Tool.
SIGN_TOOL=$(find ~/Library/Developer/Xcode/DerivedData/Wipely-* \
  -path "*artifacts/sparkle/Sparkle/bin/sign_update" -type f 2>/dev/null | head -1)

if [ -z "$SIGN_TOOL" ]; then
  echo "❌ Sparkle sign_update tool not found."
  echo "   Open Xcode and build the project once so SPM fetches Sparkle's binaries."
  exit 1
fi

echo "→ Signing DMG with Sparkle EdDSA…"
SIGNATURE_ATTRS=$("$SIGN_TOOL" "$DMG_PATH")
# $SIGNATURE_ATTRS enthält z.B.:
#   sparkle:edSignature="…"
#   length="…"


# ---------- 8. Appcast-Eintrag generieren ----------------------------------

FILE_SIZE=$(stat -f%z "$DMG_PATH")
PUB_DATE=$(LC_TIME=en_US.UTF-8 date -u +"%a, %d %b %Y %H:%M:%S +0000")

cat > "$APPCAST_ENTRY" <<EOF
        <item>
            <title>Version $VERSION</title>
            <pubDate>$PUB_DATE</pubDate>
            <sparkle:version>$BUILD</sparkle:version>
            <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
            <description><![CDATA[
                <h2>Was ist neu in $VERSION</h2>
                <!-- TODO: Echte Release-Notes hier einfügen, bevor der Feed hochgeladen wird. -->
                <ul>
                    <li>Kurze Beschreibung der Änderungen</li>
                </ul>
            ]]></description>
            <enclosure
                url="$DOWNLOAD_BASE_URL/$DMG_NAME"
                $SIGNATURE_ATTRS
                type="application/octet-stream"
            />
        </item>
EOF


# ---------- 8a. SBOM (Software Bill of Materials) generieren ---------------
#
# Enterprise-Audit-Anforderung B4: SBOM im CycloneDX-Format, das
# alle Dependencies und ihre Versionen auflistet. Vendor-Reviews
# (insbesondere bei ISO27001-Kunden) fordern SBOM zunehmend.
# Quelle: Package.resolved + ein Hand-zusammengebauter CycloneDX-JSON.

SBOM_PATH="$OUT_DIR/sbom-${VERSION}-${BUILD}.json"
RESOLVED_PATH="$PROJECT_ROOT/Wipely/Wipely.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"

if [ -f "$RESOLVED_PATH" ] && command -v python3 >/dev/null 2>&1; then
  echo "→ Generating CycloneDX SBOM…"
  SBOM_SERIAL=$(uuidgen)
  SBOM_TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  python3 - <<PYEOF > "$SBOM_PATH"
import json, sys
with open("$RESOLVED_PATH") as f:
    resolved = json.load(f)
components = []
for pin in resolved.get("pins", []):
    ident = pin.get("identity", "")
    loc = pin.get("location", "")
    state = pin.get("state", {})
    components.append({
        "type": "library",
        "bom-ref": f"pkg:swift/{ident}@{state.get('version', state.get('revision', 'unknown'))}",
        "name": ident,
        "version": state.get("version", state.get("revision", "unknown")),
        "purl": f"pkg:swift/{ident}@{state.get('version', state.get('revision', 'unknown'))}",
        "externalReferences": [{"type": "vcs", "url": loc}],
    })
sbom = {
    "bomFormat": "CycloneDX",
    "specVersion": "1.5",
    "serialNumber": "urn:uuid:$SBOM_SERIAL",
    "version": 1,
    "metadata": {
        "timestamp": "$SBOM_TIMESTAMP",
        "tools": [{"vendor": "TMO Systems", "name": "wipely-release.sh"}],
        "component": {
            "type": "application",
            "bom-ref": "pkg:app/de.jeskekox.Wipely@$VERSION",
            "name": "$APP_NAME",
            "version": "$VERSION",
            "publisher": "TMO Systems",
        },
    },
    "components": components,
}
print(json.dumps(sbom, indent=2))
PYEOF
  echo "  SBOM: $SBOM_PATH"
else
  if ! command -v python3 >/dev/null 2>&1; then
    echo "⚠️  python3 nicht verfügbar — SBOM übersprungen. (Installation: 'xcode-select --install' oder 'brew install python3')"
  else
    echo "⚠️  Package.resolved nicht gefunden — SBOM übersprungen."
  fi
fi


# ---------- 9. Output-Artefakte ins Projekt build/ kopieren ----------------

# DMG + Appcast-Fragment sind stabil fertig; sie zum bequemen
# Wiederauffinden ins Projekt-Verzeichnis build/ kopieren (nicht
# move — die Original-Kopie im Caches-Pfad bleibt als Backup).
cp "$DMG_PATH" "$OUT_DIR/$DMG_NAME"
cp "$APPCAST_ENTRY" "$OUT_DIR/appcast-entry.xml"


# ---------- 10. Summary -----------------------------------------------------

HUMAN_SIZE=$(du -h "$OUT_DIR/$DMG_NAME" | cut -f1)

echo ""
echo "✅ Release build ready!"
echo ""
echo "  DMG:              $OUT_DIR/$DMG_NAME ($HUMAN_SIZE)"
echo "  Appcast fragment: $OUT_DIR/appcast-entry.xml"
echo ""
echo "Next steps:"
echo "  1. Öffne build/appcast-entry.xml und fülle die Release-Notes aus."
echo "  2. Kopiere den <item>-Block oben in appcast/appcast.xml"
echo "     (direkt nach dem <language>de</language>-Eintrag)."
echo "  3. Lade hoch zu $DOWNLOAD_BASE_URL/:"
echo "       • $DMG_NAME"
echo "       • appcast.xml"
echo "  4. Verifikation: Öffne in einem anderen Mac die alte Wipely-"
echo "     Version, Menü 'Nach Updates suchen…' — das neue Release"
echo "     sollte angeboten werden."
