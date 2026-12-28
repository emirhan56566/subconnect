# Gewerkora – kostenloser öffentlicher Katalog (17.12.2026)

**Geltung:** isoliertes Staging, Branch `gewerkora-marketplace-v2`. Keine Produktivfreigabe. Der Nutzer hat die Entfernung des Abomodells und der Auftragssperre bei öffentlichen Ausschreibungen bestätigt. Persönliche Premium-/SOS-Vermittlung und ihre bisherigen Sicherheits-, Vergabe- und Provisionsregeln bleiben unverändert.

- Alle freigegebenen, noch offenen Informationsausschreibungen sind ohne Konto und ohne Zahlung abrufbar. 50 pro Seite, technische Grenze 10.000 Seiten; Suche/Filter auf dem vollständigen erlaubten Katalog, Trefferzahl nach Filter. Original-URL bleibt zugänglich; Quellen- und Fristenregeln bleiben bestehen.
- Merkliste, Suchprofile, interne Meldungen und E-Mail-Vormerkung für freigeschaltete Testkonten kostenlos und persönlich isoliert. E-Mail-Versand bleibt im Test-/Simulatormodus; keine Aktivierung externer Zahlungen oder Zustellung.
- Kein Basic-Tarif, kein Preis, keine Abo-Verwaltung oder Freischaltung im Browser. Ausgediente Edge-Aktionen liefern HTTP 410; SQL-Preisfunktion und Entitlement-Schreibrechte sind entzogen. Historische Entitlement- und Preistabellen bleiben unverändert erhalten, werden nicht für Zugriffsentscheidungen genutzt. ERP-Testlabor für allgemeine Mitgliedschaftsdatensätze ist unabhängig vom öffentlichen Katalog.
- Staging-Testersperre, Owner-MFA, private Auftragssichtbarkeit, Quellenfreigaben, Provisionsregeln und Originallink-Allowlist werden nicht aufgehoben.

## Umsetzung / Tests
1. `docs/marketplace-v3-12-free-catalog.sql` nach dem bisherigen Cloud-Schema anwenden. Auf Gewerkora-Staging als Migration `retire_basic_subscription_free_public_catalog` angewendet.
2. Edge `gw-v2` aus `supabase/functions/gw-v2/cloud-index.ts` mit unveränderten Adaptern deployen; vorhandene manuelle JWT-Prüfung bleibt erhalten, der rein lesende Katalog ist öffentlich.
3. Render-Staging über den vorhandenen versionierten Static-Build veröffentlichen. Keine neuen Services.
4. `tests/gw-v312-free-catalog-cloud.sql` prüft Gäste, Seitenwechsel, kostenlosen Kontozugriff, Datenisolation und stillgelegte Abo-Aktionen mit Rollback. `tests/gw-v2-cloud-browser.py` prüft die öffentliche Oberfläche.
5. Vor Produktivfreigabe weiterhin Quellenlizenzen/Attribution, Datenschutz, Sicherheit und Geschäfts-/Vertragsbedingungen prüfen.

Historische SQL-Skripte der früheren V3-Ausbaustufen bleiben für Reproduzierbarkeit bestehen; diese Migration ist die nachgelagerte Änderung, nicht Teil des alten isolierten V3-Fixture-Schemas.
