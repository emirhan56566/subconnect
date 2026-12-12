# Gewerkora 2.0 – Entwicklungsstand / Übergabe
Stand: 12.12.2026. Branch: gewerkora-marketplace-v2. Ausgangspunkt: main 7b8e9d85a51f8b877d1f19b58036a013fbec7a3c.

## Verbindliche Nutzerentscheidungen
- Branchenübergreifende B2B-Auftragsvermittlung, keine Beschränkung auf einzelne Branchen. Normale Anfragen und SOS ohne Konto bleiben; registrierte Firmen können zusätzlich eigene Aufträge einstellen und Angebote abgeben.
- Eigentümer allein genehmigt Firmen, Veröffentlichung, Vergabe und abschließende Kontaktfreigabe. Auftraggeber bestimmt den Auftragnehmer; beide Parteien müssen wirksam zustimmen. Keine automatische Vergabe im Startmodus.
- Geplante Startkonditionen 5 % normal, 10 % SOS, individuell vor Veröffentlichung einstellbar. Angebots-Provisionssatz wird eingefroren. EUR-Pilot, Beträge in Cent.
- Informationsausschreibungen sind keine provisionsfähigen Aufträge; Partnerangebote erst nach ausdrücklicher vertraglicher Erlaubnis. Keine Werbevorfinanzierung; keine eigene laufende Kundenakquise als Geschäftsgrundlage; maximal 1.000 EUR einmaliges Budget.
- Nutzer hat verbindliche Partnergewinnung, abschließende Supabase-Sicherheitsprüfung und Stripe-Einrichtung ans Ende der technischen Umsetzung, vor Live-Freigabe verschoben. Sicherheit von Beginn an berücksichtigen.

## Programmierstand (nur Entwicklungsbranch)
- marketplace-preview.html / marketplace-core.js: isolierte, vollständig fiktive Demo (DE), Rollenwechsel, Registrierung, Suche, normale/SOS-Anfragen, Firmenaufträge, Angebote, Freigaben, Testzahlung und Audit. 32 Kernprüfungen. Nicht mit Produktionsautorisierung verwechseln.
- docs/marketplace-v2-schema-draft.sql: privates, standardmäßig gesperrtes Schema, Firmen, Kontakte, Quellen, Aufträge, Angebote, Vergaben, Provisionen, Audit, Transaktionsroutinen.
- docs/marketplace-v2-server-extension.sql: persistente Nachrichten, Firmen- und Eigentümerbenachrichtigungen, dedupliziertes Matching bei freigegebenen internen Aufträgen (exakte Branche/Region bzw. Remote/International), Besitzer-Freigaben, server-only Dispatch und öffentliches begrenztes Auftragslesemodell. TED-Import als Informationsdatensätze, keine automatische Veröffentlichung. Eigentümer kann alte normale/SOS-Vorgänge anhand einer geprüften Referenz manuell übernehmen; Altvorgangs-Deduplizierung. Keine automatische Übernahme aus sc_* implementiert.
- supabase/functions/gw-v2/index.ts: Edge-API mit verifizierter Identität über Auth-User-Endpunkt, bestätigter E-Mail, festgelegten Aktionen, Origin-Prüfung, Größenlimits, serverseitigem Actor und standardmäßig deaktivierter Staging-Freigabe. Eigener geheimnisgeschützter TED-Worker; keine echte Zahlungsbestätigung. Keine Bereitstellung durchgeführt.
- supabase/functions/gw-v2/ted-adapter.js: begrenzter TED-Adapter, Frist-/ID-Prüfung, CPV-Näherung, Duplikatfilter. Maximal drei Seiten à 100 Notices pro Abruf; keine vollständige Abdeckung. Ältere Bekanntmachungen/Korrekturen und Lose brauchen weitere Prüfung. Keine echte TED-API-Antwort abgerufen.
- docs/marketplace-v2-ted-cron-draft.sql: optionaler 30-Minuten-Zeitplan per Cron/Vault, nicht installiert. Nur dediziertes Worker-Geheimnis; Queue-Zugriff prüfen.
- marketplace-staging.html / marketplace-staging.js: responsive Oberfläche, vier UI-Sprachen DE/EN/FR/RU, echte Auth-REST-Aufrufe vorbereitet, Firmenregistrierung nach E-Mail-Bestätigung, Freigaben, öffentliches Lesen freigegebener Jobs, Angebote, Nachrichten, Benachrichtigungen. Inhalte von Nutzern/Quellen werden nicht maschinell übersetzt. Alte Formulare/Cockpit bleiben deutsch. Login-Sitzung nur im Speicher, Sprache lokal gespeichert.
- marketplace-staging-config.js: absichtlich deaktiviert, keine Produktiv-URL oder Schlüssel. Nur isoliertes, autorisiertes Staging-Projekt konfigurieren.
- index.html, admin.html, portal.html: additive Links zur neuen Oberfläche; normale Anfrage und SOS sind weiterhin die alten Formulare. Arbeitscockpit-Link nur in alter Eigentümeransicht; neue Authentifizierung separat. Keine gemeinsame Sitzung oder automatische Migration.
- marketplace-test.js / marketplace-staging-test.cjs: reproduzierbare Kern-, Importfixture- und statische Prüfungen.

