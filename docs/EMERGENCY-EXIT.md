# Emergency Exit — Wipely

Wipely sperrt während aktiver Reinigung **Tastatur und Trackpad**
des MacBooks. Für den unwahrscheinlichen Fall, dass die App nicht
auf normale Weise beendet werden kann, dokumentieren wir hier alle
**Notfall-Exits**.

## Reguläre Ausgänge (während Sperre)

| Auslöser | Wirkung |
|---|---|
| `ESC`-Taste auf **externer** Tastatur | Sofortiger Abbruch der Sperre, Rückkehr zur Hauptansicht |
| Ladekabel-Zyklus (Unplug → Plug innerhalb 5 s) | Sofortiger Abbruch — funktioniert auch bei schwarzem Display |
| Externer Touch-ID-Reader / externes Trackpad | Reguläre Bedienung (nur interne Eingaben werden geblockt) |

## Notfall-Exits (Hardware-Ebene)

Selbst wenn Wipely abstürzt oder „hängen bleibt":

1. **Ein-/Ausschalter lange gedrückt halten** → der Mac schaltet sich aus.
   Nicht gesicherte Änderungen gehen verloren.
   - **Garantiert auf Kernel-Ebene** — Wipely kann das nicht
     blockieren, weil Power-Button-Events nicht via CGEventTap
     auf User-Space sichtbar sind.

2. **CGEventTap-Auto-Cleanup**: Wenn der Wipely-Prozess auf
   irgendeine Weise stirbt (Crash, `kill -9 <pid>` aus Terminal,
   Force-Quit), wird die Tastatur-Sperre vom macOS-Kernel
   **automatisch aufgehoben**. Die Tastatur bleibt nicht tot.

3. **Force-Quit-Menü** (`⌘⌥⎋`) — funktioniert nur, wenn diese
   Tastenkombination an Wipely vorbei zum System-WindowServer
   kommt. Auf macOS 26 mit aktivem CGEventTap nicht zuverlässig.
   **Empfehlung:** Power-Button-Methode.

4. **SSH von anderem Gerät** (für Power-User):
   ```bash
   ssh user@mac-ip
   killall Wipely
   ```
   Sperre löst sich sofort, Tastatur funktioniert wieder.

## Was nicht passieren kann

- ❌ **Tastatur bleibt nach Wipely-Crash dauerhaft tot.**
  CGEventTap ist ein User-Space-Filter, der vom Kernel beim
  Prozess-Tod entfernt wird. Quelle:
  Apple-Documentation zu `CGEventTapCreate`.

- ❌ **System lässt sich nicht herunterfahren.**
  Power-Button auf Hardware-Ebene umgeht alle User-Space-Filter.

- ❌ **Wipely überlebt einen Reboot mit aktiver Sperre.**
  Sperre ist In-Memory-State; bei Reboot startet Wipely ohne
  aktive Sperre.

## Bug-Reports

Falls eine Situation eintritt, in der die Tastatur nach Wipely-
Crash dauerhaft tot bleibt (was per Design nicht möglich sein
sollte), bitte sofort an **security@tmo-systems.de** mit:

- macOS-Version
- Wipely-Version
- `~/Library/Logs/DiagnosticReports/` Crash-Logs des Wipely-Prozesses
- `log show --predicate 'subsystem == "de.jeskekox.Wipely"' --last 1h`



## Für Enterprise-IT

Bei Roll-Out in Firmen-Umgebung:

- **MDM-Profil** kann Power-Button-Verhalten konfigurieren
  (Apple-Mobile-Device-Management). Wipely empfiehlt
  Standardverhalten beizubehalten.
- **Remote-Kill via Apple-Remote-Management** ist möglich
  (kein Wipely-spezifischer Mechanismus nötig).
- **„Kiosk-Mode"** oder ähnliche Lockdown-Konfigurationen sind
  mit Wipely **nicht kompatibel** — Wipely ist als Endbenutzer-Tool
  konzipiert, nicht als unbeaufsichtigter Kiosk-Locker.
