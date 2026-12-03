"""Dagplanning van servicebonnen voor het kantinescherm: zes pagina's
(maandag t/m vrijdag en het weekend).

Dit module bevat alleen logica en HTML (geen netwerk), zodat het zonder
Ridder getest kan worden. `genereer.py` haalt de gegevens op en roept
`bouw_bonnen`, `maak_pagina` en `render_pagina` aan.
"""

from __future__ import annotations

import hashlib
import html
import math
import re
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta
from string import Template
from typing import Any, Dict, List, Mapping, Optional, Sequence, Tuple
from zoneinfo import ZoneInfo

AMS = ZoneInfo("Europe/Amsterdam")
WEEKDAGEN = ["Maandag", "Dinsdag", "Woensdag", "Donderdag", "Vrijdag", "Zaterdag", "Zondag"]
MAANDEN = [
    "januari", "februari", "maart", "april", "mei", "juni",
    "juli", "augustus", "september", "oktober", "november", "december",
]

# Bekende servicetypes (uit het consultancyverslag) houden altijd dezelfde
# kleur; onbekende types krijgen een vaste kleur uit het palet (op naam).
# Alle kleuren halen minstens 4,5:1 contrast met witte tekst.
KLEUREN = {
    "revisie": "#5B3F8C",
    "plaatsen installatie": "#1F6F6B",
    "service en onderhoud": "#2F5FA3",
    "garantie": "#9A5A12",
}
PALET = ["#A13D63", "#4F6B1F", "#2F5FA3", "#1F6F6B", "#5B3F8C", "#9A5A12"]
MAX_KAARTEN = 12


@dataclass(frozen=True)
class Bon:
    naam: str
    type: str
    start: date
    eind: date
    monteurs: List[str] = field(default_factory=list)
    object_naam: str = ""  # naam van het serviceobject
    nummer: str = ""  # bonnummer, bijv. 200052.1


def parse_ridder_datum(waarde: Any) -> Optional[datetime]:
    """Ridder geeft naïeve UTC-tijden zonder Z; geeft lokale tijd terug."""
    if not waarde:
        return None
    tekst = re.sub(
        r"\.(\d+)", lambda m: "." + (m.group(1) + "000000")[:6], str(waarde).strip()
    )
    if not (tekst.endswith("Z") or re.search(r"[+-]\d\d:?\d\d$", tekst)):
        tekst += "Z"
    try:
        dt = datetime.fromisoformat(tekst.replace("Z", "+00:00"))
    except ValueError:
        return None
    return dt.astimezone(AMS)


def _tekst(waarde: Any) -> str:
    return str(waarde).strip() if waarde is not None else ""


def kort_naam(volledig: str) -> str:
    """'Steffan Martinus Maria Haring' -> 'Steffan Haring'.

    Eerste naam + achternaam; tussenvoegsels (van, der, de, ...) blijven staan,
    extra voornamen en initialen vallen weg.
    """
    delen = volledig.split()
    if len(delen) <= 2:
        return volledig.strip()
    midden = [d for d in delen[1:-1] if d[:1].islower()]
    return " ".join([delen[0], *midden, delen[-1]])


