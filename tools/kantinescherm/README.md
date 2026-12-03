# kantinescherm

Servicebonnen per dag voor de tv in de kantine (informatieschermen.nl). Haalt
de bonnen uit Ridder iQ (alleen lezen) en maakt zes statische pagina's
(1920×1080): `1` t/m `5` = maandag t/m vrijdag, `6` = het weekend (zaterdag en
zondag samen). Ze komen op Firebase Hosting; in informatieschermen.nl maak je
per dag een dia "Website/Intranet" met de link naar die pagina.

Op het scherm staat alleen: naam van de bon (de omschrijving), servicetype en
monteurs. Geen klantgegevens, bedragen of agenda-afspraken. De afspraken uit
Ridder worden alleen gebruikt om te zien welke monteurs aan een bon werken.

## Eerste keer

```
cd tools/kantinescherm
cp .env.example .env     # vul de API-key van de testadministratie in en een KANTINE_TOKEN
python3 -c "import secrets; print(secrets.token_urlsafe(16))"   # voor KANTINE_TOKEN
./run.sh --geen-upload   # maakt public/<token>/index.html; open die in je browser
```

Zonder Ridder uitproberen: `python3 genereer.py --demo` (pagina in `public/demo/`).
Tests: `.venv/bin/pip install pytest && .venv/bin/pytest`

## Op Firebase zetten

```
npm install -g firebase-tools
firebase login
firebase hosting:sites:create engine-energy-scherm --project engine-energy
./run.sh
```

De pagina's staan dan op `https://engine-energy-scherm.web.app/<KANTINE_TOKEN>/1`
t/m `/6` (`/<token>/` zelf is een lijstje met links, handig om te testen).
Er is bewust een eigen Hosting-site gebruikt, zodat een bestaande site van het
project niet overschreven wordt. Staat de naam al vergeven, pas dan `site` aan
in `firebase.json`. Firebase Hosting werkt op het gratis Spark-abonnement.

De link is geheim maar niet beveiligd: iedereen die hem heeft kan de pagina
zien. Zet hem dus niet in een mail naar buiten.

## Op het scherm

In het beheer van informatieschermen.nl: per dag een nieuwe dia, type
"Website/Intranet", met de link `.../<token>/1` (maandag) t/m `/5` (vrijdag) en
`/6` (weekend), geen login. Zet bij elke dia in dat beheer op welke dag hij
getoond moet worden. Zij maken een screenshot van de pagina en verversen die
standaard 3× per dag; vraag hen (info@informatieschermen.com) om vaker,
bijvoorbeeld elk uur.

Welke dag welke datum is: pagina 1-5 horen bij de huidige week en schuiven in
het weekend door naar de komende week; pagina 6 is het weekend van de huidige
week.

## Elk uur verversen

`./run.sh` moet regelmatig draaien. Mislukt Ridder, dan blijft de vorige
pagina staan (het script stopt met een foutmelding).

Op een Mac die aan blijft: `./installeer_uurtaak.sh` zet een launchd-taak die
elk uur draait (verwijderen: `./installeer_uurtaak.sh --weg`; log in
`logs/uurtaak.log`). Staat de map in Documenten en geeft het log
"Operation not permitted", geef dan `/bin/bash` volledige schijftoegang
(Systeeminstellingen > Privacy en beveiliging) of zet de map buiten
Documenten. Alternatief: een geplande GitHub Action met de API-key als secret.

## Instellingen en kleine details

- `KANTINE_TOON_OBJECT` in `.env`: `uit` (standaard) toont de omschrijving van
  de bon met het servicetype; `aan` toont de objectnaam met het bonnummer.
  Beide tonen de monteurs. Proberen zonder `.env` aan te passen:
  `python3 genereer.py --object`.
- `RIDDER_ENV=live` zet je pas aan als het in test klopt.
- Logo: leg `assets/logo.svg` of `assets/logo.png` neer (hoogte wordt 56 px; logo.png of logo.svg),
  anders staat er de tekst "Engine Energy".
- Een bon staat op elke dag van `startdate` t/m `endtime` (of alleen de
  startdag als er geen latere einddatum is), met "Dag 2 van 3" erbij.
- Meer dan 12 bonnen op één dag: de rest valt weg met een melding onderaan.
  Bij zes of meer bonnen staan ze in twee kolommen en worden lange namen afgekapt.
- De kleur volgt het servicetype (bekende types hebben een vaste kleur).
- Gebruikt `../factuur_sync/ridder.py` voor de verbinding met Ridder.
