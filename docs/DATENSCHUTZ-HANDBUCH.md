# Gewerkora – internes Datenschutz-Handbuch (Prüfentwurf 0.1)
Stand 13.12.2026. Nur Arbeitsgrundlage. Keine Freigabe zur Verarbeitung realer Kundendaten. Zuständig: Inhaber; keine Datenschutzbeauftragtenbenennung behauptet. Keine personenbezogenen Daten oder Zugangsdaten in diesem öffentlichen Repository.

## A. Verzeichnis der Verarbeitungstätigkeiten (Art. 30 DSGVO)
Entwurf auf Grundlage der tatsächlich vorhandenen Tabellen und bekannten Dienste. Verantwortlicher/Kontakt aus geschütztem Firmenprofil, genaue Dienstleistergesellschaften und TOMs nach Prüfung ergänzen. Rechtsgrundlagen pro Fall prüfen; legitime Interessen dokumentieren. Jede Zeile erhält vor Freigabe finalen Zweck, betroffene Gruppen, Datenarten, Empfänger, Übermittlungen, Löschregel und Schutzmaßnahmen.

| Vorgang | Daten / Personen | Zweck / mögliche Grundlage | Empfänger / Speicher | Vorgeschlagene Löschregel (nicht aktiv) |
|---|---|---|---|---|
| Webzugriff | IP, Zeit, Request, Browserdaten, Besucher | Betrieb/Sicherheit, 6(1)f | Render, Supabase; Logs tatsächlich prüfen | 14–30 Tage für Routineprotokolle sofern notwendig; Vorfälle getrennt |
| Konto/Auth | Name/Firma, E-Mail, Auth-Metadaten, Verifizierung, Rollen | Konto, Vertrag, Sicherheit, 6(1)b/f | Supabase Auth, ggf. SMTP | Nach Kontolöschung nur erforderliche Nachweise/Ansprüche; Sessions widerrufen |
| Anfragen/SOS/Kontakt | Name, Kontakt, Gewerk, Ort, Budget, Projekt, Dringlichkeit | Bearbeitung, angeforderte vorvertragliche Maßnahmen 6(1)b; B2B-Ansprechpartner 6(1)f | Supabase, berechtigte interne Bearbeiter, ggf. geeignete Betriebe | Abgelehnt/ohne Vertrag: Vorschlag 90 Tage nach Abschluss, dokumentierte Ausnahme |
| Vermittlung | jobs, offers, awards, Nachrichten, case_work/notes/tasks/candidates, Kontakt | Vertrag/Anbahnung, Eignung, Beweissicherung 6(1)b/f | Beteiligte im erforderlichen Umfang, interne berechtigte Rollen | Nach Abschluss zweckbezogen prüfen; Nachweise für konkrete Ansprüche getrennt |
| Fachbetriebsprüfung | companies, company_contacts, candidate_checks, capacity_checks, externe Firmen/Qualifikationen | Eignung, Compliance, 6(1)b/f/c falls konkrete Pflicht | Intern, gegebenenfalls Auftraggeber im erforderlichen Umfang | Aktualität prüfen; veraltete Nachweise löschen, erforderliche Nachweise getrennt |
| Externe Recherche | external_firms, external_candidate_links, research_runs, sources, RGE/LEI, Ausschreibungen | Auftragsbezogene Suche, 6(1)f nach Abwägung | Supabase, Quellendienste; Art. 14 beachten | Relevanz laufend prüfen; Vorschlag 90 Tage ohne aktiven Anlass; keine Vorratswerbung |
| Mitgliedschaften/Alarme | entitlements, saved_searches, favorites, alert_preferences, tender_alerts | Vertrag, angeforderte Funktion, ggf. Einwilligung 6(1)a/b/f | Supabase, Resend nach Freigabe | Kündigung/Abmeldung respektieren; Suchpräferenzen bei Zweckfortfall entfernen |
| Kommunikation | contact_inbox, messages, customer_messages, mail outbox, Empfänger/Zustellstatus | Support, Vermittlung, Vertragskommunikation, 6(1)b/f | Zoho, Resend, Supabase | Routinekommunikation nach Zweckfortfall; geschäftliche und steuerliche Belege separat |
| Abrechnung | commissions, fee_drafts, Rechnungen, Zahlungsreferenzen, Vertragsnachweis | Abrechnung, Steuern, Ansprüche 6(1)b/c/f | Supabase, Steuerberatung, Behörden, Stripe geplant | Gesetzliche Aufbewahrung je Dokumentart und Fristbeginn prüfen; keine automatische Löschung |
| Administration | audit_log, owner_identity, staff_members/assignments, Sicherheitsereignisse | Zugriffskontrolle, Nachweis, 6(1)f/c | beschränkte Administratoren, ggf. Dienstleister | Zweckbezogen begrenzte Auditfristen; Vorfälle gesondert |
| Datenschutzrechte | Anfrage, notwendige Identitätsprüfung, Entscheidung, Antwortnachweis | gesetzliche Pflicht Art. 6(1)c i.V.m. Art. 12–22 | autorisierte Datenschutzbearbeitung, ggf. Dienstleister/Aufsicht | minimale Nachweisführung; Frist nach Beratung; Ausweiskopien nicht routinemäßig speichern |