## Tatsächlich durchgeführt / nicht durchgeführt
- 32 Demo-Workflow-Prüfungen und 10 TED-Fixture-Prüfungen bestanden; 90 Übersetzungsschlüssel mit jeweils vier nichtleeren Einträgen; sechs statische Guard-Checks; JavaScript syntaktisch kompiliert. Das sind keine PostgreSQL-/Auth-/Edge-Laufzeit-/Browser-/Live- oder Sicherheitsaudits.
- Supabase lesender Statusversuch scheiterte mit PostgreSQL 28P01 (Authentifizierung postgres fehlgeschlagen). Keine Passwörter angefordert oder geändert; keine Migration, Funktion, Cron, Auth-Konto oder Zahlungsanbieter aktiviert. Changelog-URL war nicht erreichbar; relevante Supabase-Auth-Dokumentation und Cron-Dokumentation wurden geprüft.
- Keine vollständige Datenbank-/Code-Backup-Erstellung in diesem Schritt; main bleibt unberührt, die Entwurfs-PR ist nicht zusammengeführt. Keine echten Aufträge, Umsätze oder Partnerverträge. Keine zusätzlichen Ausgaben.

## Lokale Demo
Branch als ZIP entpacken und marketplace-preview.html öffnen. Nur fiktive Daten. Mit Muster-Auftraggeber und Fachbetrieb Angebot, Auswahl, Eigentümerfreigabe, beide Vertragsbestätigungen, simulierte Zahlung und Kontaktfreigabe testen. Fiktive Gast-/SOS-Aufträge benötigen Eigentümerfreigabe. Die neue marketplace-staging.html bleibt ohne Staging-Konfiguration absichtlich deaktiviert.
Node im Repo-Stamm: node marketplace-test.js und node marketplace-staging-test.cjs.

