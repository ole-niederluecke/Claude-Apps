# Bierathleten Darts Trainer

Darts-Zähler und Trainings-App: X01, Cricket, Trainingsspiele, Turniere (K.-o., Doppel-K.-o., Liga) und Statistiken.

- **Öffnen:** `https://ole-niederluecke.github.io/Claude-Apps/oel-wg-darts/`
- Läuft im Browser und lässt sich über „Zum Home-Bildschirm“ als App mit eigenem Symbol installieren.
- Online mit Anmeldung (Benutzername, Passwort, Einladungscode). Spiele, Statistiken und der Adventskalender sind auf allen Geräten der Gruppe gleich. Ohne Internet speichert die App auf dem Gerät und lädt später hoch.
- Server: Supabase-Projekt `bierathleten-darts`, Einrichtung siehe [unten](#server-supabase).

## Dateien
| Datei | Inhalt |
|---|---|
| `index.html` | Die komplette App |
| `sw.js` | Offline-Cache und Push-Benachrichtigungen |
| `vendor/` | Supabase-Bibliothek |
| `supabase/` | Datenbank (SQL) und Edge Functions |
| `manifest.webmanifest`, `icon-*.png`, `apple-touch-icon.png` | App-Symbol und Installation |
| `version_erhoehen.py` | Nach jeder Änderung an `index.html` ausführen: erhöht Version und Cache-Namen, berechnet die Prüfsummen der Content-Security-Policy neu und aktualisiert die Darts-Brücke |
| `bruecke/`, `Darts-Bruecke.zip` | Darts-Brücke für den Mac (Autodarts-Kameras), Anleitung in `bruecke/LIESMICH.md`. Die ZIP wird von `version_erhoehen.py` neu gebaut |

## Server (Supabase)

Ist schon alles eingerichtet (Projekt `bierathleten-darts`, Frankfurt). Diese Dateien sind die Grundlage, falls man es neu aufsetzen muss.

1. **SQL Editor:** `supabase/01_schema.sql`, danach `02_push.sql` und `03_haertung.sql` ausführen. Alle dürfen beliebig oft laufen.
2. **Edge Functions** bereitstellen, beide mit **„Verify JWT“ aus** (sie prüfen selbst):
   - `account`: Registrierung mit Einladungscode, Passwort zurücksetzen und Konto löschen durch Admins.
   - `send-push`: verschickt Benachrichtigungen.
3. **Vault** (Project Settings → Vault): `push_function_url`, `push_cron_secret`, `vapid_public_key`, `vapid_private_key`, `vapid_subject`. Der private Schlüssel gehört nie ins Repository.
4. **Einladungscode:** `insert into public.app_settings (id, invite_code) values (1, 'MeinCode');` Danach ändert ihn der Admin in der App.
5. In `index.html` (`window.BIERDARTS_CONFIG`) stehen Projekt-URL, öffentlicher Schlüssel und öffentlicher VAPID-Schlüssel.

Das erste Konto, das sich registriert, wird Admin.

Anmeldung: Benutzername und Passwort. Intern wird daraus eine Adresse unter `bierathleten-darts.invalid`. Diese Domain kann es nicht geben, deshalb geht nie eine E-Mail raus.
