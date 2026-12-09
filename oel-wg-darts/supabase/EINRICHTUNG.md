# Bierathleten Darts Trainer – Server (Supabase)

Ist schon alles eingerichtet (Projekt `bierathleten-darts`, Frankfurt). Diese Dateien sind die Grundlage, falls man es neu aufsetzen muss.

1. **SQL Editor:** `01_schema.sql`, danach `02_push.sql` und `03_haertung.sql` ausführen. Alle dürfen beliebig oft laufen.
2. **Edge Functions** bereitstellen, beide mit **„Verify JWT“ aus** (sie prüfen selbst):
   - `account`: Registrierung mit Einladungscode, Passwort zurücksetzen und Konto löschen durch Admins.
   - `send-push`: verschickt Benachrichtigungen.
3. **Vault** (Project Settings → Vault): `push_function_url`, `push_cron_secret`, `vapid_public_key`, `vapid_private_key`, `vapid_subject`. Der private Schlüssel gehört nie ins Repository.
4. **Einladungscode:** `insert into public.app_settings (id, invite_code) values (1, 'MeinCode');` Danach ändert ihn der Admin in der App.
5. In `build_standalone.py` stehen Projekt-URL, öffentlicher Schlüssel und öffentlicher VAPID-Schlüssel.

Das erste Konto, das sich registriert, wird Admin.

Anmeldung: Benutzername und Passwort. Intern wird daraus eine Adresse unter `bierathleten-darts.invalid`. Diese Domain kann es nicht geben, deshalb geht nie eine E-Mail raus.
