# LT DSHS Köln – Trainingsgruppe

App für die Leichtathletik-Trainingsgruppe des Leichtathletik-Teams DSHS Köln.

- **Öffnen:** `https://ole-niederluecke.github.io/Claude-Apps/la-trainingsgruppe/`
- **Einrichtung** (einmalig): siehe [`EINRICHTUNG.md`](EINRICHTUNG.md). Das Handbuch für Admins steht in der App.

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
| `version.json` | Aktuelle Version und 2–4 Stichpunkte, was neu ist. Bei jedem Update `version` gleich `VERSION` in `app.js` setzen: Die App zeigt dann „Neues Update verfügbar“ mit den Stichpunkten |
| `config.js` | Verbindung zum Supabase-Projekt (URL und öffentlicher Schlüssel) |
| `supabase/alles_in_einem_vNN.sql` (aktuell `alles_in_einem_v13.sql`) | Datenbank: Tabellen, Rechte-Regeln, Funktionen – einmal komplett ausführen, auch bei jedem Update |
| `supabase/0X_….sql` | dasselbe nach Themen aufgeteilt (Quelle für `alles_in_einem_vNN.sql`) |
| `vendor/` | Supabase-Bibliothek (lokal eingebunden) |
| `sw.js` | Offline-Cache der App-Hülle |
| `logo.png`, `icon-*.png`, `apple-touch-icon.png`, `manifest.webmanifest` | Vereinslogo, App-Symbol und Installation |
