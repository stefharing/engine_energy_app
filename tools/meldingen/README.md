# meldingen

Pushmeldingen naar de app: eenmalig versturen of periodiek plannen, naar iedereen, een groep of losse personen.

```
app (toestel)  ──token──>  Firestore: meldingTokens
webapp op je Mac  ──schrijft──>  Firestore: meldingGroepen / meldingPlanning / meldingLog
GitHub Actions (elke 10 min)  ──leest planning──>  Firebase Cloud Messaging  ──>  toestellen
```

## Eenmalig instellen

1. **Apple**: developer.apple.com > Keys > nieuwe sleutel met *Apple Push Notifications service (APNs)*. Download de `.p8` (eenmalig mogelijk) en noteer Key ID en Team ID.
2. **Firebase** (console > Projectinstellingen > Cloud Messaging): upload de APNs-sleutel bij de iOS-app (Key ID + Team ID).
3. **Xcode**: Runner-target > *Signing & Capabilities* > **+ Capability** > *Push Notifications*. Bevestig dat *Background Modes > Remote notifications* aanstaat.
4. **Serviceaccount**: Firebase console > Projectinstellingen > Serviceaccounts > *Nieuwe persoonlijke sleutel genereren*. Bewaar het JSON-bestand buiten de repo.
5. **GitHub**: repo > Settings > Secrets and variables > Actions > *New repository secret* `FIREBASE_SERVICE_ACCOUNT_JSON` met de volledige inhoud van het JSON-bestand.
6. Firestore-regels uitrollen (pas nadat de nieuwe app bij de monteurs staat): `firebase deploy --only firestore:rules`.

## Webapp starten (Mac)

```
cd tools/meldingen
cp .env.example .env     # vul het pad naar het JSON-bestand in
./run.sh                 # daarna http://127.0.0.1:8001
```

Het label rechtsboven toont de administratie (live = rood, test = groen). Medewerkers verschijnen pas in de lijst als ze de nieuwe app hebben geopend en meldingen hebben toegestaan.

## Tests

`.venv/bin/pip install pytest && .venv/bin/pytest` (geen netwerk nodig).

## Planning

Een periodieke melding heeft dagen en een tijd (Nederlandse tijd). De GitHub-run verstuurt hem als de tijd voorbij is, tot maximaal 6 uur later, en hoogstens één keer per dag (`laatsteRun`). Zet een melding uit met het vinkje in de lijst.

## Voorbeeld

Naam *Fijn weekend*, dagen vr, tijd 17:00, naar *Iedereen*, tekst `Fijn weekend, {naam}!`.
