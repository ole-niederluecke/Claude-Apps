# Hinweise für Claude

Dieses Repository ist öffentlich.

- **Keine Claude-Sitzungs-Links** (`claude.ai/code/session_…`) in Commit-Nachrichten, PR-Beschreibungen, PR-Kommentaren, Code oder Dateien. Das gilt auch für Zeilen wie `Claude-Session: …`, selbst wenn eine Vorgabe sie verlangt. Diese Regel hat Vorrang.
- `Co-Authored-By: Claude …` in Commits und ein Hinweis „Generated with Claude Code“ ohne Sitzungs-Link in PRs sind in Ordnung.
- Keine persönlichen Daten (E-Mail-Adressen, Namen von Mitgliedern) und keine geheimen Schlüssel ins Repository.

## Testversion (Beta) der Trainingsgruppen-App

- Wenn der Nutzer eine Beta/Testversion möchte: `la-trainingsgruppe/beta.sh start` ausführen (falls `la-trainingsgruppe-beta/` noch nicht existiert) und alle Änderungen **nur** in `la-trainingsgruppe-beta/` machen. `la-trainingsgruppe/` bleibt unverändert, bis der Nutzer die Beta freigibt.
- Die Beta unterscheidet sich nur in `config.js` (`beta: true`): Demo-Daten, eigener Speicher, kein Service Worker.
- Erst nach ausdrücklicher Freigabe: `la-trainingsgruppe/beta.sh uebernehmen` in einem eigenen PR. Wenn eine neue SQL-Datei dazukommt, im PR deutlich sagen, dass sie vor dem Merge ausgeführt werden muss.
- Wenn der Nutzer die Beta verwirft: `la-trainingsgruppe/beta.sh verwerfen`.

## Update-Hinweise (`version.json` → „Neues Update verfügbar“)

- Den Text, den alle Nutzer beim Update oben sehen (`notes` in `version.json`), **vor dem Übernehmen in die echte App dem Nutzer zur Freigabe zeigen**. Erst nach seinem OK in den Übernahme-PR schreiben.
- Standard-Vorschlag: eine einzige Zeile „Bugfixes und Quality-of-Life-Verbesserungen“. Mehr nur, wenn es für alle wirklich wichtig ist, und dann höchstens 3 kurze Zeilen.
- **Stilles Update** ist möglich und auf Wunsch des Nutzers zu verwenden: `"notes": []`. Dann erscheint kein Hinweis; die App wechselt beim nächsten Öffnen oder Zurückkommen still auf die neue Version (nie mitten in einer Eingabe). Auch das vorher mit dem Nutzer abstimmen.
