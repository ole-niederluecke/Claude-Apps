# Beta-Test der Trainingsgruppen-App

Vorschau der nächsten Version mit ausgedachten Daten: `https://ole-niederluecke.github.io/Claude-Apps/la-trainingsgruppe-beta/`

- Keine Verbindung zur echten Datenbank. Alles, was man hier ändert oder hochlädt, bleibt nur im Browser dieses Geräts.
- Die echte App unter `…/la-trainingsgruppe/` bleibt unverändert.
- Oben „Ansicht als“ wechselt zwischen Athlet, Trainer und Admin; „Neu starten“ setzt die Daten zurück.

Dieser Ordner wird gelöscht, sobald die Änderungen in die echte App übernommen sind.

`sql/13_mehrere_plaene.sql` ist der neue Datenbank-Teil für „mehrere Pläne pro Woche“. Für den Beta-Test wird er **nicht** gebraucht und muss jetzt nicht ausgeführt werden. Bei der Übernahme in die echte App kommt er in `alles_in_einem_v15.sql`.
