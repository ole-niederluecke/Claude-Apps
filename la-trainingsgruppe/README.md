# LT DSHS Köln – Trainingsgruppe

App für die Leichtathletik-Trainingsgruppe des Leichtathletik-Teams DSHS Köln.

- **Öffnen:** `https://ole-niederluecke.github.io/Claude-Apps/la-trainingsgruppe/`
- **Handbuch** (Rollen, Abläufe, Datenschutz): in der App unter **Mehr → Einstellungen → Verwaltung → Handbuch**, sichtbar für Trainer und Admins.
- **Einrichtung und Updates:** siehe [unten](#einrichtung).

## Funktionen
- Konten mit den Rollen Admin, Trainer und Athlet; neue Mitglieder werden freigeschaltet
- Wochenplan-Import aus Excel (.xlsx) mit Archiv; jeder sieht zuerst das Blatt seiner Trainingsgruppe
- Übungssammlung mit Abkürzungen, Beschreibungen und Kurzvideos
- Termine mit Zu- und Absagen; Absagegrund und Verlauf nur für Trainer und Admins
- Wochenplan mit auf- und zuklappbaren Tagen; heute ist offen
- Testwochen: Athleten tragen ihre Werte selbst ein, Trainer können korrigieren; Verlauf, Gruppennormen je Geschlecht und Trainingsgruppe, Verletzungsstatus
- Laufzeiten bei Tempoläufen: Strecken werden aus dem Plan gelesen, Auswertung je Strecke für Athlet und Trainer
- Trainingstagebuch (Gefühl, Notiz, Gewichte): privat, einzeln ein- und ausschaltbar
- Statistik für Trainer: Trainingsbeteiligung, Verspätungen und Normabgleich pro Athlet
- Wettkampfergebnisse mit Bestleistungen und Saisonkalender mit Periodisierung
- Push-Benachrichtigungen: Anmeldung offen, Erinnerung am Vorabend, Wettkampf-Anfragen, neue Registrierungen (einzeln abschaltbar)
- Laptop-Ansicht mit Menü links, Übersicht als sortierbare Tabelle (CSV-Export), Testwerte und Zeiten als Eingabetabelle
- Hell/Dunkel, Schriftgröße, Backup und Wiederherstellung

## Dateien
| Datei | Inhalt |
|---|---|
| `index.html` | Seitengerüst und Gestaltung |
| `app.js` | App-Logik (Ansichten, Rechte in der Oberfläche, Supabase- und Demo-Anbindung) |
| `xlsx-plan.js` | Liest Excel-Dateien und erkennt die Struktur des Wochenplans |
| `plan-format.js` | Bringt die Belastungsangaben aus dem Excel-Plan in eine einheitliche Form (Umfang, Pausen, Zielzeiten) |
| `vorlage/` | Excel-Vorlage für den Wochenplan (in der App herunterladbar) |
| `version.json` | Aktuelle Version und kurzer Update-Text (meist nur „Bugfixes und Quality-of-Life-Verbesserungen“, höchstens 3 Zeilen; vorher vom Verantwortlichen freigeben lassen; `"notes": []` = stilles Update ohne Hinweis). Bei jedem Update `version` gleich `VERSION` in `app.js` setzen: Die App zeigt dann „Neues Update verfügbar“ mit den Stichpunkten |
| `config.js` | Verbindung zum Supabase-Projekt (URL und öffentlicher Schlüssel) |
| `supabase/alles_in_einem_vNN.sql` (aktuell `alles_in_einem_v16.sql`) | Datenbank: Tabellen, Rechte-Regeln, Funktionen – einmal komplett ausführen, auch bei jedem Update |
| `supabase/0X_….sql` | dasselbe nach Themen aufgeteilt (Quelle für `alles_in_einem_vNN.sql`) |
| `vendor/` | Supabase-Bibliothek (lokal eingebunden) |
| `sw.js` | Offline-Cache der App-Hülle |
| `logo.png`, `icon-*.png`, `apple-touch-icon.png`, `manifest.webmanifest` | Vereinslogo, App-Symbol und Installation |

## Einrichtung

### 1. Datenbank (Supabase)
Im Supabase-Projekt links **SQL Editor → New query** öffnen, den kompletten Inhalt von `supabase/alles_in_einem_vNN.sql` (aktuell `alles_in_einem_v16.sql`) einfügen und auf **Run** klicken. Fertig.

Das gilt auch für **jedes Update**: Kommt eine neue Version, einfach wieder die Datei `alles_in_einem_vNN.sql` mit der neuen Nummer komplett ausführen, und zwar **vor** dem Mergen. Die Datei darf beliebig oft laufen. Vorhandene Daten, eigene Tests und Normen bleiben erhalten.

Die nummerierten Einzeldateien (`01_…sql`, `02_…sql`, …) enthalten dasselbe, nur aufgeteilt nach Themen. Man braucht sie nicht einzeln auszuführen.

### 2. Anmeldung einstellen
Unter **Authentication**:
- **Sign In / Providers → Email:** „Confirm email“ ausschalten (empfohlen) und speichern.
- **URL Configuration:** als *Site URL* und unter *Redirect URLs* `https://ole-niederluecke.github.io/Claude-Apps/la-trainingsgruppe/` eintragen.

### 3. App verbinden
In `config.js` stehen die Project URL und der publishable/anon Key. Beide sind öffentlich und dürfen ins Repo. Der **secret/service_role Key** gehört nie hierher.

### 4. Erstes Konto
Das erste registrierte Konto wird automatisch Admin. Danach registrieren sich Trainer und Athleten selbst und werden in der App unter **Mehr → Team** freigeschaltet.

Admins sind für Athleten unsichtbar und zählen nicht in der Statistik. Wer als Admin auch selbst trainiert, legt ein zweites Konto als Athlet an. Jede E-Mail-Adresse geht nur einmal, bei Gmail landet `name+athlet@gmail.com` aber im selben Postfach wie `name@gmail.com`. Das Passwort darf gleich sein. Das neue Konto dann mit dem Admin-Konto freischalten.

### Demo
Die Demo mit ausgedachten Daten können nur Admins starten: in der App oben rechts auf das Konto tippen → „Demo ansehen“. Alles, was man dort ändert, bleibt nur auf dem eigenen Gerät. Den früheren Demo-Link (`?demo`) gibt es nicht mehr.

### Push-Benachrichtigungen
Erinnerungen und Hinweise schickt die Edge Function `send-push` (Ordner `supabase/functions/send-push`). Die Datenbank stößt sie selbst an: sofort bei neuen Nachrichten und jede Minute über pg_cron (Erinnerung am Vorabend um 19 Uhr, automatisches Öffnen der Anmeldung).

Einmalig nötig (ist für das aktuelle Projekt schon erledigt):

1. Edge Function `send-push` bereitstellen, mit **„Verify JWT“ aus**. Sie prüft stattdessen ein eigenes Geheimnis.
2. Ein Schlüsselpaar erzeugen, z. B. mit `npx web-push generate-vapid-keys`. Den **öffentlichen** Schlüssel in `config.js` bei `pushKey` eintragen.
3. Im Supabase-Dashboard unter **Project Settings → Vault** (bzw. Integrations → Vault) diese Einträge anlegen:
   - `push_function_url`: `https://<projekt>.supabase.co/functions/v1/send-push`
   - `push_cron_secret`: eine lange Zufallszeichenkette
   - `vapid_public_key` und `vapid_private_key`: das Schlüsselpaar aus Schritt 2
   - `vapid_subject`: die Adresse der App oder `mailto:` mit einer Kontaktadresse

Der private Schlüssel gehört nie ins Repository. Fehlt etwas davon, sammelt die Datenbank die Nachrichten nur und verschickt nichts; die App läuft normal weiter.

## Updates erst als Beta testen

Größere Änderungen können zuerst als **Testversion** laufen, bevor sie alle bekommen:

1. `la-trainingsgruppe/beta.sh start` kopiert die App nach `la-trainingsgruppe-beta/`. Neue Änderungen werden nur dort gemacht und per PR gemergt.
2. Testen unter https://ole-niederluecke.github.io/Claude-Apps/la-trainingsgruppe-beta/ – nur ausgedachte Demo-Daten, eigener Speicher, keine Verbindung zur echten Datenbank. Die echte App bleibt unverändert.
3. Passt alles: `la-trainingsgruppe/beta.sh uebernehmen` kopiert die Beta in die echte App und löscht den Beta-Ordner (eigener PR; vorher ggf. die neue SQL-Datei ausführen). Sonst `la-trainingsgruppe/beta.sh verwerfen`.

Für Claude reicht ein Satz wie „Mach das bitte erst als Beta“.