Vorgaben: Keine echte Datenerfassung im Staging. Keine besonderen Kategorien als reguläre Formulardaten. Keine Daten von Kindern gezielt erheben; Alters-/Vertragsfähigkeit prüfen. Keine echten personenbezogenen Daten in GitHub, öffentlichen Logs oder Test-PDFs. Die tabellarischen Fristen sind Vorschläge, keine aktivierte Löschautomatik oder abschließend rechtlich bestätigte Fristen. Rechnungen, Handels-/Geschäftsbriefe und Aufzeichnungen getrennt nach steuerlicher Kategorie, Fristbeginn, Rechtsstreit und rechtlicher Pflicht beurteilen. Backup-Rotation und Wiederherstellung mit erneuter Löschung regeln. Art. 30-Ausnahme für kleine Betriebe nicht pauschal annehmen (regelmäßige Verarbeitung).

## B. AVV / internationale Übermittlungen
| Dienst | Zweck | Offizielle Vertragsseite | Status |
|---|---|---|---|
| Supabase | Datenbank, Auth, API | https://supabase.com/legal/customer-resources/data-processing-addendum | Anwendbarkeit, Vertragspartei, Projektregion, Unterauftragnehmer und Transfers prüfen |
| Render | Hosting | https://render.com/dpa | Vertragsumfang, Logs, Subprozessoren und Transfers prüfen |
| Zoho Mail | Postfach, Support | https://www.zoho.com/privacy.html | EU-Konto, DPA über Kontoverwaltung, Anbieterrolle prüfen |
| Resend | Transaktionsmail | https://resend.com/legal/dpa | Vertrag, Region, tatsächliche Zustell- und Logdaten prüfen |
| Stripe | geplant, keine Zahlungen aktiviert | https://stripe.com/legal/dpa | Rollen je Verarbeitung, vor Aktivierung prüfen |
| GitHub/Porkbun | Quellcode, Domain/DNS | jeweilige Vertragsdokumente | keine Kundendaten im Repo; tatsächliche Verarbeitung und Rollen prüfen |
Keine Verträge als abgeschlossen markieren, ohne Nachweis. In privatem Ordner je Anbieter Vertragsversion/Datum, akzeptierte Partei, Dienst, Subprozessorenliste, Region, Transfers, SCC/Angemessenheitsgrundlage falls erforderlich, Transferbewertung, TOMs und Lösch-/Exportregel sichern. Auch Supportzugriffe aus Drittstaaten bewerten. Änderungen der Anbieter dokumentieren.

