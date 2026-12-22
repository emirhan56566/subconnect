# Gewerkora – Datenschutzfreigabe / Arbeitsprotokoll
Stand 13.12.2026. Interne Entscheidungsgrundlage, keine Freigabe und kein Nachweis einer Rechtsberatung.

## 1. Checkliste und belegter Status
1. Unternehmensdaten: Inhaber hat die Angaben im vorherigen Chat durch die ersten beiden markierten Kontrollfelder bestätigt. Unternehmensprofil Einzelunternehmen, Deutschland. Keine erneute Veröffentlichung von Privatdaten in diesem Dokument.
2. Datenschutzkontakt: Erreichbarkeit vom Inhaber als bestätigt markiert; kein eigener Testversand durchgeführt. Betreiber muss Postfach regelmäßig überwachen.
3. AVV: öffentliche Vertragsbedingungen geprüft; accountbezogener Nachweis/Vertragspartner und tatsächlich akzeptierte Vertragsversion noch zu dokumentieren.
4. Drittland: erste Datenfluss- und Transferinventur unten, endgültige Bewertung einschließlich Unterauftragnehmer und vertragsbezogener Garantien offen.
5. Löschung: konkreter Vorschlag und Verfahren unten; noch nicht als verbindliche Frist beschlossen oder technisch umgesetzt. Keine automatische Löschung.
6. DSB: Vorprüfung, keine abschließende Entscheidung; aktive interne Mitarbeiterkonten 0 zum Prüfzeitpunkt. Zahl der tatsächlich ständig verarbeitenden Personen und Art der Vermittlung prüfen, insbesondere geschäftsmäßige Datenübermittlung nach § 38 BDSG.
7. Technischer Audit: statischer Quellcode und Datenbankzugriff geprüft; tatsächlicher Browser-/Netzwerk-/Cookie-Test sowie Anbieterlogs und Sicherungen nicht vollständig abgenommen.
8. Impressum: Pflichtangaben nach § 5 DDG abgeglichen; finales Impressum noch nicht veröffentlicht. USt-IdNr. im Datenbankprofil nicht eingetragen. W-IdNr., Register-/Erlaubnispflichten und schnelle Kontaktmöglichkeit vom Inhaber bestätigen.

## 2. Anbieterregister / Datenflüsse
| Anbieter | Einsatz | Daten | Ort / Transfergrundlage, Stand der Vorprüfung |
| --- | --- | --- | --- |
| Render Services Inc. | statische Weboberfläche, CDN | IP, HTTP-Metadaten und technische Logs, statische Inhalte | globales CDN, US-Anbieter; DPF-Register aktiv (Nicht-HR); DPA Teil der Terms, SCC je nach Transfer |
| Supabase | primäre DB, Auth, Edge Functions, API, Logs | Anfrage, Kontakt, Statuscode-Hash, Benutzer-/Geschäftsdaten, Zugriffsmetadaten | live DB-Projekt eu-central-1 Frankfurt; weltweit mögliche Edge-/Support-/Unterauftragnehmerverarbeitung; DPA und SCC, Anbieter-TIA für USA und Singapur verfügbar. |
| Resend / Plus Five Five Inc. | E-Mail, aktuell eingeschränkter Testversand | im späteren Versand Adresse, Nachricht, Zustellmetadaten | gespeicherte E-Mail-Daten laut Anbieter USA; Versandregion ist kein Speicherort. DPA automatisch Bestandteil Terms, SCC; Anbieter nennt DPF, Register und Geltung vor Einsatz prüfen. 30 Tage E-Mail/Logs auf Free/Pro/Scale, sofern zutreffender Tarif. |
| GitHub | Code, Versionierung, Build | Entwickler-/Accountdaten und Quellcode | kein Kundenakten-, Dump- oder Belegspeicher; konkrete Nutzung und accountbezogene Vertragsgrundlage prüfen |
| Geschäftliches Postfach / Domain / weitere Partner | manuelle Kommunikation / Betrieb | abhängig vom Dienst | Anbieter und Datenzugriff vom Inhaber benennen; AVV Art. 28 bzw. eigenständige oder gemeinsame Verantwortlichkeit Art. 26 prüfen. |

Kundenformular sendet an Supabase Edge/DB; keine automatische Weitergabe an Fachbetriebe, kein produktiver Kunden-/Newsletterversand, kein externer KI-Zugriff auf echte Anfragen. Partnerdaten nur zweckgebunden nach erforderlicher Prüfung; bei neuer Integration Datenschutzhinweise vorher ergänzen. Keine Bankanbindung. Keine pauschale EU-Datenresidenzzusage.

