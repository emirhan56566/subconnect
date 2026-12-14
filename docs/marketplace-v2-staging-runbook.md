# Gewerkora 2.0 – Staging-Installation und Abnahme
Stand: 12.12.2026. Nur Entwicklungsbranch. Keine Produktivinstallation.

## Aktueller Blocker
- Das bestehende Supabase-Projekt subconnect ist laut Management API ACTIVE_HEALTHY.
- Lesende SQL-Abfrage schlägt mit PostgreSQL 28P01 (Authentifizierung postgres fehlgeschlagen) fehl. Keine Passwortänderung, kein Restore, keine produktive SQL-Änderung durchgeführt.
- Eigentümer prüft im bestehenden Supabase-Dashboard: SQL Editor -> SELECT 1; Falls dort erfolgreich, Connector-Verbindung/Berechtigung prüfen bzw. neu verbinden. Falls dort ebenfalls nicht erfolgreich, Supabase-Diagnose/Support; Datenbankpasswort nur nach Prüfung abhängiger Direktverbindungen über Database Settings ändern, nie im Chat teilen.
- Separates gehostetes Projekt gewerkora-staging in EU/Frankfurt ist vorgesehen. Organisation und etwaige Kosten müssen vor Anlage geklärt sein. Der Free-Tarif kann zwei aktive Projekte erlauben; konkrete Kontokonditionen sind nicht bestätigt.

## Bereits verifizierte Tests
- GitHub Actions run 48993530105: PostgreSQL 17.5, Schema/Server/Legacy-SQL und reale Chromium-Browsertests bestanden; der damalige TED-Live-Test schlug bei der Normalisierung fehl.
- GitHub Actions run 48993669906: tatsächlicher temporärer Supabase-Stack, Registrierung, Passwortlogin, bestätigte Identität, Edge-API, Datenbank, Matching, Vergabe, Provision und Zahlungssperre bestanden. Lokale E-Mail-Bestätigung ist standardmäßig deaktiviert/automatisch; keine produktive SMTP-Zustellung getestet.
- GitHub Actions run 48993834510: TED HTTP 200, 10 echte öffentliche Bekanntmachungen abgerufen und 10 normalisiert. Kein Live-Datenimport in die Cloud; der Fehler bei Datumsformaten mit Zeitzonen-Suffix wurde korrigiert.
- Reproduzierbar: node marketplace-test.js; node marketplace-staging-test.cjs; tests/gw-v2-integration.sql in leerem PostgreSQL; tests/gw-v2-browser.py; tests/gw-v2-ted-live.cjs; tests/gw-v2-supabase-local.sh. Workflow: .github/workflows/gewerkora-staging-tests.yml.
- Vorherige SQL-Fehler (Dollar-Delimiter und mehrdeutige PL/pgSQL-Aliase) korrigiert; Ubuntu 24.04 statt latest für die gepinnte Playwright-Version.
- Neu: Legacy-Brücke für ausschließlich synthetische, offene Altanfragen, inklusive SOS ohne E-Mail. Deduplizierung, private Kontaktfelder, neutrale öffentliche Platzhalter, Eigentümerprüfung und separate Veröffentlichungsfreigabe. Optionaler Cron alle fünf Minuten. Keine echte Kundendatenmigration.

## Cloud-Staging in dieser Reihenfolge
1. Autorisierte Organisation und Kosten bestätigen, separates Staging-Projekt ohne Produktionsdaten anlegen. Zugriff testen. Vollständiges Backup des alten Systems vor späterer Migration sicherstellen; nichts im bestehenden Projekt überschreiben.
2. Synthetische Altstruktur für sc_requests bereitstellen (siehe tests/gw-v2-supabase-local.sh). Bei späterer Produktivmigration die tatsächliche installierte Struktur und rechtliche Aufbewahrung prüfen.
3. In der isolierten Testdatenbank die Dateien docs/marketplace-v2-schema-draft.sql, docs/marketplace-v2-server-extension.sql und docs/marketplace-v2-legacy-bridge.sql in genau dieser Reihenfolge anwenden und Rechte prüfen. SQL-Entwürfe sind keine angewandten Supabase-Migrationen; nach Abnahme eine nachvollziehbare Migrationshistorie erzeugen.
4. Supabase Auth einrichten: bestätigte E-Mail, passende Redirect-URL, Anti-Abuse und sichere Passwortrichtlinie. Ein Eigentümer-Testkonto über Auth anlegen und dessen geprüfte UUID als einzigen Eintrag in gewerkora_v2.owner_identity hinterlegen. Niemals aus Nutzer-Metadaten Owner-Rolle ableiten.
5. gw-v2 Edge Function nur in Staging bereitstellen. JWT-Gateway-Konfiguration bewusst prüfen: die Funktion verifiziert den User selbst über Auth; der separate Importpfad verwendet ausschließlich ein eigenes Servergeheimnis. Setze GW_V2_ORIGIN auf exakten Staging-Origin, GW_V2_STAGING_ENABLED zunächst false; GW_V2_TED_ENABLED zunächst false. Service-Role/Secret Key ausschließlich serverseitig. Keine Produktionskonfiguration ins Repo.
6. Frontend für einen separaten Staging-Host ausliefern, nur dort marketplace-staging-config.js mit enabled:true, Staging-URL und Publishable Key konfigurieren. Dann DB-Staging-Gate und Edge-Staging-Gate aktivieren. Keine Produktionsdomain oder main umstellen.
7. Testregistrierung, E-Mail-Bestätigung, Passwortreset, Anmeldung, Logout, Owner/Firmenrechte, Browser und vollständigen Zahlungs-Block prüfen. Echte Zahlung bleibt technisch gesperrt. Manuelle Übernahme alter Testanfragen testen.
8. TED als Informationsquelle erlauben, Worker-Geheimnis aus sicherer Serverkonfiguration, Testabruf durchführen. Optional docs/marketplace-v2-ted-cron-draft.sql mit pg_cron, pg_net und Vault installieren; Ausführung und Importprotokoll prüfen. Für Legacy optional docs/marketplace-v2-legacy-cron-draft.sql, nur fiktive Altanfragen.
9. Live-Daten erst nach tatsächlichem Backup, Rechts-/Datenschutzprüfung, verifizierter Datenmigration und Nutzerfreigabe; niemals echte Kundendaten in öffentlich erreichbare Testsysteme kopieren. Partnerverträge, abschließende Sicherheitsabnahme, Stripe, rechtliche Freigabe und tatsächlicher erster Zahlungseingang bleiben offene Launch-Gates.

## Kosten / Zugangsschutz
Keine kostenpflichtige Cloud-Ressource angelegt. CI verwendet öffentliche GitHub-Standardrunner mit temporären lokalen Diensten und fiktiven Credentials; keinerlei echte Supabase-Schlüssel, Passwörter oder Nutzerdaten in GitHub/CI. GitHub- und Supabase-Live-Projekte bleiben unverändert. Kein Hosting-Deployment durchgeführt. Die alten Anfragen/SOS-Formulare bleiben in main erhalten.

## Quellen
- https://supabase.com/kb/troubleshooting/how-do-i-reset-my-supabase-database-password-oTs5sB
- https://supabase.com/docs/guides/platform/billing-on-supabase
- https://supabase.com/docs/guides/functions/development-environment
- https://supabase.com/docs/guides/auth/testing-auth-flows
- https://docs.ted.europa.eu/ODS/latest/reuse/search-api.html