def bouw_bonnen(
    joborders: Sequence[Mapping[str, Any]],
    acties: Sequence[Mapping[str, Any]] = (),
    afspraken: Sequence[Mapping[str, Any]] = (),
) -> List[Bon]:
    """Zet Ridder-bonnen om naar `Bon`s, met alle monteurs per bon.

    De monteurs zijn de hoofdmonteur van de bon plus iedereen met een
    afspraak op die bon (zoals de app dat doet). De afspraken zelf komen niet
    op het scherm.
    """
    bon_van_actie: Dict[str, str] = {}
    for actie in acties:
        bon = (actie.get("joborder") or {}).get("id")
        if actie.get("id") is not None and bon is not None:
            bon_van_actie[str(actie["id"])] = str(bon)

    extra: Dict[str, Dict[str, str]] = {}
    for afspraak in afspraken:
        actie_id = (afspraak.get("appointmentaction") or {}).get("id")
        bon_id = bon_van_actie.get(str(actie_id))
        medewerker = afspraak.get("employee") or {}
        naam = kort_naam(_tekst(medewerker.get("recordtag")))
        if bon_id and naam:
            extra.setdefault(bon_id, {})[str(medewerker.get("id", naam))] = naam

    bonnen: List[Bon] = []
    for jo in joborders:
        start_dt = parse_ridder_datum(jo.get("startdate")) or parse_ridder_datum(
            jo.get("deliverydate")
        )
        if start_dt is None:
            continue
        eind_dt = parse_ridder_datum(jo.get("endtime"))
        start = start_dt.date()
        eind = eind_dt.date() if eind_dt and eind_dt.date() > start else start

        hoofd = jo.get("servicemechanic") or {}
        hoofd_naam = kort_naam(_tekst(hoofd.get("recordtag")))
        overigen = extra.get(str(jo.get("id")), {})
        monteurs: List[str] = []
        if hoofd_naam:
            monteurs.append(hoofd_naam)
        for sleutel, naam in sorted(overigen.items(), key=lambda kv: kv[1]):
            if naam not in monteurs:
                monteurs.append(naam)

        naam = _tekst(jo.get("description"))
        object_json = jo.get("serviceobject") or {}
        bonnen.append(
            Bon(
                naam=naam,
                type=_tekst((jo.get("servicetype") or {}).get("description")),
                start=start,
                eind=eind,
                monteurs=monteurs,
                object_naam=_tekst(object_json.get("description"))
                or _tekst(object_json.get("recordtag")),
                nummer=_tekst(jo.get("recordtag"))
                or _tekst((jo.get("order") or {}).get("recordtag")),
            )
        )
    return bonnen


def kleur_voor(type_naam: str) -> str:
    sleutel = type_naam.strip().lower()
    if sleutel in KLEUREN:
        return KLEUREN[sleutel]
    if not sleutel:
        return "#44546A"
    index = int(hashlib.sha1(sleutel.encode()).hexdigest(), 16) % len(PALET)
    return PALET[index]


@dataclass(frozen=True)
class Kaart:
    titel: str
    label: str
    kleur: str
    monteurs: List[str]


@dataclass(frozen=True)
class DagPagina:
    nummer: int  # 1..5 = ma t/m vr, 6 = weekend (za + zo)
    dagen: List[date]
    kaarten: List[Kaart]
    verborgen: int = 0


def pagina_datums(vandaag: date) -> List[List[date]]:
    """De dagen van pagina 1 t/m 6.

    Pagina 1-5 (ma-vr) horen bij de huidige week; in het weekend schuiven ze
    door naar de komende week. Pagina 6 is altijd het weekend van de huidige
    week (in het weekend zelf dus het lopende weekend).
    """
    dit_maandag = vandaag - timedelta(days=vandaag.weekday())
    maandag = dit_maandag + timedelta(days=7) if vandaag.weekday() >= 5 else dit_maandag
    werkdagen = [[maandag + timedelta(days=i)] for i in range(5)]
    weekend = [dit_maandag + timedelta(days=5), dit_maandag + timedelta(days=6)]
    return werkdagen + [weekend]


def _datum_tekst(dag: date) -> str:
    return f"{dag.day} {MAANDEN[dag.month - 1]}"


def pagina_titel_delen(dagen: Sequence[date]) -> Tuple[str, str]:
    """('Dinsdag', '1 december') of ('Weekend', '5 en 6 december')."""
    if len(dagen) == 1:
        return WEEKDAGEN[dagen[0].weekday()], _datum_tekst(dagen[0])
    eerste, laatste = dagen[0], dagen[-1]
    if eerste.month == laatste.month:
        return "Weekend", f"{eerste.day} en {laatste.day} {MAANDEN[laatste.month - 1]}"
    return "Weekend", f"{_datum_tekst(eerste)} en {_datum_tekst(laatste)}"


def pagina_titel(dagen: Sequence[date]) -> str:
    dagnaam, datum = pagina_titel_delen(dagen)
    return f"{dagnaam} {datum}"


