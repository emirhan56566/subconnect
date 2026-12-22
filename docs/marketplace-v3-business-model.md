# Gewerkora 3.0 – Geschäftsmodell und Datenquellen

> Historischer Stand. Seit 17.12.2026 gilt für den öffentlichen Katalog [das kostenlose Modell](marketplace-v3-12-free-catalog.md); Basic, Preis und Bezahlschranke sind abgelöst. Die folgenden älteren Festlegungen und Testberichte bleiben als Historie erhalten.

Stand 12.12.2026. Beschluss aus Nutzeranweisung: öffentliche, automatisch aggregierte Ausschreibungen + separates provisionspflichtiges Premium für eigene Kundenanfragen / SOS / persönliche Fachbetriebssuche. Ersetzt die bisherige alleinige Provisionsstrategie, nicht die Anforderungen an geschützte Freigaben.
## Produkt
- Free: die ersten zehn aktiven öffentlichen Ausschreibungen nach stabiler serverseitiger Sortierung (neueste Freigabe, dann ID), Filter nur innerhalb dieser zehn; kein Abruf weiterer Seiten. Zähler für gesperrte Ausschreibungen; keine Titel, IDs oder Links der gesperrten Aufträge im Browser. Öffentliche Originalquellen bleiben kostenlos und unabhängig erreichbar. Kein exklusiver Anspruch auf öffentliche Aufträge.
- Basic: vorgeschlagener Testpreis 19,90 EUR netto/Monat, vom Eigentümer einstellbar. Aktives serverseitiges, ablaufendes Entitlement schaltet paginierte Suche im vollständigen verfügbaren Katalog frei (50 pro Seite, technische Obergrenze 10.000 Seiten; kein Anspruch auf vollständige Marktabdeckung). Noch kein Zahlungsanbieter, keine echte Kaufmöglichkeit, keine automatische Bezahlfreischaltung. Später Stripe Billing, signierte Webhooks, Ereignis-Deduplizierung, Kündigungen, Laufzeit, Zahlungsausfall, Erstattung; nur bestätigter Zahlungsstatus darf echte Entitlements ausstellen.
- Premium: normale/SOS-Anfragen und Firmen-/Eigenaufträge, persönliche Recherche und Vermittlung, 5%/10% als konfigurierbare Vorschlagswerte. Kein Basic-Abo erforderlich. Nur Owner-Freigabe für Veröffentlichung und Vergabe; tatsächliche Zustimmung beider Parteien, Provision nach Vertragsschluss nach geprüfter Vertragsregelung. Öffentliche Ausschreibungen bleiben ohne Provision und ohne interne Angebotsabgabe. Bestehende normale/SOS-Formulare in main unverändert. Cloud-Testformular verlangt freigegebenes Konto und verifizierte E-Mail, keine echte Gastannahme. Echte Gastannahme erst nach Missbrauchsschutz, Datenschutzhinweisen und Launch-Freigabe. Persönliche Arbeit ist operativer Aufwand; Delegation und etwaige soldatenrechtliche Genehmigung vor Start prüfen.
## Quellenregister
| Quelle | Rolle | Status / Entscheidung |
|---|---|---|
| TED | EU-weite Ausschreibungen, kommerzielle Nachnutzung grundsätzlich erlaubt | Cloud aktiv, 50 pro Abruf/30 min, 50 aktive echte Notices mit CPV am Prüfzeitpunkt. Keine Vollabdeckung. |
| Bekanntmachungsservice / oeffentlichevergabe.de (BKMS) | Deutsche Bekanntmachungen, nationale und EU, CC0 eForms/CSV/OCDS | Read-only eForms-ZIP-Adapter + synthetische Tests + CI Live-Probe vorbereitet; DB-Quelle deaktiviert, keine Cloud-Importe. Vor Aktivierung Änderungs-/Rücknahme-/Versionsverarbeitung, exakte TED-Überschneidungen und Link/Frist anhand realer Daten prüfen. |
| bund.dev | Entwicklerkatalog / Verweise auf offizielle APIs | Keine eigenständige Auftragsquelle. |
| service.bund.de, eVergabe-Online, DB Vergabeportal | Originalportale; Datensätze können in TED/BKMS enthalten sein | Direkte zusätzliche kommerzielle Abruf-/Weiterverwendungsrechte nicht bestätigt; nicht parallel importieren ohne Prüfung. |
| vergabe.NRW, Bayern, evergabe.de, subreport ELViS | regionale/technische Plattformen | Eigenständige Abruf- und Wiederverwendungsrechte je Anbieter offen. Kein Scraping, kein doppelter Import. |
| DTVP | Vergabeportal | AGB für Unternehmen verbieten systematische Abrufe zur Anreicherung eigener kommerzieller Angebote. Nicht direkt integrieren ohne ausdrückliche Vereinbarung. |
| DTAD, ibau, Building Radar | kommerzielle Bau-/Projektinformationen | Keine Lizenz erworben. Preis und kommerzielle Weitergabe/Anzeige hinter Abo vor Integration klären. |
| AUSSCHREIBEN.DE, Heinze | Leistungsverzeichnisse/Produktdaten/Planung | Kein Ersatz für offene Aufträge; nur später bei Bedarf und geklärten Lizenzen. |
## Technische Änderungen
- docs/marketplace-v3-catalog.sql: entitlement + catalog_settings, server-only catalog, alte Public-Job-Projektion auf Premium begrenzt, Owner-Preis, TED-Autopublikation (nur aktive, erlaubte Informationsquelle, null Provision).
- docs/marketplace-v3-cpv.sql: validierte CPV-Codes speichern und durchsuchen, TED-RPC ersetzt; keine Veränderung an Provisionen.
- docs/marketplace-v3-premium-intake.sql: kontrollierte Premium-Anfrage für verifizierte Staging-Konten; E-Mail serverseitig.
- cloud-index.ts / Edge gw-v2 v5: catalog, basic_price, premium_request; Identität über Auth + Tester-Allowlist, keine Client-Rollen oder bezahlte Selbstaktivierung.
- marketplace-staging.js: getrennte Navigation, Free/Basic/Sperrzähler, Premium/SOS-Testformular, vier Sprachen. Keine öffentliche Website bereitgestellt, nur lokaler Launcher.
- Cloud Cron TED 30 Min: Import, anschließend automatische Publikation zulässiger öffentlicher Notices nur in Staging. Premium/Legacy nicht automatisch publizieren. BKMS Quelle deaktiviert. Erster TED-Erweiterungslauf 40 neu, 10 Duplikate, 50 mit CPV. HTTP-Katalog 200: 10 sichtbar, 40 gesperrt, page 99 -> 1. Premium-Liste leer. Ohne Auth Preis/Anfrage HTTP 401. Rollback-Figur testete gezielte Suche/alte Projektion ohne Datenleck; kein Testdatensatz zurückgeblieben. SQL-Entitlement-/Browser-/BKMS-CI Tests hinzugefügt; Ergebnis separat prüfen.
- Der Free-Slice rotiert mit neuen veröffentlichten Daten; keine Lifetime-Quote pro Person. Originaldaten sind öffentlich anderweitig zugänglich, kein DRM. Für echte Abdeckung: fortlaufende paginierte Importe nach Publikationszeit, Änderungen/Absagen, deduplizierte eForms-Notice-IDs (TED und BKMS), Quellenattribution, aktualisierte Fristen, feinere Gewerk-/Ortsklassifikation und Kostengrenzen. CPV-Klassifikation aktuell grob nach ersten zwei Ziffern.
## Quellen / Rechte
https://ted.europa.eu/en/legal-notice
https://docs.ted.europa.eu/api/latest/search.html
https://oeffentlichevergabe.de/ui/de/publicationPolicy
https://oeffentlichevergabe.de/documentation/swagger-ui/opendata/index.html
https://www.govdata.de/suche/daten/bekanntmachungen-offentlicher-auftraggeber-aus-bund-landern-und-kommunen
https://dtvp.de/agb-unternehmen/
## Offene Geschäfts- und Launch-Gates
- Kein persönliches Owner-Auth-Konto, keine Cloud-Registrierungsabnahme; alter Supabase-Zugriffsfehler bleibt. Keine produktive Migration.
- Vollständige Quellenabdeckung und ausreichende Nutzerbasis fehlen. Abo-Preis ist Annahme, nicht validierte Zahlungsbereitschaft. Kostenfreie Daten allein garantieren keinen Umsatz.
- Stripe Billing + Provisionszahlungen, abschließende Sicherheit, Geschäfts-/Datenschutz-/Vertragsfreigabe, erste zahlende Abonnenten. Kommerzielle externe Partnerschaften optional für neue Einnahmen, nicht Voraussetzung für den öffentlichen Open-Data-Katalog.

## Abnahme-Nachtrag
CI 48997292937: isolierte PostgreSQL-V3-Entitlement-Prüfungen (Free, aktives Basic, abgelaufenes Basic, Owner, Filter/Seiten-Bypass, alte Projektion) bestanden; 6 BKMS-Fixtures bestanden; echter Chromium-Cloud-Browsertest mit 10 sichtbaren/40 gesperrten Aufträgen und Basic-Tarifseite bestanden; TED-Lesetest bestanden. BKMS-Lesetest aus Tagesexport vom 11.12.2026: 306 normalisierte Bekanntmachungen mit zukünftiger Frist, keine Speicherung oder Veröffentlichung. Link-/Fristen-/Versionsabgleich, Vollständigkeit und quellenübergreifende Dublettenprüfung noch offen. Der vierte CI-Job für erneuten lokalen Supabase-Test war beim letzten Abruf noch nicht beendet. Kein echter Bezahltest oder persönlicher Cloud-Login.
