# Bierathleten Darts Trainer

Darts-Zähler und Trainings-App: X01, Cricket, Trainingsspiele, Turniere (K.-o., Doppel-K.-o., Liga) und Statistiken.

- **Öffnen:** `https://ole-niederluecke.github.io/Claude-Apps/oel-wg-darts/`
- Läuft im Browser und lässt sich über „Zum Home-Bildschirm“ als App mit eigenem Symbol installieren.
- Online mit Anmeldung (Benutzername, Passwort, Einladungscode). Spiele, Statistiken und der Adventskalender sind auf allen Geräten der Gruppe gleich. Ohne Internet speichert die App auf dem Gerät und lädt später hoch.
- Server: Supabase-Projekt `bierathleten-darts`, Einrichtung siehe `supabase/EINRICHTUNG.md`.

## Dateien
| Datei | Inhalt |
|---|---|
| `index.html` | Die komplette App |
| `sw.js` | Offline-Cache und Push-Benachrichtigungen |
| `vendor/` | Supabase-Bibliothek |
| `supabase/` | Datenbank (SQL) und Edge Functions |
| `manifest.webmanifest`, `icon-*.png`, `apple-touch-icon.png` | App-Symbol und Installation |
| `version_erhoehen.py` | Nach jeder Änderung an `index.html` ausführen: erhöht Version und Cache-Namen, berechnet die Prüfsummen der Content-Security-Policy neu und aktualisiert die Darts-Brücke |