## C. Rechteprozess (Art. 12–22)
1. Eingang über Datenschutzpostfach registrieren, Datum und Anliegen erfassen, vertrauliche Fallreferenz; nicht mit öffentlicher Supportwarteschlange vermischen. Gesetzliche Frist grundsätzlich ein Monat ab Eingang, Fristenberechnung und mögliche Verlängerung gesondert prüfen; Verlängerung begründen und im ersten Monat mitteilen. Interne Wiedervorlage vor Fristablauf.
2. Identität nur bei begründeten Zweifeln verhältnismäßig prüfen. Kein pauschales Ausweisverlangen. Gastanfragen und externe Firmenkontakte ohne Nutzerkonto ebenfalls berücksichtigen.
3. Datenbestände in Auth, Datenbank, Mail, externen Diensten und ggf. Backupindex ermitteln; Daten anderer Personen schützen. Auskunft und Kopie nach Art. 15, strukturierter Export nur im Anwendungsbereich Art. 20. Nicht einfach alle Datenbankzeilen ausgeben.
4. Bei Löschung Zweck, Anspruch, gesetzliche Pflichten und Ausnahmen prüfen; relevante Daten löschen/anonymisieren, sonst sperren/einschränken und begründen. Zugang/Sessions, Benachrichtigungen, Dienstleisterkopien, Wiederherstellungsprozesse berücksichtigen. Keine unüberlegte Kaskadenlöschung. Bei Berichtigung Empfängerinformation nach Art. 19 prüfen.
5. Antwort sicher an berechtigten Empfänger, kein Versand sensibler Daten an unbestätigte E-Mail. Ablehnung begründen und Beschwerdemöglichkeit mitteilen. Keine Gebühren außer gesetzlich zulässigen Ausnahmefällen. Ergebnis und Datum dokumentieren, unnötige Prüfunterlagen löschen.
Staging: gewerkora_privacy.test_requests und test_request_events sind ausschließlich fiktive Admin-Testtabellen, kein öffentlicher Eingang, kein Export/Lösch-Endpoint. Kein tatsächlicher Antrag oder Versand erzeugt. Die spätere Admin-Oberfläche, Identitätsnachweis und sichere Antwort erfordern eigene Abnahme.

## D. Technische und organisatorische Maßnahmen (Art. 32)
- Getrennte Test-/Produktivprojekte; Berechtigungen minimal, rollenbezogene RLS, service secrets nur serverseitig, MFA und kurze sensible Sessions; Zugriff bei Austritt entziehen. Kein Passwort oder Secret in Chat, Repo, Mail oder Logs.
- HTTPS, CSP, keine optionale Speicherung/Tracking zum Start; prüfen Netzwerk, Cookies, alle Seiten, Browser, Provider-Header, eingebettete Ressourcen. Sprache im Compliance-Zweig flüchtig. Keine Consent-Banner-Attrappe. Bei Tracking später Skripte und Requests vor Zustimmung sperren, granular ablehnen/widerrufen, Version und Beleg datensparsam.
- Auftraggeberdaten nicht ungeprüft veröffentlichen; Projektbeschreibungen redigieren; nur berechtigte Beteiligte, keine irreführende Kontaktfreigabe. Datenweitergabe vor Vertragsabschluss rechtlich prüfen.
- Datenbank- und Wiederherstellungstests, Schlüsselrotation, verschlüsselte Sicherungen gemäß Anbieterprüfung, Restore-Übung mit Löschkonzept. Prüfen Logging, Aufbewahrung, Warnungen und Incident-Erreichbarkeit.
- Unabhängige Sicherheitsabnahme, negative Tests je Rolle, Upload-/Dateiprüfung, Rate-Limits, Spam-Schutz, Schutz gegen IDOR, Session- und Replay-Fehler, Datenexport nur auf bestätigtem Weg.
- Datenschutz-Folgenabschätzung (Art. 35) vor risikoreicher Verarbeitung prüfen; Art. 37 DSGVO und § 38 BDSG zur DSB-Pflicht prüfen, Beschäftigtenzahl und tatsächlich datenverarbeitende Personen klären. Keine automatische Ablehnung von Personen allein anhand Scoring.

## E. Datenpanne (Art. 33/34)
Verdacht sofort intern erfassen, Zugriff stoppen, Beweise schützen und Inhaber informieren; keine unkontrollierten Löschaktionen. Zeitpunkt der Kenntnis, Art und Umfang, betroffene Gruppen, Folgen, Maßnahmen, Kontakt und Risikobewertung dokumentieren. Soweit meldepflichtig, unverzüglich und möglichst binnen 72 Stunden nach Kenntnis an zuständige Aufsicht melden; bei hohem Risiko Betroffene unverzüglich informieren, sofern keine Ausnahme. Auch nicht meldepflichtige Verletzungen dokumentieren. LfDI RLP: https://www.datenschutz.rlp.de/service/kontakt. Meldepflicht nicht von Rechnungsfreigabe abhängig machen.
## F. Freigabekriterien
Finale Art. 13/14-Hinweise, Impressum und tatsächliche Anbieterangaben; AVV-Nachweise und Transferprüfung; Lösch- und Archivfristen, getestete Rechte- und Incident-Prozesse; Datenfluss- und Browseraudit; DSB/DSFA-Prüfung; Rechtsprüfung und explizite Freigabe. Keine echten Kundendaten oder Tracking vor Freigabe. Der derzeitige Entwurf ist keine DSGVO-Zertifizierung.