def maak_pagina(
    nummer: int,
    dagen: Sequence[date],
    bonnen: Sequence[Bon],
    object_weergave: bool = False,
) -> DagPagina:
    """De kaarten voor één pagina: alle bonnen die op (één van) die dagen lopen.

    Standaard staat de omschrijving van de bon groot, met eronder servicetype,
    objectnaam en bonnummer. Met `object_weergave` staat de objectnaam groot en
    het bonnummer klein. Duurt een bon meerdere dagen, dan staat er "Dag 2 van 3"
    bij. Er wordt niets afgekapt: lange teksten lopen over meerdere regels.
    """
    eerste, laatste = dagen[0], dagen[-1]
    kaarten: List[Kaart] = []
    for bon in bonnen:
        if bon.start > laatste or bon.eind < eerste:
            continue
        if object_weergave:
            titel = bon.object_naam or bon.naam or bon.nummer or "(zonder naam)"
            delen = [bon.nummer]
        else:
            # Heeft een bon geen omschrijving, dan staat de objectnaam (en anders
            # het bonnummer) groot; objectnaam, bonnummer en type staan eronder.
            titel = bon.naam or bon.object_naam or bon.nummer or "(zonder naam)"
            delen = [bon.type]
            if bon.object_naam and bon.object_naam != titel:
                delen.append(bon.object_naam)
            if bon.nummer and bon.nummer != titel:
                delen.append(bon.nummer)
        if bon.eind > bon.start:
            dag_nr = (max(eerste, bon.start) - bon.start).days + 1
            totaal = (bon.eind - bon.start).days + 1
            delen.append(f"Dag {dag_nr} van {totaal}")
        label = " · ".join(d for d in delen if d)
        kaarten.append(Kaart(titel, label, kleur_voor(bon.type), list(bon.monteurs)))
    kaarten.sort(key=lambda k: k.titel.lower())
    return DagPagina(
        nummer=nummer,
        dagen=list(dagen),
        kaarten=kaarten[:MAX_KAARTEN],
        verborgen=max(len(kaarten) - MAX_KAARTEN, 0),
    )


# Beschikbare hoogte voor de kaarten (px) onder de bovenbalk.
BESCHIKBAAR = 800
BREEDTE = 1840
# Groot naar klein: de eerste die past wordt gebruikt.
STAPPEN = [
    dict(kolommen=1, naam=64, sub=34, chip=38, padv=28, padh=40, ruimte=24),
    dict(kolommen=1, naam=54, sub=30, chip=32, padv=22, padh=36, ruimte=18),
    dict(kolommen=1, naam=46, sub=28, chip=30, padv=16, padh=32, ruimte=14),
    dict(kolommen=2, naam=42, sub=26, chip=26, padv=16, padh=28, ruimte=14),
    dict(kolommen=2, naam=36, sub=24, chip=24, padv=14, padh=24, ruimte=12),
    dict(kolommen=2, naam=30, sub=20, chip=20, padv=12, padh=20, ruimte=10),
    dict(kolommen=3, naam=26, sub=18, chip=18, padv=10, padh=16, ruimte=10),
]


def schat_hoogte(kaarten: Sequence[Kaart], stap: Mapping[str, int]) -> float:
    """Schat hoe hoog de kaarten samen worden, met tekst over meerdere regels."""
    k = stap["kolommen"]
    breedte = (BREEDTE - stap["ruimte"] * (k - 1)) / k - 2 * stap["padh"]
    hoogtes: List[float] = []
    for kaart in kaarten:
        natuurlijk = sum(len(m) * stap["chip"] * 0.6 + 40 for m in kaart.monteurs)
        natuurlijk += 10 * max(len(kaart.monteurs) - 1, 0)
        chips_max = breedte * 0.55
        chip_regels = max(1, math.ceil(natuurlijk / chips_max)) if kaart.monteurs else 0
        chips_breed = min(natuurlijk, chips_max)
        chips_h = chip_regels * (stap["chip"] * 1.25 + 6) + max(chip_regels - 1, 0) * 10
        tekst_breed = max(breedte - chips_breed - 28, 120)
        naam_regels = max(1, math.ceil(len(kaart.titel) * stap["naam"] * 0.6 / tekst_breed))
        tekst_h = naam_regels * stap["naam"] * 1.2
        if kaart.label:
            sub_regels = max(1, math.ceil(len(kaart.label) * stap["sub"] * 0.55 / tekst_breed))
            tekst_h += 4 + sub_regels * stap["sub"] * 1.25
        hoogtes.append(2 * stap["padv"] + max(tekst_h, chips_h))
    totaal = 0.0
    rijen = 0
    for i in range(0, len(hoogtes), k):
        totaal += max(hoogtes[i : i + k])
        rijen += 1
    return totaal + stap["ruimte"] * max(rijen - 1, 0)


