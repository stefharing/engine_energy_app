"""Maakt de dagplanning voor het kantinescherm: zes statische pagina's.

    python genereer.py            # haalt bonnen uit Ridder (zie .env)
    python genereer.py --demo     # voorbeeldgegevens, geen Ridder nodig
    python genereer.py --datum 2026-11-25   # doet alsof het die dag is

De pagina's komen in public/<KANTINE_TOKEN>/1.html t/m 6.html (te openen als
.../<token>/1 t/m /6): 1-5 = maandag t/m vrijdag, 6 = het weekend. Mislukt het ophalen uit
Ridder, dan blijft de vorige pagina staan en eindigt het script met een fout,
zodat het scherm nooit leeg raakt.
"""

from __future__ import annotations

import argparse
import os
import shutil
import sys
from datetime import date, datetime, timedelta
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional

HIER = Path(__file__).resolve().parent
sys.path.insert(0, str(HIER))

from weekplan import (  # noqa: E402
    AMS,
    Bon,
    bouw_bonnen,
    maak_pagina,
    pagina_datums,
    render_overzicht,
    render_pagina,
)

LOGO_NAMEN = ("logo.svg", "logo.png")
PAGINA_GROOTTE = 200
MAX_PAGINAS = 60


def _laad_env() -> None:
    """Leest .env (python-dotenv, of een eenvoudige eigen lezer als die ontbreekt)."""
    pad = HIER / ".env"
    try:
        from dotenv import load_dotenv

        load_dotenv(pad)
        return
    except ImportError:
        pass
    if not pad.exists():
        return
    for regel in pad.read_text(encoding="utf-8").splitlines():
        regel = regel.strip()
        if not regel or regel.startswith("#") or "=" not in regel:
            continue
        sleutel, _, waarde = regel.partition("=")
        os.environ.setdefault(sleutel.strip(), waarde.strip().strip("\"'"))


def _aan(waarde: Optional[str]) -> bool:
    return (waarde or "").strip().lower() in ("aan", "ja", "true", "1", "yes", "on")


def _client():
    # Hergebruik de Ridder-client van factuur_sync (alleen-lezen, X-API-KEY).
    sys.path.insert(0, str(HIER.parent / "factuur_sync"))
    from ridder import RidderClient, RidderConfig, _items  # type: ignore

    return RidderClient(RidderConfig.from_env()), _items


def _alle_paginas(
    client: Any,
    items: Callable[[Any], List[Dict[str, Any]]],
    pad: str,
    params: Dict[str, Any],
    stop: Optional[Callable[[List[Dict[str, Any]]], bool]] = None,
) -> List[Dict[str, Any]]:
    resultaat: List[Dict[str, Any]] = []
    for pagina in range(1, MAX_PAGINAS + 1):
        batch = items(client._get(pad, {**params, "page": pagina, "size": PAGINA_GROOTTE}).json())
        resultaat.extend(batch)
        if len(batch) < PAGINA_GROOTTE or (stop and stop(batch)):
            break
    return resultaat


def haal_bonnen_uit_ridder(vroegste: date) -> List[Bon]:
    from weekplan import parse_ridder_datum

    client, items = _client()
    try:
        grens = vroegste - timedelta(days=90)

        def te_oud(batch: List[Dict[str, Any]]) -> bool:
            laatste = parse_ridder_datum(batch[-1].get("startdate")) if batch else None
            return laatste is not None and laatste.date() < grens

        joborders = _alle_paginas(
            client, items, "/production/joborders", {"sort": "startdate.desc"}, stop=te_oud
        )
        acties = _alle_paginas(
            client, items, "/crm/appointmentactions", {"filter": "joborder.id[gt]0"}
        )
        afspraken = _alle_paginas(
            client, items, "/crm/appointments", {"filter": "appointmentaction.joborder.id[gt]0"}
        )
    finally:
        client.close()
    return bouw_bonnen(joborders, acties, afspraken)


