"""Lokale webapp om pushmeldingen te sturen en te plannen (alleen 127.0.0.1)."""
from __future__ import annotations

from pathlib import Path

from dotenv import load_dotenv

load_dotenv(Path(__file__).parent / ".env")

from fastapi import FastAPI, HTTPException  # noqa: E402
from fastapi.responses import FileResponse  # noqa: E402
from fastapi.staticfiles import StaticFiles  # noqa: E402
from firebase_admin import firestore  # noqa: E402

import core  # noqa: E402

app = FastAPI(title="Engine Energy meldingen")
app.mount("/static", StaticFiles(directory=Path(__file__).parent / "static"), name="static")


@app.get("/")
def index():
    return FileResponse(Path(__file__).parent / "static" / "index.html")


@app.get("/api/info")
def info():
    return {"administratie": core.ADMINISTRATIE}


@app.get("/api/medewerkers")
def medewerkers():
    return core.medewerkers()


@app.put("/api/medewerkers/{mid}/roepnaam")
def roepnaam(mid: int, body: dict):
    naam = (body.get("roepnaam") or "").strip()
    for t in core.toestellen():
        if t["medewerkerId"] == mid:
            core.db().collection("meldingTokens").document(t["token"]).update({"roepnaam": naam})
    return {"ok": True}


def _lijst(naam: str):
    uit = []
    for d in core.db().collection(naam).stream():
        x = d.to_dict() or {}
        x["id"] = d.id
        uit.append(x)
    return uit


@app.get("/api/groepen")
def groepen():
    return sorted(_lijst("meldingGroepen"), key=lambda g: g.get("naam", "").lower())


@app.post("/api/groepen")
def groep_maken(body: dict):
    ref = core.db().collection("meldingGroepen").document()
    ref.set({"naam": body["naam"], "medewerkerIds": [int(i) for i in body.get("medewerkerIds", [])]})
    return {"id": ref.id}


@app.put("/api/groepen/{gid}")
def groep_wijzigen(gid: str, body: dict):
    core.db().collection("meldingGroepen").document(gid).set(
        {"naam": body["naam"], "medewerkerIds": [int(i) for i in body.get("medewerkerIds", [])]})
    return {"ok": True}


@app.delete("/api/groepen/{gid}")
def groep_verwijderen(gid: str):
    in_gebruik = [p["naam"] for p in _lijst("meldingPlanning")
                  if p.get("doel", {}).get("groepId") == gid]
    if in_gebruik:
        raise HTTPException(409, "Nog in gebruik bij planning: " + ", ".join(in_gebruik))
    core.db().collection("meldingGroepen").document(gid).delete()
    return {"ok": True}


@app.get("/api/planning")
def planning():
    return sorted(_lijst("meldingPlanning"), key=lambda p: p.get("naam", "").lower())


def _planning_velden(b: dict) -> dict:
    return {
        "naam": b["naam"], "titel": b.get("titel", ""), "tekst": b["tekst"],
        "doel": b["doel"], "dagen": [int(d) for d in b["dagen"]], "tijd": b["tijd"],
        "actief": bool(b.get("actief", True)),
    }


@app.post("/api/planning")
def planning_maken(body: dict):
    ref = core.db().collection("meldingPlanning").document()
    ref.set(_planning_velden(body))
    return {"id": ref.id}


@app.put("/api/planning/{pid}")
def planning_wijzigen(pid: str, body: dict):
    # `laatsteRun` blijft staan, zodat een wijziging niet dubbel verstuurt.
    core.db().collection("meldingPlanning").document(pid).set(_planning_velden(body), merge=True)
    return {"ok": True}


@app.delete("/api/planning/{pid}")
def planning_verwijderen(pid: str):
    core.db().collection("meldingPlanning").document(pid).delete()
    return {"ok": True}


@app.post("/api/voorvertoning")
def voorvertoning(body: dict):
    lijst = core.ontvangers(body["doel"])
    namen = sorted({core.naam_van(t) or t.get("naam", "") for t in lijst})
    return {"personen": len({t["medewerkerId"] for t in lijst}),
            "toestellen": len(lijst), "namen": namen}


@app.post("/api/verstuur")
def verstuur(body: dict):
    if not (body.get("tekst") or "").strip():
        raise HTTPException(400, "Geef een tekst op.")
    return core.verstuur(body.get("titel", ""), body["tekst"], body["doel"])


@app.get("/api/log")
def log():
    docs = (core.db().collection("meldingLog")
            .order_by("tijd", direction=firestore.Query.DESCENDING).limit(50).stream())
    return [d.to_dict() for d in docs]