Quellen (geprüft 13.12.2026):
- https://render.com/terms ; https://render.com/dpa ; https://render.com/trust ; https://render.com/docs/static-sites ; https://www.dataprivacyframework.gov/participant/9348
- https://supabase.com/legal/customer-resources/data-processing-addendum ; https://supabase.com/legal/customer-resources/subprocessor-list ; https://supabase.com/legal/privacy-resources/data-residency-and-transfers-faq ; https://supabase.com/docs/guides/observability/logs
- https://resend.com/legal/dpa ; https://resend.com/legal/subprocessors ; https://resend.com/security/gdpr ; https://resend.com/security
- https://github.com/customer-terms/github-data-protection-agreement
Anbieter-AVV sind nicht durch Chat bestätigt oder neu unterschrieben. Vertragsversion, Firmenkonto, Akzeptanz/Vertragsbezug, Subprocessor-Liste und relevante Garantien intern ablegen. Keine Verträge oder Kundendaten in öffentliches Repository. Anbieteränderungsmitteilungen abonnieren. Postfachanbieter ergänzen. Transfers einschließlich Zugriff/Support, Weiterübermittlungen und Schutzmaßnahmen einzeln bewerten; Anbieter-TIA allein ist keine abschließende eigene Prüfung.

## 3. Lösch- und Aufbewahrungskonzept (Vorschlag, Freigabe erforderlich)
| Datenklasse | Regel / Auslöser |
| --- | --- |
| Unverbindliche Anfragen ohne Fortgang | Prüfung nach 6 Monaten ab letzter relevanter Kommunikation bzw. Abschluss; löschen/anonymisieren, wenn keine Pflicht/Ansprüche bestehen. |
| Laufende Vermittlung | bis Abschluss und erforderlicher Nachbetreuung; danach Zweck und Rechtsgrundlage je Datenklasse prüfen. |
| Erforderliche Nachweise bei Ansprüchen | regelmäßig bis Ablauf der relevanten Verjährung (häufig 3 Jahre ab Jahresende nach §§ 195,199 BGB), nur erforderliche Daten; Streitfälle/gesetzliche Ausnahmen berücksichtigen. |
| Steuer-/Handelsunterlagen | soweit anwendbar 8 Jahre Buchungsbelege, 6 Jahre Geschäftsbriefe, 10 Jahre Bücher/Abschlüsse nach § 147 AO / § 257 HGB; Fristbeginn und Verlängerungen je Unterlage beachten. |
| Statuscode | Abrufberechtigung 30 Tage; Ablauf ist keine Datenlöschung. Abgelaufene Hashes/Rate-Limit-Daten nach Abgleich der Referenzen separat bereinigen. |
| Sicherheitslogs | Supabase API/DB Free laut Anbieter 1 Tag; eigene Auditlogs, Render-Logs und tatsächliche Anbieterfristen separat inventarisieren; vorgeschlagen 30 Tage für routinemäßige eigene technische Logs, längere begründete Sicherheitsfälle getrennt. |
| Newsletter | derzeit nicht produktiv; später Einwilligung/Nachweis und Sperrliste nur soweit erforderlich. |
| Sicherungen | vorgeschlagen verschlüsselt, rollierend 30 Tage mit separatem Restore-Test; Löschungen nach Wiederherstellung erneut anwenden. Noch keine bestätigte Sicherung. |
Verfahren: monatliche fälligkeitsbasierte Prüfung; Identität, Dateninventar, gesetzliche Sperren und Rechtsstreit prüfen; nur nicht mehr benötigte Datensätze/Dateien und Kopien beim Auftragsverarbeiter löschen; ggf. Zugriff einschränken statt löschen; Löschentscheidung ohne unnötige personenbezogene Kopie dokumentieren. Keine pauschalen Cascades oder Umgehung append-only Nachweise. Datenschutzanfragen zeitnah registrieren, binnen eines Monats beantworten (gesetzliche Verlängerung bei Begründung möglich); Exporte nur nach Identitäts-/Berechtigungsprüfung über sicheren Kanal. Verfahren und Wiederherstellung vor produktiver Annahme mit fiktiven Daten abnehmen. Derzeitiger Datenschutz-Testbereich nicht öffentlich angebunden; kein vollständiger Löschworkflow.

