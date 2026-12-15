# Bierathleten Darts-Brücke (Mac)

Die Brücke verbindet **Autodarts Desktop** mit dem **Bierathleten Darts Trainer**. Sie läuft auf dem Mac, an dem die Kameras hängen:

- Sie liest die Darts, die Autodarts erkennt, vom Board Manager (`http://localhost:3180`).
- Sie stellt die App im WLAN bereit: auf dem Mac unter `http://localhost:8080`, auf dem Handy unter `http://<IP des Macs>:8080`.
- Du meldest dich dort mit deinem normalen Konto an. Spiele landen wie immer online und sind auf allen Geräten da.

## Einmalig einrichten

1. **Autodarts Desktop** installieren, anmelden, Board anlegen, die drei Kameras einrichten und kalibrieren.
2. `Darts-Bruecke.zip` (im Ordner `oel-wg-darts`) auf den Mac laden, entpacken und den Ordner `Darts-Bruecke` z. B. in „Programme“ oder „Dokumente“ ablegen.
3. **Erster Start:** Rechtsklick auf `Start Darts-Bruecke.command` → **Öffnen** → **Öffnen** bestätigen. Das ist nur beim ersten Mal nötig, weil die Datei aus dem Internet kommt.
   - Fragt der Mac nach den **Befehlszeilentools**: auf „Installieren“ klicken, warten und die Datei danach noch einmal öffnen.
   - Fragt der Mac, ob Python **eingehende Verbindungen** erlauben darf: **Erlauben**. Sonst kann das Handy die App nicht erreichen.

Danach reicht ein Doppelklick. Im Terminal-Fenster steht, unter welcher Adresse das Handy die App findet.

## Spielen

1. Autodarts Desktop starten und die Erkennung laufen lassen.
2. `Start Darts-Bruecke.command` doppelklicken. Safari öffnet die App automatisch.
3. **Handy:** Die angezeigte Adresse (z. B. `http://192.168.178.20:8080`) in Safari öffnen und über Teilen → „Zum Home-Bildschirm“ ablegen.
4. In der App vor dem Spiel **„Kamera (Autodarts)“ auf „An“** stellen. Im Spiel geht das auch über das ⋯-Menü.

Das Terminal-Fenster muss offen bleiben, solange ihr spielt.

## Wenn etwas nicht klappt

- **„Autodarts nicht erreichbar“:** Läuft Autodarts Desktop? Öffne `http://localhost:3180` in Safari, dort sollte der Board Manager erscheinen.
- **Darts kommen nicht an:** Öffne `http://localhost:3180/api/state` nach drei Würfen und schick den angezeigten Text an Claude. Daran sieht man, ob Autodarts das Datenformat geändert hat.
- **Handy findet die App nicht:** Handy und Mac müssen im selben WLAN sein. Prüfe außerdem in den Mac-Einstellungen unter Netzwerk → Firewall, dass Python Verbindungen annehmen darf.
- **Port belegt:** In einem Terminal `python3 oelwg_bridge.py --port 8081` starten.

Ein Hinweis: Über die Brücken-Adresse (http) gehen keine Push-Benachrichtigungen. Die schaltest du in der normalen App ein. Anmelden musst du dich unter der Brücken-Adresse einmal extra, weil der Browser sie als eigene Seite behandelt.
