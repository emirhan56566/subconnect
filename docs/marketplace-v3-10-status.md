# Gewerkora 3.10 – Kundenverwaltung und Abnahme

Stand 12.12.2026, ausschließlich Staging. Render-Deployment dep-dcep5ql9fdbs73fraobg, Frontend-Commit 920b45330ff4d0cda4d8b11d63542f355ed76ada, Edge gw-v2 Version 24. Öffentliche Startseite und altes Hauptrepository unverändert. Keine zusätzlichen kostenpflichtigen Ressourcen.

## Abgenommen
- Freigegebene bestätigte Testkonten, Kundenprofil, eigene Anfragen unabhängig von Firmenregistrierung, interne Nachrichten/Lesestatus. Owner kann Testzugriff freigeben/sperren; Sperre beendet Test-Basic, verifizierte Billing-Entitlements werden nicht verändert. Keine öffentliche Kontoerstellung oder Einladung.
- Hosted SQL unter service_role: Normal- und SOS-Anfragen, Isolation zweier Kunden, Nachrichten, Test-Basic, Sperre; Direct-Workflow vom Firmenprofil über Owner-Freigabe, Publikation, Matching, Angebot, Auswahl, Vergabe, zwei Bestätigungen, Provision (5 % von 5.000 EUR = 250 EUR), keine Kontaktfreigabe ohne Zahlung. Alle Fixtures rollback; keine echten Testkunden, Kundenprofile, Nachrichten oder Provisionen aus dem Test persistiert. SQL-Tests in tests/gw-v310-hosted-{customer,workflow}.sql.
- HTTPS Seite/JS 200, customer_portal anonym 401, Katalog 200; authenticated ohne direktes RPC-EXECUTE.
- CI 49010423807: isolated-tests einschließlich Browser-Fixtures und öffentlichem Cloud-Browser erfolgreich; TED/BKMS erfolgreich; isoliertes reales Supabase-Auth/Edge-Integrationsergebnis zum Dokumentationszeitpunkt noch offen. Vorherige 3.9-CI 49009718542 vollständig grün.

## Noch offen
Persönliche Anmeldung und positiver End-to-End-Test mit tatsächlich bestätigten separaten Cloud-Konten (keine Zugangsdaten im Chat). Ältere Legacy-Anfragen ohne verifizierte Kontozuordnung sind nicht automatisch im Kundenportal sichtbar. Öffentliche Registrierung, Passwort-Wiederherstellung, unregistrierte Übermittlung/Verfolgung, Kontaktformularversand, E-Mail-Benachrichtigungen, vollständige Übersetzungen sowie finale Sicherheits-, Stripe-, Rechts- und Produktionsfreigaben bleiben offen. Keine echte Zahlung, keine externe Kontaktaufnahme. Keine Behauptung vollständiger Produktionsreife.
