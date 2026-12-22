# Gewerkora R83 · Supabase für die Betriebszentrale

Stand 22.12.2026 · Testfassung auf Basis der integrierten R82-Anwendung

**Stand der Bereitstellung** Die Migration aus integration/r83.sql ist auf gewerkora-staging bereits installiert. Dort nicht erneut ausführen. Das Produktionsprojekt und Render blieben unverändert. Die bestehende Anmeldung und Aktenberechtigung laufen über gw_team_26. Das Backend nutzt zusätzlich PostgreSQL direkt. Die beiden neuen Tabellen gewerkora_r83.records und gewerkora_r83.log enthalten die ergänzenden Daten aller Module und deren Schreibprotokoll. Die Zuordnung einer Akte prüft ein Trigger gegen gewerkora_erp.case_numbers. Vorhandene Rechnungs- und Mailtabellen werden nicht überschrieben oder automatisch abgeglichen. Der Testbetrieb bleibt auf eine Organisation beschränkt.

## Backend konfigurieren

- Vor dem ersten Start festlegen, ob ein R82-Bestand zu übernehmen ist. Im verfügbaren Arbeitsbereich war keine R82-Datenbank vorhanden.
- Für den Server einen eigenen PostgreSQL-Login mit NOINHERIT und Mitgliedschaft in gw83_writer im Staging-Projekt verwenden. Die Migration erstellt die Rolle ohne Login. Nur der Server benötigt einen Zugang. Keine Administrator-Zugangsdaten ins Paket, in den Browser oder ins Repository eintragen.
- GW_DATABASE_URL als geschütztes Servergeheimnis aus der direkten Staging-Verbindung oder dem Supabase-Pooler setzen. Die Verbindung erfordert TLS mit Hostprüfung und ein passendes CA-Zertifikat über PGSSLROOTCERT. Bei Pooler-Verbindungen muss der Benutzername mit dem Projektverweis enden. Der Dienst wechselt in jeder Transaktion zur eingeschränkten Rolle. GW_STORAGE ist standardmäßig supabase. Bei Ausfall gibt es keinen automatischen Wechsel. Für eine separate lokale Probe GW_STORAGE=sqlite explizit setzen. Die bestehende ERP-Oberfläche bleibt auch dann mit Staging verbunden.
- Vor der Datenübernahme den alten Dienst und Worker stoppen und die Quelldatei sichern. Nach Installation der Abhängigkeiten vor dem ersten Start einmal `python r81/erp.py import-r82 /pfad/zur/erp-oyyvkppkqtermfzqbbeb.supabase.co.sqlite` ausführen. Nur die eigene vertrauenswürdige R82-Datei dieses Projekts verwenden. Die Quelle bleibt unverändert. Der Import prüft Integrität, Reihenfolge, Inhalte und Protokoll und bricht bei einem belegten Ziel oder ungültiger Verknüpfung vollständig ab. Bei leerem Bestand entfällt dieser Schritt.
- Der normale Start initialisiert den leeren Speicher. Anwendungen und Worker müssen dieselbe Konfiguration nutzen. Bei Abbruch zuerst alle R83-Dienste anhalten, den Cloud-Stand sichern und mit der Quelle vergleichen. Kein paralleler Schreibbetrieb oder automatischer Rücktransfer nach R82.
- Der lokale Datenbanktest benötigt die PostgreSQL-Werkzeuge initdb und pg_ctl im PATH und einen Benutzer ohne Root-Rechte. Mit `bash integration/test83.sh` startet er eine temporäre Instanz mit Testdaten. Die Überprüfung in integration/verify83.sql ist ausschließlich für Staging mit mindestens einer bestehenden Aktennummer und leeren R83-Tabellen vorgesehen. Sie setzt alle Teständerungen zurück. Der echte Dienst mit der geschützten Verbindungsadresse und die Anmeldung mit Mitarbeiterkonten stehen als gemeinsame Abnahme aus.
- Sicherung und Wiederherstellung umfassen nur die beiden zusätzlichen Tabellen. Der Vergleich prüft Nutzdaten und Reihenfolge, keine internen Sequenznummern. Auth, Storage, Altbestand und die übrigen Supabase-Schemas brauchen eine eigene Sicherung. Schreibvorgänge und Lesevorgänge werden zum Schutz der Nummernvergabe serialisiert. Vor einer breiten Freigabe müssen Last und Speicherverbrauch geprüft werden.

