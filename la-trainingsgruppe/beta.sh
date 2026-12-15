#!/bin/sh
# Testversion (Beta) der Trainingsgruppen-App
#
#   ./beta.sh start        Kopiert die echte App nach ../la-trainingsgruppe-beta/.
#                          Neue Änderungen werden dann NUR dort gemacht.
#   ./beta.sh uebernehmen  Übernimmt die Testversion in die echte App und löscht den Beta-Ordner.
#   ./beta.sh verwerfen    Löscht den Beta-Ordner, die echte App bleibt, wie sie ist.
#
# Die Beta läuft unter …/Claude-Apps/la-trainingsgruppe-beta/ nur mit ausgedachten Demo-Daten
# (eigener Speicher, kein Service Worker, keine Verbindung zur echten Datenbank).
# Einziger Unterschied zur echten App ist config.js. Darum ist "uebernehmen" eine reine Kopie.
set -e
cd "$(dirname "$0")"
S=$(pwd); B="$S/../la-trainingsgruppe-beta"

case "$1" in
start)
  [ -e "$B" ] && { echo "Beta-Ordner gibt es schon. Erst 'uebernehmen' oder 'verwerfen'."; exit 1; }
  mkdir "$B"
  tar cf - --exclude=./config.js --exclude=./beta.sh . | (cd "$B" && tar xf -)
  cat > "$B/config.js" <<'CFG'
// Beta-Test: läuft nur mit ausgedachten Demo-Daten und eigenem Speicher. Keine Verbindung zur echten Datenbank.
window.LA_CONFIG = { beta: true };
CFG
  cat > "$B/LIESMICH.md" <<'MD'
# Beta-Test der Trainingsgruppen-App

Vorschau der nächsten Version mit ausgedachten Daten: https://ole-niederluecke.github.io/Claude-Apps/la-trainingsgruppe-beta/

- Keine Verbindung zur echten Datenbank. Alles, was man hier ändert oder hochlädt, bleibt nur im Browser dieses Geräts.
- Die echte App unter `…/la-trainingsgruppe/` bleibt unverändert, bis die Beta mit `la-trainingsgruppe/beta.sh uebernehmen` übernommen wird.
- Oben „Ansicht als“ wechselt zwischen Athlet, Trainer und Admin; „Neu starten“ setzt die Daten zurück.
- SQL-Dateien in `supabase/` erst beim Übernehmen ausführen, nicht für den Test.
MD
  echo "Beta angelegt: $B" ;;
uebernehmen)
  [ -d "$B" ] || { echo "Kein Beta-Ordner vorhanden."; exit 1; }
  find "$S" -mindepth 1 -maxdepth 1 ! -name config.js ! -name beta.sh -exec rm -rf {} +
  (cd "$B" && tar cf - --exclude=./config.js --exclude=./LIESMICH.md .) | tar xf -
  rm -rf "$B"
  echo "Beta in die echte App übernommen, Beta-Ordner gelöscht." ;;
verwerfen)
  rm -rf "$B"; echo "Beta-Ordner gelöscht." ;;
*)
  sed -n '2,11p' "$0"; exit 1 ;;
esac
