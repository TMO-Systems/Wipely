# Security Policy

## Reporting a Vulnerability

If you discover a security vulnerability in Wipely, please report it
**privately** — not via a public GitHub issue.

**Contact:** security@tmo-systems.de

We acknowledge reports within **72 hours** and aim to ship a fix
within **30 days** for high-severity issues. Coordinated disclosure
preferred; we will credit reporters in release notes unless they
prefer to stay anonymous.

## What to Report

- Code-Signing- / Notarization-Bypass
- Sparkle-EdDSA-Signaturprüfung umgehbar
- CGEventTap-Hängen-Bleiben nach App-Crash
- Backup-Tampering, das die SHA256-Prüfung umgeht
- Pfad-Traversal in Backup-Import
- Privilege-Escalation über Accessibility-Permission-Missbrauch

## What is _not_ in scope

- Self-XSS in Webseiten-Content (Wipely ist nativ, kein Web-UI)
- Angriffe, die root- oder Build-Mac-Zugriff voraussetzen
- Social-Engineering von Endbenutzern (z.B. fake DMG-Downloads
  von Drittseiten)
- DoS gegen `wipely.tmo-systems.de` (Sache des Hosters)
- Theoretische Schwächen ohne demonstrierten Exploit-Pfad

## Hall of Fame

_(noch leer)_

## Supported Versions

| Version | Supported |
|---|---|
| 1.0.x | ✅ |
| < 1.0 | ❌ |

Sicherheits-Patches landen ausschließlich in der aktuellen Release-Linie.
