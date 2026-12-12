# Gewerkora 2.0 – Entwicklungsstand / Übergabe
Stand: 12.12.2026. Branch: gewerkora-marketplace-v2. Ausgangspunkt: main 7b8e9d85a51f8b877d1f19b58036a013fbec7a3c.
## Verbindliche Nutzerentscheidungen
- Branchenübergreifende B2B-Auftragsvermittlung, keine Beschränkung auf Personal, Bau oder IT. Normale Anfragen und SOS ohne Konto bleiben; registrierte Firmen können zusätzlich eigene Aufträge einstellen und Angebote abgeben.
- Eigentümer allein genehmigt Firmen, Veröffentlichung, Vergabe und abschließende Kontaktfreigabe. Auftraggeber bestimmt den Auftragnehmer; beide Parteien müssen wirksam zustimmen. Keine automatische Vergabe im Startmodus.
- Geplante Startkonditionen 5 % normale Vermittlung, 10 % SOS, je Auftrag konfigurierbar vor Veröffentlichung; Angebots-Provisionssatz wird eingefroren. Betrag in Cent; EUR-Pilot.
- Informationsausschreibungen sind keine provisionsfähigen Aufträge; Partnerangebote erst nach ausdrücklicher vertraglicher Erlaubnis. Keine Werbevorfinanzierung; keine eigene laufende Kundenakquise als Geschäftsgrundlage; maximal 1.000 EUR einmaliges Budget.
- Nutzer hat die verbindliche Partnergewinnung, abschließende Supabase-Sicherheitsprüfung und Stripe-Einrichtung ans Ende der technischen Umsetzung, vor die Live-Freigabe verschoben. Sicherheit von Beginn an berücksichtigen. Keine echte Kundenannahme vor diesen Gates.
## Neu in diesem Branch
- marketplace-preview.html: eigenständige responsive Entwicklungsoberfläche (DE), vollständig fiktiv, mit Rollenwechsel, Registrierung, Suche/Filter, normalen/SOS-Anfragen, Firmenaufträgen, Angebotsabgabe, Freigaben, Testimport und Audit.
- marketplace-core.js: isolierter, speicherinterner Workflow, Beträge in Cent, 32 Regressionstests. Keine Netzwerkzugriffe, keine echten Anmeldungen, kein LocalStorage. Rollenwechsel ist Simulation und KEINE Sicherheitsfunktion.
- marketplace-test.js: ohne Bibliotheken reproduzierbarer Testlauf.
- docs/marketplace-v2-schema-draft.sql: separat geplantes, nicht exponiertes serverseitiges Schema mit Firmen, Kontakten, Quellen, Aufträgen, Angeboten, Vergaben, Provisionen und Audit. SQL-Transaktionsroutinen für die Kernabläufe. Entwurf, nicht angewendet, nicht gegen PostgreSQL getestet; keine Migration, kein Zahlungs-Write-Endpunkt. Ein geprüfter Server muss Identität aus verifiziertem Token ableiten; p_actor darf niemals aus dem Client übernommen werden. RLS/Grants und sämtliche Zugriffe später in isolierter Staging-Datenbank überprüfen.
## Demo verwenden
1. Branch auf GitHub auswählen oder ZIP herunterladen; lokal entpacken.
2. marketplace-preview.html öffnen. Nur fiktive Daten eingeben. Die vorhandene Website und das Cockpit sind separat verlinkt.
3. Muster Fachbetrieb GmbH wählen; auf Muster Büroreinigung bieten und fiktiven Provisionsbedingungen zustimmen.
4. Muster Auftraggeber GmbH wählen; Mein Unternehmen > Auftrag > Angebot auswählen.
5. Eigentümer wählen; Freigabezentrale > Vergabe freigeben.
6. Auftraggeber und Auftragnehmer getrennt auswählen und jeweils Vertrag bestätigen. Identitäten werden in der Demo nach Freigabe zur Vertragsprüfung dargestellt. Produktionsvertragsschluss und gesetzlich erforderliche Angaben müssen vorab juristisch geprüft werden.
7. Eigentümer: Zahlung ausdrücklich simulieren; erst danach Kontakte freigeben. Kein Geld wird eingezogen. Eine simulierte Zahlung gilt nie als echter Umsatz.
8. SOS-Anfrage aus dem Gastmodus senden, vom Eigentümer veröffentlichen, Firmenangebot abgeben; Gastzustimmung im Demo-Owner-Modus dokumentieren. In Produktion tatsächlichen Zustimmungsnachweis sicher erfassen.
9. Neue Firmenregistrierung bleibt bis zur Eigentümerfreigabe gesperrt. Externe Testinformationen sind ohne Provision und ohne interne Angebotsabgabe. Reset löscht die Demo-Daten.
## Prüfungen
- Reproduzierbar mit Node: `node marketplace-test.js` im Repo-Stamm.
- 32 Kernprüfungen erfolgreich in der Entwicklungsumgebung ausgeführt; Inline-JS syntaktisch kompiliert. Keine vollständige Browser-, Datenbank-, Last-, Sicherheits- oder Live-Integrationstestung durchgeführt.
## Nächste technische Arbeit (Priorität)
1. Backend-/Staging-Konzept mit bestehenden sc_*-Funktionen, tatsächlicher Owner-Identität, Auth und einem vollständigen Code-/DB-Backup abgleichen. Keine alten Tabellen überschreiben.
2. Registrierungs- und Auth-Flows mit Bestätigung, Missbrauchsschutz, serverseitiger Identitätsprüfung und Rollenverwaltung erstellen. Gastanfragen/SOS aus bisherigem sc-intake in Freigabeprozess integrieren (keine Duplikate).
3. Server-API implementieren: nur erlaubte Felder und eigene Datensätze, serverseitig kontrollierte Zustandsübergänge, transaktionale Vergabe, überprüfte Provisionsbedingungen, sichere Kommunikation, echte Vertragsnachweise, Kontaktfreigabe und unveränderbares Audit. Staging-Test für anon, fremde Firmen, gesperrte Firmen, Eigentümer, Race Conditions und doppelte Events.
4. Bestehende Navigation, Portal und Arbeitscockpit mit neuer Oberfläche verbinden. Alte Formulare, Trackingsystem und Datenschutztexte erhalten; keine erzwungene Migration.
5. Externe Quellenadapter: offene Daten, z.B. TED, als Informationsaufträge; Partner-API erst nach Zusage. Deduplizierung, Fristen, Rechte, Fehlerprotokoll, Matching und Benachrichtigungen. DE/EN/FR/RU, mobile Tests.
6. Danach verbindliche Partnerverträge (uShip ist Kandidat, nicht Partner), Supabase-Advisors und Sicherheitsbereinigung, Stripe (signierte Webhooks, idempotenter Zahlungsabgleich, Rückbuchungen, kein fremder Geldfluss), rechtliche Startfreigabe. Konfigurationsschalter launchApproved bleibt bis dahin false.
7. Live-Freigabe erst nach vollständiger Abnahme; erster echter Zahlungseingang ist das Geschäftsziel, keine Garantie.
## Unverändert / nicht erledigt
main und die produktive Supabase-Datenbank sind unberührt. Keine bezahlten Dienste aktiviert, keine externen Verträge unterschrieben, keine Zahlungen oder echten Kunden angenommen. Vorher gemeldete Supabase-Advisors-/Migrationsblocker sind offen. Keine vollständige Datenbanksicherung erstellt. Partnerintegration, echte Authentifizierung und persistente API, Zahlung, Mehrsprachigkeit und Live-Freigabe sind offen.
