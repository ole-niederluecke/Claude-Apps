#!/bin/bash
# Doppelklick startet die Bierathleten Darts-Brücke im Terminal.
cd "$(dirname "$0")"
if ! command -v python3 >/dev/null 2>&1; then
  echo "Python 3 fehlt. macOS bietet gleich an, die Befehlszeilentools zu installieren."
  echo "Danach diese Datei noch einmal doppelklicken."
  xcode-select --install
  read -n 1 -s -r -p "Taste drücken zum Schließen …"
  exit 1
fi
python3 oelwg_bridge.py "$@"