def kies_stap(kaarten: Sequence[Kaart]) -> Dict[str, int]:
    for stap in STAPPEN:
        if schat_hoogte(kaarten, stap) <= BESCHIKBAAR:
            return dict(stap)
    return dict(STAPPEN[-1])


TABS = ["Ma", "Di", "Wo", "Do", "Vr", "Weekend"]

_PAGINA = Template(
    """<!doctype html>
<html lang="nl">
<head>
<meta charset="utf-8">
<meta name="robots" content="noindex">
<title>$titel</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&display=swap" rel="stylesheet">
<style>
html,body{margin:0;background:#F4F6F9}
.scherm{width:1920px;height:1080px;box-sizing:border-box;background:#F4F6F9;color:#14202E;font-family:'Inter',system-ui,-apple-system,'Segoe UI',Arial,sans-serif;padding:28px 40px 22px;display:flex;flex-direction:column;gap:24px;overflow:hidden}
.kop{box-sizing:border-box;background:#FFFFFF;border-radius:28px;box-shadow:0 6px 24px rgba(20,32,46,.08);padding:18px 40px;display:flex;align-items:center;justify-content:space-between}
.kop-links{display:flex;align-items:center;gap:36px}
.merk{font-size:40px;font-weight:800;letter-spacing:-0.5px;color:#14202E;white-space:nowrap}
.logo{height:56px;display:block}
.scheiding{width:3px;height:76px;border-radius:2px;background:#E1E6ED}
.titelblok{display:flex;flex-direction:column;gap:2px}
.soort{font-size:22px;font-weight:700;letter-spacing:4px;text-transform:uppercase;color:#9A5A12}
h1{margin:0;font-size:58px;line-height:1.1;letter-spacing:-1px;display:flex;align-items:baseline;gap:18px;white-space:nowrap}
.dagnaam{font-weight:800}
.datum{font-weight:500;color:#44546A}
.vandaag{align-self:center;background:#F2B544;color:#1A1300;border-radius:999px;padding:4px 20px;font-size:26px;font-weight:800;letter-spacing:0}
.tabs{display:flex;gap:8px}
.tab{border-radius:999px;padding:4px 18px;font-size:24px;font-weight:700;background:#E4E9F0;color:#5A6B7D}
.tab.actief{background:#2F5FA3;color:#FFFFFF}
.weekpil{background:#14202E;color:#FFFFFF;border-radius:999px;padding:10px 30px;font-size:34px;font-weight:800;white-space:nowrap}
.weekpil small{font-size:22px;font-weight:600;letter-spacing:3px;opacity:.75;margin-right:10px}
.lijst{display:grid;grid-template-columns:repeat(${kolommen},minmax(0,1fr));gap:${ruimte}px;align-content:start;flex-grow:1;overflow:hidden}
.kaart{box-sizing:border-box;border-radius:18px;padding:${padv}px ${padh}px;display:flex;align-items:center;justify-content:space-between;gap:28px;color:#FFFFFF;min-width:0}
.tekst{min-width:0;flex:1}
.naam{font-size:${naam}px;font-weight:800;line-height:1.2;overflow-wrap:anywhere}
.sub{font-size:${sub}px;font-weight:600;line-height:1.25;opacity:.92;margin-top:4px;overflow-wrap:anywhere}
.chips{display:flex;flex-wrap:wrap;justify-content:flex-end;gap:10px;flex-shrink:0;max-width:55%}
.chip{background:rgba(255,255,255,.24);border-radius:999px;padding:3px 18px;font-size:${chip}px;font-weight:700;line-height:1.25;white-space:nowrap}
.leeg{flex-grow:1;display:flex;align-items:center;justify-content:center;font-size:52px;font-weight:600;color:#5A6B7D}
.voet{display:flex;justify-content:space-between;align-items:center;font-size:24px;color:#5A6B7D}
</style>
</head>
<body>
<div class="scherm">
  <div class="kop">
    <div class="kop-links">
      $merk
      <div class="scheiding"></div>
      <div class="titelblok">
        <div class="soort">Servicebonnen</div>
        <h1><span class="dagnaam">$dagnaam</span><span class="datum">$datum</span>$vandaag</h1>
      </div>
    </div>
    <div class="weekpil"><small>WEEK</small>$weeknummer</div>
  </div>
  $inhoud
  <div class="voet"><div class="tabs">$tabs</div><div>$voet</div></div>
</div>
</body>
</html>
"""
)