## 4. DSB / Risikoprüfung
§ 38 BDSG: regelmäßig mindestens 20 ständig automatisiert verarbeitende Personen; unabhängig davon u.a. DSFA-pflichtige Verarbeitungen oder geschäftsmäßige Verarbeitung zum Zweck der Übermittlung. Art. 37 DSGVO: u.a. umfangreiche regelmäßige/systematische Überwachung bzw. umfangreiche besondere Datenkategorien als Kerntätigkeit. Keine pauschale Befreiung wegen Einzelunternehmen. Für Vermittlungsmodell gesondert klären, ob Datenübermittlung selbst Geschäftsgegenstand ist oder nur Nebenfolge der Vermittlung. Bestehender Pilot rein interne unverbindliche Bearbeitung, keine automatische Weitergabe; tatsächliche Partnerzugriffe und geplantes Geschäftsmodell erheben. Bei Zweifel LfDI oder Fachanwalt konsultieren und Entscheidung dokumentieren. DSFA-Schwellenprüfung vor weiterem Matching/Profiling/Partnerfreigaben.

## 5. Technische Feststellungen
Geprüft: marketplace-staging.js/html und scripts/build-hosted-staging.mjs. Keine Referenzen zu localStorage, sessionStorage, document.cookie, indexedDB, navigator.sendBeacon oder Service Worker im Hauptskript. Statisches HTML lädt lokale Skripte; Build-CSP beschränkt Skripte auf eigene Origin, Verbindungen auf Supabase, Bilder auf self/data; keine optionalen Werbe-/Analyseanbieter im untersuchten Hauptcode erkennbar. Externe Links (z.B. GeoNames/GLEIF/data.gouv.fr) separat beim Klick beachten. Keine Garantie für HTTP-Header/Cookies/CDN oder alle Browserpfade. Browser-Netzwerk und Speicher auf Startseite, Anfrage, Status, Login und Ablehnung von optionalen Diensten mit fiktiven Daten prüfen. § 25 TDDDG: notwendige Endgerätezugriffe von optionalen unterscheiden. Datenbank: 0 private Tabellen ohne RLS oder mit direktem anon/auth SELECT; zwei bekannte Supabase-Warnungen bleiben. Echter Eingang aus, 0 echte Anfragen, keine Freigabe umgangen.

## 6. Inhaberentscheidungen
- Firmenkonten und Vertragsnachweise zu Render, Supabase, Resend; Postfachanbieter und weitere Firmen mit tatsächlichem Zugriff benennen. Keine Passwörter/API-Schlüssel weitergeben.
- USt-IdNr./W-IdNr. vorhanden? Registereintrag, erlaubnispflichtige Tätigkeit, geschäftliche Kontaktmöglichkeit bestätigen. Steuernummer nicht im Impressum veröffentlichen.
- Zahl tatsächlich verarbeitender Personen, Partnerrolle, geplante Datenübermittlungen bestätigen; DSB-/DSFA-Prüfung vervollständigen.
- Fristenentwurf freigeben oder ändern, sicheren Backup-/Restore-Prozess und Löschverfahren tatsächlich testen.
- Erst nach finaler Datenschutzerklärung und Impressum, Vertrags-/Transferprüfung und angemeldeter Browser-Abnahme den echten Anfrageeingang mit bestehender Inhaberfreigabe einschalten. Keine produktive Finanz-/Marketingfreigabe.


## 7. Inhaberrückmeldung vom 13.12.2026
- Geschäftliches Postfach: Zoho Mail. Konkrete Kontoregion und Vertragspartner noch nicht bestätigt; nicht mit Resend (technischer Versand, derzeit Testbetrieb) gleichsetzen.
- Regelmäßig personenbezogene Daten bearbeitende Personen: nur Inhaber laut eigener Auskunft. Weitere Firmen: nach Inhaberauskunft nur technische Projekt-/Plattformanbieter. Keine zusätzlichen gemeinsam Verantwortlichen benannt; tatsächliche Zugriffs-/Vertragsrollen prüfen. § 38 BDSG Sonderfälle und Art. 37/35 DSGVO bleiben gesondert zu beurteilen.
- Steuerliche Identifikationsnummern (USt-IdNr./W-IdNr.) und Handelsregisterstatus: unbekannt, keinesfalls als nicht vorhanden markieren. ELSTER/BZSt und Registerportal prüfen. Keine persönliche Steuer-ID oder Steuernummer im Impressum.
- AVV: noch nicht geprüft/bestätigt. Keine Aussage über Abschluss der individuellen Verträge.
- Löschkonzept aus Abschnitt 3 durch Inhaber freigegeben. Organisatorische Regel nun beschlossen; technische Durchsetzung, Sicherung und Restore, Löschprotokoll und Prüfung gesetzlicher Sperren bleiben offen. Keine automatische Löschung aktiviert.

