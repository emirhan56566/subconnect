# Gewerkora R81 · lokaler Testbetrieb
 
Aktuelle Abnahme, Rollen und Testablauf stehen in R81.md. Die Rollenansicht Gewerkora-R81-Rollenvergleich.html benötigt keine Anmeldung.

Stand 21.12.2026. Nur erfundene Daten und vertrauenswürdige Testdateien verwenden. Keine Produktivfreigabe. Dieses Paket ergänzt R55.1 und enthält weder den gesamten Altbestand noch Daten aus Kundenkonten.

## Start

Unter Linux mit Python 3.12, Poppler (pdfinfo, pdftotext, pdftoppm), Tesseract (eng und möglichst deu), OpenSSL, DejaVu Sans und Zeitzonendaten installieren. Aus dem entpackten Ordner r80 ausführen.

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r requirements.txt
python check.py
python server.py
```

http://127.0.0.1:8870 öffnen. Beim ersten Start den angezeigten Zugangsschlüssel separat im Passwortmanager sichern. Bei Verlust gibt es keinen Login-Reset. Für jede weitere Firma einmal python server.py init ausführen. Der Inhaberschlüssel hat Vollzugriff. Mitarbeiter erhalten eigene eingeschränkte Schlüssel. Daten liegen lokal unter ~/.gewerkora80 oder GW_DATA. Nur auf einem geschützten Einzelplatz nutzen. Die laufende SQLite-Datei ist unverschlüsselt. Sperren lädt die Seite neu.

## Erster Durchlauf

1. Unter Firma fiktive deutsche Rechnungsdaten erfassen. Beispielwerte im Test check.py. Logo und Farbe sind optional.
2. Unter Aufträge AU-2026-000001 mit test@example.invalid anlegen. Eine passende JSON-Übergabe aus dem angepassten ERP kann als Prüfhinweis importiert werden. Die Datei ist manipulierbar und erteilt keine Freigabe. Nachweis manuell prüfen, Vermerk mit mindestens zehn Zeichen und Status Geprüft speichern.
3. Unter Finanzen Leistung, Leistungsdatum und Nettobetrag eingeben. 125,50 EUR ergeben bei 19 Prozent 149,35 EUR. Die TEST-Nummer und Empfängeradresse zur Freigabe eingeben. XML und EML in den aufgeklappten Einträgen herunterladen. Keine steuerliche Verwendung.
4. Eine UTF-8-CSV mit Kopf ID;Datum;Betrag;Waehrung;Verwendungszweck importieren. Beispielzeile B1;2026-12-21;149,35;EUR;TEST-2026-000001 an die tatsächliche Nummer anpassen. Abweichungen manuell untersuchen.
5. Unter Ausschreibung den Text „Malerarbeiten 120 m2 Wände streichen“ testen. Positionen vor dem LV-Export prüfen. Für einen GAEB-Preisentwurf die erkannten IDs als JSON-Schlüssel mit Einzelpreisen verwenden. Nur Testdateien bis 10 MB. Die erste Modellinitialisierung kann dauern.

## Integration mit dem ERP

Basis ist der Branch gewerkora-marketplace-v2 mit Commit bc016404403ca75e1bf42f5d4192ee5cc6d61e8c. Ordner r80 in die Projektwurzel kopieren. In einer privaten Arbeitskopie aus der Wurzel git apply --check r80/R80.patch und anschließend git apply r80/R80.patch ausführen. Den bestehenden Staging-Build mit dessen veröffentlichbarem Supabase-Schlüssel starten. Das Build-Skript bindet bridge.js ein. Die Inhaberansicht exportiert abgeschlossene Prüfschritte unter Dokumente. Der Ausschreibungsdialog übernimmt geprüfte LV-Zeilen per Datei. Der statische Build startet keinen Python-Dienst. Es gibt keine automatische Synchronisierung oder gemeinsame Anmeldung.

## Betrieb und Wiederanlauf

Für die folgenden Befehle GW_TENANT über einen geschützten Geheimnisspeicher setzen. Keine Schlüssel in Quelltext, Shell-Verlauf oder Protokolle schreiben.

- python server.py tick verarbeitet Abos und Aufgaben einmal. worker wiederholt alle 15 Minuten. GW_LOCAL_SMTP=1 aktiviert ausschließlich den lokalen Testfänger auf 127.0.0.1 Port 1025 mit festem Testumschlag. Nur einen isolierten Dienst ohne Weiterleitung nutzen. Unklare Sendungen werden gesperrt. Der Test nutzt ein Transportdouble.
- python server.py mail liest die letzten 50 Nachrichten eines IMAP-Testkontos über TLS mit GW_IMAP_HOST, GW_IMAP_USER und GW_IMAP_PASSWORD. Nur separat eingerichtete Testkonten verwenden. Vorschläge vor Übernahme prüfen.
- python server.py sign-test AU-2026-000001 muster.pdf muster.p7s erstellt eine abgetrennte CMS-Testsignatur. GW_TEST_KEY, GW_TEST_CERT und GW_CA_FILE zeigen auf lokale Testschlüssel, Testzertifikat und Vertrauensanker. Keine echten Verträge signieren. Die App prüft PDF und P7S gemeinsam.
- GW_BACKUP_KEY separat als Fernet-Schlüssel erzeugen und im Tresor hinterlegen. python server.py backup sicherung.enc schreibt eine neue verschlüsselte Datei. Ohne zwischenzeitliche Änderungen python server.py drill sicherung.enc ausführen. Der Test entschlüsselt in einen temporären Ordner und vergleicht Mandant, Datensätze und Protokoll. Die aktive Datenbank bleibt erhalten.
- Bei Ausfall alle Schreiber stoppen, defekten Stand sichern, mit core.restore und dem gesicherten Schlüssel in eine neue Datei zurückspielen. In isoliertem GW_DATA unter dem ursprünglichen Dateinamen prüfen. Zugangsschlüssel, Mandant und Datenbestand bestätigen, erst dann umschalten. Monatlich proben. Supabase, Objektspeicher, Konfiguration und externe Dienste sind separat zu sichern.
- tests.txt dokumentiert den ausgeführten Lauf. ui_check.py benötigt zusätzlich playwright install chromium und einen freien Port. Die visuelle Prüfung steht aus.

## Ergänzung zum Praxispaket

Gewerkora-R80-Demo.html direkt im Browser öffnen. Die eingebettete Simulation benötigt keinen Firmenschlüssel und nutzt ausschließlich vorbereitete Beispieldaten. PDF, XML und EML sind lokal integriert. Auf Mobilgeräten ist ein Browser mit JavaScript und Download-Unterstützung erforderlich. Die einfache Dateivorschau unterstützt die Interaktionen eventuell nicht. Die 4 Prozent im Beispiel sind keine festgelegte Provisionsstaffel.

Im Python-Modul erhält die Testrechnung eine PDF-Fassung. Für Unicode die Schriftart DejaVu Sans installieren oder GW_FONT auf den entsprechenden TTF-Pfad setzen. Bei einer Teilzahlung im Bankbereich die Buchungs-ID übernehmen, die Rechnungsnummer kontrollieren und den Betrag manuell zuordnen. Danach gleicht ein eindeutiger passender Restbetrag die Forderung aus. Überzahlungen bleiben zur Prüfung stehen. Im Postfach die Nachricht auswählen, Auftrag bestätigen und einen Antwortentwurf mit passendem Absender als EML sichern. Das Modul verschickt keine externen Antworten.

Die aktualisierte Sicherungsprobe umfasste 75 Datensätze und den Protokollvergleich. Der Offline-Ablauf wurde mit einem DOM-Testdouble geprüft. Die visuelle Geräteprüfung ist weiterhin offen.