def render_pagina(
    pagina: DagPagina,
    vandaag: date,
    bijgewerkt: datetime,
    logo_bestand: Optional[str] = None,
    demo: bool = False,
) -> str:
    e = html.escape
    afm = kies_stap(pagina.kaarten)

    kaarten = []
    for kaart in pagina.kaarten:
        chips = "".join(f'<div class="chip">{e(m)}</div>' for m in kaart.monteurs)
        sub = f'<div class="sub">{e(kaart.label)}</div>' if kaart.label else ""
        kaarten.append(
            f'<div class="kaart" style="background:{kaart.kleur}">'
            f'<div class="tekst"><div class="naam">{e(kaart.titel)}</div>{sub}</div>'
            f'<div class="chips">{chips}</div></div>'
        )

    if kaarten:
        inhoud = f'<div class="lijst">{"".join(kaarten)}</div>'
    else:
        inhoud = '<div class="leeg">Geen servicebonnen gepland</div>'

    if logo_bestand:
        merk = f'<img class="logo" src="{e(logo_bestand)}" alt="Engine Energy">'
    else:
        merk = '<div class="merk">Engine Energy</div>'

    voet = f"Alleen servicebonnen · bijgewerkt om {bijgewerkt.astimezone(AMS):%H:%M}"
    if pagina.verborgen:
        voet = f"+ {pagina.verborgen} bon(nen) niet getoond · " + voet
    if demo:
        voet += " · voorbeeldgegevens"

    dagnaam, datum = pagina_titel_delen(pagina.dagen)
    tabs = "".join(
        f'<div class="tab{" actief" if i == pagina.nummer else ""}">{e(naam)}</div>'
        for i, naam in enumerate(TABS, start=1)
    )
    return _PAGINA.substitute(
        afm,
        titel=e(f"{dagnaam} {datum}"),
        dagnaam=e(dagnaam),
        datum=e(datum),
        vandaag='<span class="vandaag">Vandaag</span>' if vandaag in pagina.dagen else "",
        merk=merk,
        tabs=tabs,
        weeknummer=pagina.dagen[0].isocalendar()[1],
        inhoud=inhoud,
        voet=e(voet),
    )


def render_overzicht(paginas: Sequence[DagPagina]) -> str:
    """Eenvoudige indexpagina met links naar de zes dagpagina's (om te testen)."""
    regels = "".join(
        f'<li><a href="{p.nummer}">{html.escape(pagina_titel(p.dagen))}</a> '
        f"({len(p.kaarten)} bon(nen))</li>"
        for p in paginas
    )
    return (
        '<!doctype html><meta charset="utf-8"><meta name="robots" content="noindex">'
        "<title>Kantinescherm</title>"
        '<body style="font-family:system-ui,sans-serif;font-size:20px;padding:24px">'
        f"<h1>Kantinescherm</h1><ul>{regels}</ul></body>"
    )