### Zoho Mail – Ergänzung zum Anbieterregister
Geschäftliche E-Mail-Korrespondenz, Datenschutzanfragen und Anhänge: Adressen, Namen, Betreff, Inhalt, Anhänge, Zeit-/Versand-/Empfangs- und Sicherheitsmetadaten. Rechtsgrundlagen: Art. 6 Abs. 1 lit. b (Vertragsanbahnung/Vertrag mit Betroffenen), f (geschäftliche Kommunikation, Sicherheit), c (gesetzliche Pflichten) DSGVO nach Zweck. Zoho als Auftragsverarbeiter für Service-Daten; eigene Kontoverarbeitung des Anbieters separat. Kein bestätigter automatisierter Postfachzugriff aus dem ERP.
Zoho-Kontoregion anhand angemeldeter Account-Adresse prüfen: *.zoho.eu entspricht EU; *.zoho.com USA laut Anbieter. Auch bei EU-Konto ist Supportzugriff aus Indien möglich; Zoho nennt SCC und ergänzende Maßnahmen. Konkrete Vertragspartei, Kontoregion, Unterauftragnehmer und Garantien vor Freigabe bestätigen. DPA elektronisch als Organisationsadministrator über die offizielle Privacy FAQ anstoßen oder legal@zohocorp.com kontaktieren.
Quellen: https://www.zoho.com/mail/gdpr.html ; https://www.zoho.com/privacy/privacy-faq.html ; https://www.zoho.com/privacy.html ; https://www.zoho.com/privacy/sub-processors.html ; https://www.gesetze-im-internet.de/bdsg_2018/__38.html ; https://www.gesetze-im-internet.de/ddg/__5.html ; https://www.handelsregister.de/rp_web/welcome.xhtml ; https://bzst.de/DE/Unternehmen/Identifikationsnummern/Wirtschafts-Identifikationsnummer/FAQ/faq_widnr.html .

### Ergänzung für den Datenschutzerklärungsentwurf (vor Veröffentlichung Kontoregion/Vertragspartei konkretisieren)
Für die geschäftliche E-Mail-Kommunikation und die Bearbeitung von Datenschutzanfragen nutzen wir Zoho Mail. Hierbei werden insbesondere E-Mail-Adressen, Namen, Nachrichteninhalte, Anhänge und technische Kommunikationsdaten verarbeitet. Die Verarbeitung erfolgt je nach Zweck zur Vertragsdurchführung oder Vertragsanbahnung, zur Erfüllung rechtlicher Pflichten oder aufgrund unseres berechtigten Interesses an einer sicheren und nachvollziehbaren geschäftlichen Kommunikation (Art. 6 Abs. 1 lit. b, c und f DSGVO). Zoho verarbeitet Service-Daten in der vereinbarten Kontoregion; auch bei europäischer Speicherung können Zugriffe aus Drittländern für Support und weitere vertraglich vorgesehene Verarbeitung erforderlich sein. Es gelten die Anforderungen der Art. 28 und 44 ff. DSGVO. Anbieterinformationen: https://www.zoho.com/privacy.html . Die konkret einschlägigen Transfergarantien und der Vertragspartner sind vor Veröffentlichung zu ergänzen.


## 8. Zoho – Vertragspartei bestätigt (13.12.2026)
Inhaber nennt die Kundenregion Deutschland/Österreich/Schweiz, Zoho Corporation GmbH, deutsches Recht und Gerichtsstand Düsseldorf. Dies entspricht der offiziellen Zuordnung für Deutschland auf https://www.zoho.com/de/legal/zoho-contracting-entities.html (englische aktuelle Fassung: https://www.zoho.com/legal/zoho-contracting-entities.html ). Vertragspartner für den Datenschutzerklärungsentwurf damit konkretisiert. Diese Angabe belegt die Vertragsregion, nicht die tatsächliche Datenzentrumregion des individuellen Mailkontos. Letztere anhand der eingeloggten Mail-/Accounts-URL prüfen (mail.zoho.eu bzw. accounts.zoho.eu = EU laut https://www.zoho.com/mail/gdpr.html und https://help.zoho.com/portal/en/kb/accounts/manage-your-zoho-account/articles/data-center-for-zoho-account ). AVV weiterhin unbestätigt; mögliche Drittlandzugriffe, einschließlich Indien, anhand des konkreten AVV und der Unterauftragsverarbeiter prüfen (https://www.zoho.com/privacy/privacy-faq.html ). Gerichtsstandsvereinbarung des Dienstleisters ist keine Einschränkung der gesetzlichen Rechte von Gewerkora-Kunden. Keine öffentliche Freigabe, keine Kontoänderung.