## Start

Das ZIP enthält eine bereits zusammengeführte Arbeitskopie des Frontends. Benötigt werden Python 3.12, Node.js 24, Poppler, Tesseract mit eng und möglichst deu, DejaVu Sans und OpenSSL. Für die automatisierten Tests wird eine Linux-Umgebung empfohlen. Im entpackten Ordner Gewerkora starten.

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r r81/requirements.txt
python r81/erp.py
```

[Lokale Hauptanwendung](http://127.0.0.1:8870/) öffnen. Der Server bindet ausschließlich an die lokale Adresse. Der erste Start erzeugt den Staging-Build neu. Die bestehende ERP-Anmeldung bleibt erforderlich. Die Betriebszentrale benötigt keinen zusätzlichen Mitarbeiterschlüssel. GW_PUBLIC_SUPABASE_KEY für lokale Starts auf den veröffentlichbaren Schlüssel des Staging-Projekts setzen. Zugangsdaten und Dienstschlüssel werden nicht mitgeliefert.

Die lokale Oberfläche kommuniziert mit dem bestehenden Testprojekt. Änderungen über die bisherigen ERP-Formulare wirken dort. Ausschließlich fiktive Akten verwenden. Das eigenständige alte Startskript r81/server.py und die Unterlagen in r81 beschreiben die frühere Einzelanwendung. Für die integrierte Fassung gilt diese Anleitung.

## Bedienung

1. **Meine Apps → Betriebszentrale** öffnet die unternehmensweiten Testfunktionen. Unter Firma die fiktiven Rechnungsstellerdaten hinterlegen. Benutzer und Zugriffsrechte weiter im vorhandenen ERP verwalten.
2. **Anfragen oder Aufträge → Akte → Betriebszentrale** öffnen. Das ERP liest die Vorgangsnummer, die verfügbaren Schritte, das Gewerk, den Ort, LV-Positionen und Kandidatennamen anhand der freigegebenen Akte. Der Inhaber prüft den fiktiven Rechnungsempfänger und verbindet die Akte einmalig. Echte Pilotanfragen sind gesperrt.
3. **Team → Auftragsakten → zugewiesene Akte** führt in denselben Bereich. Jede Anfrage prüft die Sitzung erneut über die bestehende Funktion gw_team_26. Nur passende direkte Schrittfreigaben erlauben Änderungen. Eine reine Prüffreigabe erlaubt die entsprechende Zweitprüfung des Nachweises. Nicht abgebildete Mitarbeiteraktionen und unternehmensweite Zusatzfunktionen bleiben dem Inhaber vorbehalten.
4. **Ausschreibungen** können die bestehenden LV-Positionen zur Kontrolle übernehmen. Umgekehrt lassen sich Ergebnisse der Dokumentenanalyse an einen geöffneten LV-Entwurf derselben Akte anhängen. Die bisherige Ausschreibungszentrale verarbeitet im erweiterten Import auch PDF, JPG, PNG und einfache X84-Dateien. Mengen und Einheiten vor dem Speichern kontrollieren. Die bestehende Bieterfreigabe gilt weiterhin.
5. **Dokumente → Abschlussnachweis aus dieser ERP-Akte übernehmen** erzeugt eine PDF-Testkopie der aktuellen Textversion. Die ursprüngliche Versionsnummer bleibt gespeichert. Ein zweites berechtigtes Konto prüft die Kopie. Bei geänderter Version müssen Übernahme und Freigabe wiederholt werden. Die PDF-Kopie ist keine digitale Unterschrift.
6. **Finanzen** verwendet die geprüfte Fassung, die aktuelle ERP-Übergabe, den Abschlussbericht und die eingegebenen Konditionen. Eine bestehende ERP-Rechnung blockiert eine zusätzliche Provisionssimulation in der Akte. Die Testzahlung verändert keine reale Forderung.
7. **Teststand im Prozessleitfaden vermerken** zeigt dem Inhaber die geplante interne Notiz mit Auswahl und Testsaldo. Erst nach Bestätigung verwendet die Anwendung die vorhandene ERP-Schreibfunktion mit dem Schrittstand der Akte. Das setzt keine Zahlung und keinen Abschluss automatisch. Die übrigen Daten der Betriebszentrale werden nicht vollständig in die bisherigen Supabase-Tabellen zurückgeschrieben.

## Umfang und Grenzen

| Versionen | In der Arbeitskopie verfügbar | Noch ausstehend |
|---|---|---|
| R56–R59 | Auftragsbezug, Übergabe, Testprovision, PDF, XML, Testmail, CSV und Teilzahlungen | Produktivbuchhaltung und durchgängiger Abgleich mit den bisherigen Finanzdaten |
| R60–R62 | Nachrichtenzuordnung, Dateiversionen, OCR, Prüfung von Testsignaturen | Vollständiger Zoho-Betrieb, sichere Dokumentenablage, Rechtsfreigabe |
| R63–R66 | Lokale Klassifikation, Positionsentwurf und LV-Wege, vereinfachtes GAEB | Aufmaß, vollständige GAEB-Validierung und unabhängige Qualitätstests |
| R67–R73 | Kandidatenübernahme, Kapazität, Preisvergleich, interne Auswahl, Aufgaben, Werbekanäle und TED-Dateiimport | Fortlaufender Datenabgleich mit Fachbetriebsstamm, Werbeplattformen, Bieterportal und TED |
| R74–R76 | Bestehende Teamrechte, Firmenoptik, lokale Lizenz- und Abotests | Getrennte Cloud-Mandanten, Abrechnung und automatisierte Benutzerprovisionierung |
| R77–R81 | Sicherung, Prüfprotokolle, Rollenfilter, Dokumentenfreigaben und Zusammenführung | Cloud-Wiederanlauf, Rechteabnahme für alle 17 Rollen und Gerätetests |

Eine Installation nutzt genau ein Testprojekt und ein Datenverzeichnis. Firmenübergreifender Betrieb ist nicht freigegeben. Keine automatische Übernahme von alten R80/R81-Datenbanken. Bereits gespeicherte lokale Testdaten bleiben unangetastet. Benutzer erhalten keine zusätzlichen globalen Rechte durch eine Rollenbezeichnung.

## Tests und Wiederherstellung

```sh
sh integration/run.sh
python integration/start-test.py
```

Die Tests laufen mit temporären Daten, Testdoubles und lokalen HTTP-Anfragen. Sie führen keine Anmeldung gegen das echte ERP durch. Der zweite Test baut die Seite mit der veröffentlichbaren Projektkonfiguration neu und prüft den lokalen Start. Ergebnisse in integration/tests.txt. Ein echter Browserlauf war hier mangels Chromium-Programmdatei nicht möglich.

Für die integrierte Datenbank stehen python r81/erp.py tick, worker, mail, sign-test, backup und drill zur Verfügung. Die optionalen Testdienste verwenden dieselben Umgebungsvariablen wie in r81/README.md, aber keinen GW_TENANT. Vor Sicherungen GW_BACKUP_KEY geschützt hinterlegen. Mit python r81/erp.py backup probe.enc sichern und ohne zwischenzeitliche Änderungen mit python r81/erp.py drill probe.enc vergleichen. Der Test überschreibt keine aktive Datenbank. Bei explizitem Lokalbetrieb ist die SQLite-Datei unter GW_DATA oder ~/.gewerkora80 unverschlüsselt und gehört auf einen geschützten Rechner.

## Online-Test

Das statische Frontend auf Render stellt den Prozessleitfaden einschließlich Rechnungshilfe bereit. Der Python-Dienst mit /erp-api benötigt ein eigenes Hosting. Die Betriebszentrale und der erweiterte Dateiimport zeigen auf dem statischen Host einen Hinweis. Für die spätere gemeinsame Bereitstellung die Hostprüfung in integration/component.js und tenders.js sowie die serverseitige HTTPS- und Origin-Konfiguration prüfen.

Bei abgelaufener Bestätigung im Prozessleitfaden über „Code bestätigen“ einen frischen Authenticator-Code eingeben und anschließend erneut speichern. Das ⓘ öffnet die Hilfe zur Meldung. Die Pilotübergabe löst keine echte Rechnung aus. Die Simulation ist ausschließlich für Testaufträge vorgesehen.

Den UI-Test mit jsdom 26 nach dem Build per node integration/help-test.cjs ausführen.
