# Wipely Release Scripts

Kurze Anleitung für den Direct-Distribution-Release-Flow.

## Einmalige Einrichtung

### 1. App Store Connect API-Key anlegen

Apple empfiehlt für `notarytool` einen API-Key statt eines App-
spezifischen Passworts — der Key hängt am Entwickler-Team, umgeht
Apple-ID-Team-ID-Validierungsprobleme und lässt sich bei Bedarf
widerrufen, ohne andere Tools zu beeinträchtigen.

1. https://appstoreconnect.apple.com → „Benutzer und Zugriffsrechte"
2. Tab „Integrationen" → Sektion „App Store Connect API"
3. „+" (Key generieren) → Name: `Wipely Notarization`, Zugriff: `Entwickler`
4. Drei Werte merken:
   - **Issuer ID** (oben auf der Seite, gilt für alle Keys im Team)
   - **Key ID** (neben dem neu erstellten Key)
   - **.p8-Datei** (nur EINMAL downloadbar, sofort sicher ablegen)

Die .p8-Datei gehört NICHT ins Git — die `.gitignore` filtert
`*.p8` und `AuthKey_*.p8` bereits aus.

Empfohlener Ablageort:

```bash
mkdir -p ~/.config/wipely
mv ~/Downloads/AuthKey_XXXXXXXXXX.p8 ~/.config/wipely/
chmod 600 ~/.config/wipely/AuthKey_XXXXXXXXXX.p8
```

### 2. Credentials im Keychain speichern

```bash
xcrun notarytool store-credentials "WIPELY_NOTARY" \
  --key ~/.config/wipely/AuthKey_XXXXXXXXXX.p8 \
  --key-id XXXXXXXXXX \
  --issuer xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
```

Platzhalter durch deine echten Werte ersetzen. Das Skript
`release.sh` referenziert den Profil-Namen `WIPELY_NOTARY`; wir
müssen nichts weiter konfigurieren.

### 3. Sparkle einmal bauen lassen

In Xcode das Projekt einmal bauen (`⌘B`), damit SPM die Sparkle-
Binaries nach `~/Library/Developer/Xcode/DerivedData/Wipely-…/SourcePackages/artifacts/sparkle/`
packt. Das Release-Skript findet dort das `sign_update`-Tool.

---

## Pro Release

```bash
# 1. Xcode: Product → Archive (Scheme = Wipely, Config = Release-Direct)

# 2. Release-Skript ausführen
./scripts/release.sh 1.0 1

# Output:
#   build/Wipely-1.0.dmg          → signiertes, notarisiertes, stapled DMG
#   build/appcast-entry.xml       → <item>-Fragment für appcast.xml
```

Das Skript macht:
1. `xcodebuild -exportArchive` → signierte `.app` (Developer ID Application)
2. `hdiutil create` → DMG mit Drag-&-Drop-Applications-Symlink
3. `xcrun notarytool submit --wait` → Apple Notary Service (2–10 min)
4. `xcrun stapler staple` → Ticket ans DMG
5. Sparkle `sign_update` → EdDSA-Signatur für Appcast

Nach Erfolg:

1. `build/appcast-entry.xml` öffnen, Release-Notes in das
   `<description>`-CDATA einfügen (HTML erlaubt, kurz halten)
2. Den kompletten `<item>`-Block aus `appcast-entry.xml` oben
   in `appcast/appcast.xml` einfügen (direkt nach `<language>de</language>`)
3. Zwei Dateien auf den Webserver hochladen:
   - `build/Wipely-<version>.dmg` → `https://wipely.tmo-systems.de/Wipely-<version>.dmg`
   - `appcast/appcast.xml` (die komplette Datei, nicht das Fragment) → `https://wipely.tmo-systems.de/appcast.xml`

---

## Rollback-Notfall

Wenn eine fehlerhafte Version live ist:

1. Die `<item>`-Entry der kaputten Version aus `appcast.xml` löschen,
   sodass die letzte gute Version wieder an erster Stelle steht
2. `appcast.xml` neu hochladen
3. Bestehende User: Sparkle bemerkt beim nächsten Check, dass die
   installierte Version neuer ist als der Feed, und bietet nichts an

DMG-Datei auf dem Server kannst du optional auch entfernen — dann
scheitert ein direkter Download-Link, aber schadet nicht.

---

## Troubleshooting

**„sign_update not found"** →
Xcode einmal bauen (`⌘B`), damit SPM Sparkle entpackt.

**„notarytool fails: authentication"** →
App-spezifisches Passwort stimmt nicht oder Team-ID falsch. Neu
`store-credentials` machen.

**„notarization rejected"** →
Xcode Organizer → Archive auswählen → Distribute App → Developer ID →
„Show notarization log" zeigt den konkreten Grund. Meist
Code-Signing-Problem (z.B. nicht gesetztes Hardened Runtime).

**Sparkle zeigt „Update failed"** →
EdDSA-Signatur stimmt nicht. Im Appcast-Eintrag prüfen, ob das
`sparkle:edSignature=""` und `length=""` korrekt aus dem
`sign_update`-Output übernommen wurden.
