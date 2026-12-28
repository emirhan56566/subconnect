# Gewerkora – Fachbetriebsprüfung (Teststand)
Stand: 13.12.2026. Keine öffentliche Freigabe und keine Zertifizierung. Interne Prüfung nur im konkret dokumentierten Umfang. Gewerkora bleibt Vermittler, nicht ausführender Betrieb.

## Nachweismatrix
| Kategorie | Vorgesehene Prüfung | Entscheidungsregel |
|---|---|---|
| Identität und Vertretung | Unternehmensidentität, vertretungsberechtigte Person, verlässliche Quelle | Pflicht; keine routinemäßige Ausweiskopie |
| Gewerbeanmeldung | Tätigkeit und Unternehmensbezug | Pflicht im deutschen Testmodell; zulässige alternative Nachweise für andere Rechtslagen vor Einführung prüfen |
| Handelsregister | Name, Registergericht, Registernummer und Vertretung, soweit einschlägig | Nicht anwendbar nur begründet |
| Handwerks-/Berufszulassung | Tätigkeit, Leistungsort, Handwerksrolle oder einschlägige zulässige Berechtigung | Nicht anwendbar nur nach dokumentierter rechtlicher Prüfung; § 1 HwO und Anlage A beachten |
| Qualifikation | Tätigkeitsbezogene Nachweise, gegebenenfalls besondere Sachkunde | Nicht anwendbar nur begründet |
| Betriebshaftpflicht | Versicherter Betrieb, Tätigkeitsumfang, Gebiet, Gültigkeit, Deckung und Ausschlüsse | Gewerkora-Aufnahmekriterium, nicht pauschal gesetzliche Pflicht; Ablaufdatum erforderlich |

Prüfintervall im Test: spätestens 365 Tage nach Prüfung, früher bei Ablauf oder geänderten Risiken. Das ist eine interne vorläufige Risikoregel, keine gesetzliche allgemeine Gültigkeitsfrist. Kein universeller Meisterzwang. EU-/Auslandsprüfungen gesondert nach Tätigkeits- und Einsatzstaat einrichten; vorläufig ist nur DE in der Datenbank zulässig.
Dokumentiere Quelle, Datum, Prüfer, konkreten Umfang, Ergebnis, Begründung und Wiedervorlage. Prüfe Echtheit und Plausibilität mit geeigneten Stellen; ein hochgeladenes Dokument ist kein Nachweis seiner Echtheit. Keine tatsächlichen Dokumente, Versicherungsnummern oder personenbezogenen Angaben im öffentlichen Repository.

## Status und Sperren
Fehlend / angefordert / unzureichend / abgelaufen => keine scoped Testfreigabe. Alle Kategorien vollständig => persönliche Inhaberentscheidung erforderlich. Nachweise neu erfasst => erneute Freigabe. Sperrung => keine scoped Testfreigabe; Wiederfreigabe ausdrücklich nach erneuter Prüfung. Bereits allgemein gesperrte Firmen bleiben im scoped Assessment gesperrt. Kein automatischer öffentlicher Badge. Prüfdatum und konkreter Umfang statt "zertifiziert", "garantiert" oder "100% geprüft". Verfügbarkeit und tatsächliche Ausführungsqualität bleiben separat.

## Technischer Stand
Private gewerkora_quality.scopes, evidence, decisions, RLS + Entzug sämtlicher Client-/Service-Role-Rechte; FK zur bestehenden companies-Tabelle. Historie append-only auf regulärer DML-Ebene. Owner-ID-Prüfung in admin-only Funktionen; noch keine verifizierte Owner-Session/API. On-demand Auswertung nach tatsächlichem Datum, kein automatisches Erinnerungsmailing oder Cron. Testfreigabe hat production_eligible=false. Fiktive Tests vollständig zurückgerollt. Bestehende allgemeine company approvals und Vermittlungsfunktionen sind unverändert, daher nicht als live wirksame Sperre verkaufen. Kein echtes Unternehmen geprüft.

## Vor Marktstart
- Sicherer privater Upload mit Inhalts-/Größenprüfung, Zugriffsbeschränkung, Löschregeln, ggf. Malware-Scan; keine öffentliche Datei-URL. Nachweisreferenzen sind derzeit nur Textfelder.
- Authentifizierter Inhaber-Endpunkt mit serverseitig abgeleiteter Identität, aktueller Session/MFA für Entscheidungen, Berechtigungsprüfung, zeitlicher Frische; geschützte Admin-Oberfläche mit Änderungs-/Ablaufhinweisen.
- Verbindliche Sperre vor Angebotseinholung/Auswahl/Beauftragung je Tätigkeit und Einsatzstaat, nicht pauschal für alle Rollen (Auftraggeber können ebenfalls companies sein). Firmenänderung, allgemeine Sperre/Wiederfreigabe, widerrufene Zulassung, Ablauf und parallele Entscheidungen müssen neue scoped Freigabe verlangen. Keine automatische Kontaktdatenfreigabe. Aktive Fälle bei Verlust der Eignung zur manuellen Bearbeitung; keine automatische Vertragsaufhebung.
- Beschwerde-/Berichtigungsprozess, rechtlich erforderliche Mitteilungen und Einspruchsmöglichkeiten, dokumentierte Prüfintervalle, Erinnerungsübersicht, Datenschutz- und Löschkonzept. Prüfregeln nach Gewerk, Land, Niederlassung und tatsächlicher Einsatzart mit Rechtsberatung/Handwerkskammer abstimmen. 
- Tests für doppelte Freigabe, parallele Änderungen, echte Rollen, API-BYPASS, Datei-/Datenzugriff, Wiederfreigabe nach Sperre und grenzüberschreitende Tätigkeit. Keine Produktion ohne Abnahme.

Rechtsgrundlagen: https://www.gesetze-im-internet.de/hwo/__1.html ; https://www.gesetze-im-internet.de/hwo/anlage_a.html ; https://www.gesetze-im-internet.de/eu_ewrhwv_2016/__1.html
