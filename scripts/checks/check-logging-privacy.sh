#!/usr/bin/env bash
#
# check-logging-privacy.sh — Wipely
#
# Sucht WipelyLogger-Calls mit String-Interpolation (`\(…)`),
# die KEINE explizite `privacy:`-Annotation tragen.
#
# Hintergrund (F-21 aus Audit-Tranche 5): `os_log`/`Logger`-Statements
# mit String-Interpolation müssen pro interpoliertem Wert eine
# `privacy:`-Annotation tragen, sonst landet der Wert je nach iOS/macOS-
# Version mal im Klartext, mal als `<private>`. Für PII-haltige Logs
# ist das ein Information-Disclosure-Risiko.
#
# Konstante Strings (ohne `\(…)`) sind unkritisch und werden ignoriert.
#
# Exit-Codes:
#   0  alles sauber
#   1  ein oder mehrere Funde — Liste auf stderr
#
# Nutzung:
#   scripts/checks/check-logging-privacy.sh [Wipely/Wipely]
#   (Default-Pfad: Wipely/Wipely relativ zum Repo-Root)

set -euo pipefail

ROOT="${1:-Wipely/Wipely}"

if [ ! -d "$ROOT" ]; then
  echo "❌ Pfad nicht gefunden: $ROOT" >&2
  exit 2
fi

# Wir suchen Zeilen mit:
#   - `WipelyLogger.<subsystem>.<level>(`  (z.B. WipelyLogger.app.info()
#   - die `\(` enthalten (String-Interpolation)
#   - aber NICHT das Token `privacy:`
#
# Da ein einzelner Log-Call sich über mehrere Zeilen erstrecken kann
# (Multiline-Strings), arbeiten wir per Datei und ziehen den gesamten
# Call-Body zusammen, bevor wir auf `privacy:` prüfen.

found_issues=0
total_files=0
total_calls_checked=0

while IFS= read -r -d '' file; do
  total_files=$((total_files + 1))

  # awk-Skript: Sammelt jeden WipelyLogger-Call (kann mehrzeilig sein)
  # vom Aufruf-Anfang bis zur abschließenden `)`. Pro gefundenem Call
  # entscheidet es, ob `\(` enthalten ist UND `privacy:` fehlt.
  python3 - "$file" <<'PYEOF' || found_issues=$((found_issues + $?))
import re
import sys

path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    content = f.read()

# Pattern: WipelyLogger.<word>.<level>(  → wir picken Startpositionen
start_pattern = re.compile(
    r"WipelyLogger\.\w+\.(info|notice|debug|warning|error|critical|fault|log)\("
)

issues = []
calls_seen = 0
for match in start_pattern.finditer(content):
    start = match.end() - 1   # auf das öffnende (
    depth = 0
    i = start
    in_string = False
    string_char = None
    while i < len(content):
        c = content[i]
        if in_string:
            if c == "\\":
                i += 2
                continue
            if c == string_char:
                in_string = False
        else:
            if c == '"':
                in_string = True
                string_char = c
            elif c == "(":
                depth += 1
            elif c == ")":
                depth -= 1
                if depth == 0:
                    break
        i += 1

    if depth != 0:
        # Unbalanced — Datei evtl. truncated, abbrechen
        break

    call_body = content[start:i + 1]
    calls_seen += 1

    # Interpolation vorhanden?
    if "\\(" not in call_body:
        continue

    # privacy: vorhanden? (Substring-Match reicht — privacy: .public, privacy:.private, etc.)
    if "privacy:" in call_body:
        continue

    # Zeilennummer berechnen
    line_no = content[:match.start()].count("\n") + 1
    snippet = call_body.replace("\n", " ").strip()
    if len(snippet) > 140:
        snippet = snippet[:137] + "..."
    issues.append((line_no, snippet))

# Debug-Marker als normales stderr — kein `::` Prefix, damit
# GitHub-Actions das nicht als Workflow-Command parst.
print(f"[debug] calls scanned: {calls_seen}", file=sys.stderr)
if issues:
    print(f"\n{path}", file=sys.stderr)
    for line_no, snippet in issues:
        print(f"  {path}:{line_no}: missing privacy:  {snippet}", file=sys.stderr)
    sys.exit(len(issues))
sys.exit(0)
PYEOF

done < <(find "$ROOT" -name '*.swift' -not -path '*/DerivedData/*' -print0)

echo "" >&2
echo "Geprüfte Dateien: $total_files" >&2
if [ "$found_issues" -gt 0 ]; then
  echo "❌ $found_issues Logging-Calls mit Interpolation OHNE privacy:-Annotation gefunden." >&2
  echo "   Fix: für jeden interpolierten Wert explizit privacy: .public oder .private setzen." >&2
  exit 1
fi
echo "✅ Alle Logger-Calls mit Interpolation haben privacy:-Annotation." >&2
exit 0
