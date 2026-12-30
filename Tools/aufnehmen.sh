#!/usr/bin/env bash
# Nimmt Szenen auf der Demo-Bühne auf und stellt danach alles wieder her.
#   Tools/aufnehmen.sh <szene,…>          (Build vorher: ./build.sh --dev)
# Beendet dein laufendes Tact, startet diesen Build im Demo-Modus, nimmt auf und startet
# dein Tact wieder. Die Einstellungen werden im Demo-Modus nie gespeichert.
set -uo pipefail
cd "$(dirname "$0")/.."
HIER="$PWD"; ZIEL="${ZIEL:-$HIER/build/captures/v3}"; mkdir -p "$ZIEL"
[[ "$(/usr/libexec/PlistBuddy -c "Print :TactDevelopment" "$HIER/build/Tact.app/Contents/Info.plist" 2>/dev/null)" == true ]] \
  || { echo "Dieser Build hat keinen Demo-Modus. Vorher: ./build.sh --dev"; exit 1; }
CONF="$HOME/Library/Application Support/Tact/config.json"
SICHER="$HIER/build/config-sicherung-$(date +%Y%m%d-%H%M%S).json"; cp "$CONF" "$SICHER"
MEIN=$(ps -axo comm= | grep '/Tact.app/Contents/MacOS/Tact$' | head -1 | sed 's|/Contents/MacOS/Tact$||')
ende() { osascript -e 'tell application id "app.tact.mac" to quit' >/dev/null 2>&1; for _ in $(seq 40); do pgrep -x Tact >/dev/null || return 0; sleep .15; done; return 1; }
zurueck() {
  ende; cmp -s "$SICHER" "$CONF" || { echo "Einstellungen hatten sich geändert, Sicherung zurück"; cp "$SICHER" "$CONF"; }
  [[ -n "$MEIN" ]] && open "$MEIN" && echo "wieder gestartet: $MEIN"
}
trap zurueck EXIT
ende || { echo "Tact ließ sich nicht beenden"; exit 1; }
open -n --env TACT_DEMO=1 --env TACT_DEMO_LOG="$ZIEL" "$HIER/build/Tact.app"
sleep 3
"$HIER/.build/release/tact-capture" "${ART:-record}" "$1" --out "$ZIEL" --bitrate 120