def demo_bonnen(maandag: date) -> List[Bon]:
    d = lambda n: maandag + timedelta(days=n)  # noqa: E731
    return [
        Bon("Revisie hoofdaggregaat", "Revisie", d(0), d(2), ["Eric", "Monteur E"], "Aggregaat hal 2", "200052.1"),
        Bon("Onderhoud koelsysteem", "Service en onderhoud", d(1), d(3), ["Monteur C"], "Koelunit 4", "200049.1"),
        Bon("Installatie noodstroom", "Plaatsen installatie", d(2), d(4), ["Monteur B", "Monteur D"], "Noodstroomset kantoor", "200051.1"),
        Bon("Service compressor", "Service en onderhoud", d(3), d(4), ["Eric"], "Compressor 1", "200053.1"),
        Bon("Garantie pomp", "Garantie", d(4), d(4), ["Monteur E"], "Pomp 7", "200054.1"),
        Bon("Storing windpark", "Service en onderhoud", d(4), d(5), ["Monteur C", "Monteur B"], "Windturbine 3", "200055.1"),
    ]


def main(argv: Optional[List[str]] = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--demo", action="store_true", help="voorbeeldgegevens, geen Ridder")
    ap.add_argument("--object", action="store_true", help="objectnaam + bonnummer (overschrijft .env)")
    ap.add_argument("--datum", help="doe alsof het deze dag is (JJJJ-MM-DD)")
    ap.add_argument("--uit", default=str(HIER / "public"), help="uitvoermap (standaard public/)")
    args = ap.parse_args(argv)

    _laad_env()
    nu = datetime.now(AMS)
    vandaag = date.fromisoformat(args.datum) if args.datum else nu.date()
    datums = pagina_datums(vandaag)
    vroegste = min(dag for dagen in datums for dag in dagen)

    token = os.environ.get("KANTINE_TOKEN", "").strip()
    if args.demo:
        token = "demo"  # voorbeeldgegevens komen nooit in de echte map
    if len(token) < 16 and not args.demo:
        print(
            "KANTINE_TOKEN ontbreekt of is te kort (minimaal 16 tekens). Maak er een met:\n"
            "  python3 -c \"import secrets; print(secrets.token_urlsafe(16))\"",
            file=sys.stderr,
        )
        return 2

    try:
        bonnen = demo_bonnen(datums[0][0]) if args.demo else haal_bonnen_uit_ridder(vroegste)
    except Exception as exc:  # noqa: BLE001 - bewust breed: oude pagina laten staan
        print(f"Ophalen uit Ridder mislukt, vorige pagina blijft staan: {exc}", file=sys.stderr)
        return 1

    object_weergave = args.object or _aan(os.environ.get("KANTINE_TOON_OBJECT"))
    paginas = [
        maak_pagina(i, dagen, bonnen, object_weergave)
        for i, dagen in enumerate(datums, start=1)
    ]

    uitvoermap = Path(args.uit)
    doel = uitvoermap / token
    doel.mkdir(parents=True, exist_ok=True)
    logo_naam = None
    for naam in LOGO_NAMEN:
        bron = HIER / "assets" / naam
        if bron.exists():
            shutil.copyfile(bron, doel / naam)
            logo_naam = naam
            break

    for pagina in paginas:
        inhoud = render_pagina(pagina, vandaag, nu, logo_bestand=logo_naam, demo=args.demo)
        tmp = doel / f"{pagina.nummer}.html.tmp"
        tmp.write_text(inhoud, encoding="utf-8")
        tmp.replace(doel / f"{pagina.nummer}.html")
    (doel / "index.html").write_text(render_overzicht(paginas), encoding="utf-8")
    # De hoofdpagina blijft leeg, zodat alleen de geheime link iets toont.
    (uitvoermap / "index.html").write_text(
        '<!doctype html><meta charset="utf-8"><meta name="robots" content="noindex"><title></title>',
        encoding="utf-8",
    )
    modus = "objectnaam + bonnummer" if object_weergave else "omschrijving + servicetype"
    aantallen = ", ".join(f"{p.nummer}: {len(p.kaarten)}" for p in paginas)
    print(f"Pagina's gemaakt ({modus}); bonnen per pagina -> {aantallen}")
    print(f"Map: {doel}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