## Nächste technische Schritte und Abnahme
1. Wiederherstellung des autorisierten Supabase-Verwaltungszugriffs; keine Zugangsdaten im Chat. Vor Änderungen vollständige Code-/DB-Sicherung und bestehende sc_*-Struktur prüfen. Separates, nicht öffentliches Staging-Projekt verwenden; Kosten vorab klären. Keine Produktivdaten in Staging.
2. Beide SQL-Entwürfe auf leerer Staging-Datenbank in dokumentierter Reihenfolge installieren und verifizieren; offizielle Supabase-Migrationen erst nach Prüfung erzeugen. DB-Advisors bereits während Entwicklung nutzen; abschließende Sicherheitsabnahme weiterhin am Ende. Eigentümer-UUID ausschließlich nach Prüfung des echten Auth-Kontos durch vertrauenswürdige Administration setzen. Auth-Signup, E-Mail-Bestätigung, Session-Revoke, Missbrauchsschutz, Rollen und Rechte testen. Keine service_role-Schlüssel im Browser.
3. Edge gw-v2 ausschließlich im Staging deployen; verify_jwt-Konfiguration für den selbst überprüften User-/Worker-Endpunkt bewusst prüfen, keine alte Funktion überschreiben. GW_V2_ORIGIN, GW_V2_STAGING_ENABLED, GW_V2_TED_ENABLED und Worker-Secret als Serverkonfiguration setzen, nach Installation erst die Staging-DB-Gates freischalten. Browser-Konfiguration ausschließlich URL und Publishable Key. Testfälle: Anonymität, fremde Firmen, gesperrte Firmen, Owner-Rolle, verlorene Sessions, Race Conditions, E-Mail-Bestätigung, echte Persistenz, Kontakte, Nachrichteneinsicht, Zahlungsausfall. Rechtliche Vertragsidentitäten/Unterlagen vor bindendem Vertrag gewährleisten; Testprovisionsbedingungen sind keine echten AGB.
4. Alte Intake-Referenzen mit realer sc_*-Struktur abgleichen und automatische, datensparsame, idempotente Übergabe entwickeln. Aktuell manuelle, referenzbasierte Übernahme. Firmenverifizierung ist bisher manuelle Freigabe, keine automatisierte Registerprüfung. Matching später um Regioncodes, Radius, mehrere Branchen, Kapazität erweitern. Nachrichten derzeit ausschließlich Gewerkora <-> beteiligte Firma; In-App-Benachrichtigungen, keine E-Mail/SMS/Push. Ergänzen: Gastzustimmung, E-Mail-Reset, Support und Betriebsüberwachung.
5. TED echten Testabruf durchführen, Syntax, Notice-Typen, CPV, Fristen, Nutzungsrechte, Aktualisierung/Abmeldung, Pagination und Dubletten prüfen. Quelle freigeben, Cron mit dediziertem Worker-Geheimnis einschalten, echte Importprotokolle prüfen. Informationsdaten bleiben ohne Provision und verlangen Original-Vergabeweg.
6. Vollständige Browser-/Mobil-/Sprachtests, SQL-Autorisierung und Last-/Missbrauchstests, Integrationsabnahme. Finale Texte der Altanfragen, AGB, Datenschutz und rechtlichen Angaben prüfen.
7. Wie vom Nutzer vorgegeben am Ende: verbindliche kommerzielle Partner (uShip ist Kandidat, kein Vertrag), abschließende Supabase-Sicherheitsprüfung und Stripe-Zahlungssystem (signierte Webhooks, idempotenter Zahlungsabgleich, Rückbuchungen, kein fremder Geldfluss). Rechtliche Freigabe. launchApproved bleibt bis dahin false. Erst dann echte Kunden und Aufträge. Ziel erster Zahlungseingang, keine Garantie.

## Quellen
- https://docs.ted.europa.eu/api/latest/search.html
- https://supabase.com/docs/guides/auth/jwts
- https://supabase.com/docs/guides/functions/schedule-functions

## Nachtrag – technische Integration und Abnahme
Die folgenden Ergebnisse ersetzen widersprechende ältere Statusangaben:
- Supabase Cloud subconnect weiterhin ACTIVE_HEALTHY, SQL-Zugriff weiterhin 28P01. Keine Passwortänderung oder Cloud-Ressource angelegt.
- GitHub Actions Run 48993834510 erfolgreich in allen drei Jobs: 32 Demo-Workflow-Tests, 13 TED-Fixture-Tests, 93 Sprachschlüssel in vier Sprachen, 6 statische Checks, echte isolierte PostgreSQL-17.5-Integration, Chromium-Browsertest (Anmeldung dort gemockt), tatsächliche lokale Supabase-Auth/Edge/DB-Integration (echter Signup/Login, verifizierter User, Matching, Vergabe und Provisionssperre) sowie echter TED-HTTP-Abruf (10/10 normalisiert). Keine SMTP-/Cloud- oder umfassende Sicherheitsabnahme.
- Neue Legacy-Brücke (docs/marketplace-v2-legacy-bridge.sql) übernimmt geeignete fiktive Altanfragen idempotent mit privatem Kontakt, auch telefonische SOS ohne E-Mail. Veröffentlichung erst nach Eigentümerprüfung. Fünf-Minuten-Cron vorbereitet, nicht installiert. Keine Produktionsdaten übernommen.
- TED-Parser unterstützt reale Datumsangaben mit Zeitzonen-Suffix. Externe Quelle weiterhin nur Information, keine Provision.
- Staging-Konfiguration weiterhin deaktiviert. Runbook: docs/marketplace-v2-staging-runbook.md. Neue End-to-End-Worker-Prüfung in CI vorbereitet; Run 48994023180 bei Erstellung dieses Nachtrags noch nicht vollständig abgeschlossen.
- Nächster Blocker: Supabase-Dashboard SQL Editor prüfen und Organisation/Kosten für eigenständiges Cloud-Staging bestätigen. Kein Produktiv-Deployment oder Live-Import. Partnerverträge, Stripe und endgültige Sicherheitsabnahme bleiben wie vereinbart am Schluss.
