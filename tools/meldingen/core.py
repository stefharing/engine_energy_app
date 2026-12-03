"""Gedeelde logica voor de meldingen-webapp en de geplande verzending."""
from __future__ import annotations

import json
import os
import threading
from datetime import datetime
from zoneinfo import ZoneInfo

import firebase_admin
from firebase_admin import credentials, firestore, messaging

TZ = ZoneInfo("Europe/Amsterdam")
ADMINISTRATIE = os.environ.get("ADMINISTRATIE", "live")

_db = None
_db_slot = threading.Lock()


def db():
    """Firestore-client. Sleutel uit GOOGLE_APPLICATION_CREDENTIALS (pad) of
    FIREBASE_SERVICE_ACCOUNT_JSON (inhoud, voor GitHub Actions)."""
    global _db
    with _db_slot:   # de eerste pagina doet meerdere aanvragen tegelijk
        if _db is None:
            inhoud = os.environ.get("FIREBASE_SERVICE_ACCOUNT_JSON")
            if inhoud:
                cred = credentials.Certificate(json.loads(inhoud))
            else:
                cred = credentials.ApplicationDefault()
            firebase_admin.initialize_app(cred)
            _db = firestore.client()
    return _db


# ------------------------------------------------------------- ontvangers

def toestellen() -> list[dict]:
    """Alle aangemelde toestellen van de gekozen administratie."""
    uit = []
    for d in db().collection("meldingTokens").stream():
        x = d.to_dict() or {}
        if x.get("administratie", "live") != ADMINISTRATIE:
            continue
        x["token"] = d.id
        uit.append(x)
    return uit


def naam_van(t: dict) -> str:
    return (t.get("roepnaam") or t.get("voornaam") or "").strip()


def medewerkers() -> list[dict]:
    """Eén regel per medewerker, met het aantal toestellen."""
    per: dict[int, dict] = {}
    for t in toestellen():
        m = per.setdefault(
            t["medewerkerId"],
            {"id": t["medewerkerId"], "naam": t.get("naam", ""),
             "roepnaam": t.get("roepnaam", ""), "voornaam": t.get("voornaam", ""),
             "toestellen": 0},
        )
        m["toestellen"] += 1
        if t.get("roepnaam"):
            m["roepnaam"] = t["roepnaam"]
    return sorted(per.values(), key=lambda m: m["naam"].lower())


def ontvangers(doel: dict) -> list[dict]:
    """doel: {type: iedereen} | {type: groep, groepId} | {type: personen, medewerkerIds}"""
    alle = toestellen()
    soort = doel.get("type")
    if soort == "iedereen":
        return alle
    if soort == "groep":
        g = db().collection("meldingGroepen").document(doel["groepId"]).get()
        ids = set((g.to_dict() or {}).get("medewerkerIds", []))
        return [t for t in alle if t["medewerkerId"] in ids]
    if soort == "personen":
        ids = {int(i) for i in doel.get("medewerkerIds", [])}
        return [t for t in alle if t["medewerkerId"] in ids]
    raise ValueError(f"Onbekend doel: {soort!r}")


# --------------------------------------------------------------- versturen

def verstuur(titel: str, tekst: str, doel: dict, bron: str = "handmatig") -> dict:
    """Stuurt de melding. `{naam}` in titel of tekst wordt per ontvanger vervangen."""
    lijst = ontvangers(doel)
    verzonden, mislukt = 0, 0
    for t in lijst:
        naam = naam_van(t)
        titel_t = titel.replace("{naam}", naam).strip()
        tekst_t = tekst.replace("{naam}", naam).strip()
        bericht = messaging.Message(
            token=t["token"],
            notification=messaging.Notification(title=titel_t or None, body=tekst_t),
            apns=messaging.APNSConfig(payload=messaging.APNSPayload(
                aps=messaging.Aps(sound="default"))),
        )
        try:
            messaging.send(bericht)
            verzonden += 1
        except (messaging.UnregisteredError, messaging.SenderIdMismatchError):
            db().collection("meldingTokens").document(t["token"]).delete()
            mislukt += 1
        except Exception as e:  # noqa: BLE001 - één mislukte ontvanger stopt de rest niet
            print(f"Versturen mislukt ({t.get('naam')}): {e}")
            mislukt += 1
    personen = len({t["medewerkerId"] for t in lijst})
    db().collection("meldingLog").add({
        "tijd": datetime.now(TZ).isoformat(timespec="seconds"),
        "bron": bron, "titel": titel, "tekst": tekst, "doel": doel,
        "ontvangers": personen, "verzonden": verzonden, "mislukt": mislukt,
    })
    return {"ontvangers": personen, "verzonden": verzonden, "mislukt": mislukt}


# ------------------------------------------------------------ planning

def is_aan_de_beurt(p: dict, nu: datetime) -> bool:
    """Een geplande melding is aan de beurt als vandaag een gekozen dag is, de
    tijd voorbij is (maximaal 6 uur geleden, zodat een late GitHub-run hem
    nog meeneemt) en hij vandaag nog niet verstuurd is."""
    if not p.get("actief", True):
        return False
    if nu.weekday() not in p.get("dagen", []):
        return False
    try:
        uur, minuut = (int(x) for x in p.get("tijd", "").split(":"))
    except ValueError:
        return False
    gepland = nu.replace(hour=uur, minute=minuut, second=0, microsecond=0)
    if nu < gepland or (nu - gepland).total_seconds() > 6 * 3600:
        return False
    return p.get("laatsteRun") != nu.strftime("%Y-%m-%d")


def verstuur_gepland(nu: datetime | None = None) -> list[str]:
    nu = nu or datetime.now(TZ)
    gedaan = []
    for d in db().collection("meldingPlanning").stream():
        p = d.to_dict() or {}
        if not is_aan_de_beurt(p, nu):
            continue
        # Eerst markeren, zodat een tweede run niet dubbel verstuurt.
        d.reference.update({"laatsteRun": nu.strftime("%Y-%m-%d")})
        r = verstuur(p.get("titel", ""), p.get("tekst", ""), p.get("doel", {}),
                     bron=f"gepland: {p.get('naam', d.id)}")
        gedaan.append(f"{p.get('naam', d.id)}: {r}")
    return gedaan
