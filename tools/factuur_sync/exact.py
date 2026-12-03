"""Kleine client voor de Exact Online REST API (alleen OAuth + zoeken).

Net als ridder.py los van de webapp, zodat het latere server-/cronscript
dezelfde module gebruikt. Op dit moment alleen-lezen: inloggen (OAuth2) en
een verkoopboeking zoeken op factuurnummer. Het uploaden van de pdf komt
pas als de koppeling tussen document en boeking is vastgesteld.

Inloggen:
    1. authorize_url()  -> open in de browser, log in bij Exact
    2. Exact stuurt je naar de callback-pagina, die de code toont
    3. ExactAuth.exchange_code(code) wisselt die in en bewaart de tokens

Let op: een access token leeft 10 minuten en bij elke refresh geeft Exact een
NIEUW refresh token en vervalt het oude. Daarom wordt het nieuwe token direct
weggeschreven (ExactAuth._save), voordat er iets anders gebeurt.
"""

from __future__ import annotations

import json
import os
import threading
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Mapping, Optional
from urllib.parse import urlencode

import httpx

DEFAULT_BASE = "https://start.exactonline.nl"
DEFAULT_TOKEN_FILE = Path(__file__).parent / ".exact_tokens.json"
REFRESH_MARGE = 30  # seconden voor verlopen al verversen


class ExactError(Exception):
    def __init__(self, status: int, body: str, url: str = "", retry_after: Optional[int] = None):
        super().__init__(f"Exact antwoordde {status} op {url}: {body[:300]}")
        self.status = status
        self.body = body
        self.url = url
        self.retry_after = retry_after


class ExactNotConnected(ExactError):
    """Nog niet (of niet meer) verbonden: opnieuw inloggen via de webapp."""

    def __init__(self, reason: str):
        super().__init__(401, reason)


@dataclass(frozen=True)
class ExactConfig:
    client_id: str
    client_secret: str
    redirect_uri: str
    base_url: str = DEFAULT_BASE
    token_file: Path = DEFAULT_TOKEN_FILE

    @classmethod
    def from_env(cls, env: Optional[Mapping[str, str]] = None) -> "ExactConfig":
        env = os.environ if env is None else env
        missing = [
            name
            for name in ("EXACT_CLIENT_ID", "EXACT_CLIENT_SECRET", "EXACT_REDIRECT_URI")
            if not env.get(name, "").strip()
        ]
        if missing:
            raise ValueError("Ontbrekend in .env: " + ", ".join(missing))
        return cls(
            client_id=env["EXACT_CLIENT_ID"].strip(),
            client_secret=env["EXACT_CLIENT_SECRET"].strip(),
            redirect_uri=env["EXACT_REDIRECT_URI"].strip(),
            base_url=env.get("EXACT_BASE_URL", DEFAULT_BASE).strip().rstrip("/"),
            token_file=Path(env.get("EXACT_TOKEN_FILE", "") or DEFAULT_TOKEN_FILE),
        )


def exact_configured(env: Optional[Mapping[str, str]] = None) -> bool:
    env = os.environ if env is None else env
    return all(env.get(n, "").strip() for n in ("EXACT_CLIENT_ID", "EXACT_CLIENT_SECRET", "EXACT_REDIRECT_URI"))


class ExactAuth:
    def __init__(
        self,
        config: ExactConfig,
        transport: Optional[httpx.BaseTransport] = None,
        clock=time.time,
    ):
        self.config = config
        self._http = httpx.Client(base_url=config.base_url, timeout=30.0, transport=transport)
        self._lock = threading.Lock()
        self._clock = clock

    # --- inloggen -------------------------------------------------------
    def authorize_url(self) -> str:
        query = urlencode(
            {
                "client_id": self.config.client_id,
                "redirect_uri": self.config.redirect_uri,
                "response_type": "code",
                "force_login": "0",
            }
        )
        return f"{self.config.base_url}/api/oauth2/auth?{query}"

    def exchange_code(self, code: str) -> None:
        self._token_request(
            {
                "grant_type": "authorization_code",
                "code": code.strip(),
                "redirect_uri": self.config.redirect_uri,
            }
        )

    # --- tokens ---------------------------------------------------------
    def is_connected(self) -> bool:
        return bool(self._load().get("refresh_token"))

    def access_token(self) -> str:
        with self._lock:
            tokens = self._load()
            if not tokens.get("refresh_token"):
                raise ExactNotConnected("Nog niet verbonden met Exact: log eerst in via de webapp.")
            if tokens.get("access_token") and tokens.get("expires_at", 0) - REFRESH_MARGE > self._clock():
                return tokens["access_token"]
            self._token_request({"grant_type": "refresh_token", "refresh_token": tokens["refresh_token"]})
            return self._load()["access_token"]

    def disconnect(self) -> None:
        try:
            self.config.token_file.unlink()
        except FileNotFoundError:
            pass

    def _token_request(self, form: Dict[str, str]) -> None:
        form = {**form, "client_id": self.config.client_id, "client_secret": self.config.client_secret}
        try:
            response = self._http.post("/api/oauth2/token", data=form)
        except httpx.HTTPError as exc:
            raise ExactError(0, f"Geen verbinding met Exact: {exc}", "/api/oauth2/token") from exc
        if response.status_code >= 400:
            # Bij een ongeldig/verlopen refresh token moet er opnieuw ingelogd worden.
            if form["grant_type"] == "refresh_token" and response.status_code in (400, 401):
                raise ExactNotConnected("Het refresh token is niet meer geldig: log opnieuw in via de webapp.")
            raise ExactError(response.status_code, response.text, "/api/oauth2/token")
        data = response.json()
        self._save(
            {
                "access_token": data["access_token"],
                "refresh_token": data["refresh_token"],
                "expires_at": self._clock() + int(data.get("expires_in", 600)),
            }
        )

    def _load(self) -> Dict[str, Any]:
        try:
            return json.loads(self.config.token_file.read_text())
        except (FileNotFoundError, ValueError):
            return {}

    def _save(self, tokens: Dict[str, Any]) -> None:
        path = self.config.token_file
        tmp = path.with_name(path.name + ".tmp")
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as handle:
            json.dump(tokens, handle)
        os.replace(tmp, path)  # atomisch: nooit een half geschreven tokenbestand


def _results(body: Any) -> List[Dict[str, Any]]:
    """OData v2: {'d': {'results': [...]}} (lijst) of {'d': [...]} / {'d': {...}}."""
    data = body.get("d", body) if isinstance(body, dict) else body
    if isinstance(data, dict) and isinstance(data.get("results"), list):
        return data["results"]
    if isinstance(data, list):
        return data
    return [data] if isinstance(data, dict) else []


class ExactClient:
    def __init__(
        self,
        auth: ExactAuth,
        transport: Optional[httpx.BaseTransport] = None,
        timeout: float = 30.0,
    ):
        self.auth = auth
        self._http = httpx.Client(base_url=auth.config.base_url, timeout=timeout, transport=transport)
        self._division: Optional[int] = None

    def _get(self, path: str, params: Optional[Dict[str, Any]] = None) -> Any:
        headers = {"Authorization": f"Bearer {self.auth.access_token()}", "Accept": "application/json"}
        try:
            response = self._http.get(path, params=params, headers=headers)
        except httpx.HTTPError as exc:
            raise ExactError(0, f"Geen verbinding met Exact: {exc}", path) from exc
        if response.status_code == 429:
            retry = response.headers.get("Retry-After") or response.headers.get("X-RateLimit-Minutely-Reset")
            raise ExactError(429, response.text, str(response.url), int(retry) if retry and retry.isdigit() else None)
        if response.status_code >= 400:
            raise ExactError(response.status_code, response.text, str(response.url))
        return response.json()

    def division(self) -> int:
        """De huidige administratie van de ingelogde gebruiker (telt niet mee voor de daglimiet)."""
        if self._division is None:
            me = _results(self._get("/api/v1/current/Me", {"$select": "CurrentDivision,FullName"}))
            if not me or "CurrentDivision" not in me[0]:
                raise ExactError(500, "Geen CurrentDivision in antwoord van current/Me", "/api/v1/current/Me")
            self._division = int(me[0]["CurrentDivision"])
        return self._division

    def find_sales_entries(self, invoice_number: Any) -> List[Dict[str, Any]]:
        """Zoekt verkoopboeking(en) op factuurnummer. Alleen-lezen."""
        try:
            number = int(str(invoice_number).strip())
        except ValueError as exc:
            raise ValueError(f"Factuurnummer '{invoice_number}' is niet numeriek; Exact zoekt op een getal.") from exc
        return _results(
            self._get(
                f"/api/v1/{self.division()}/salesentry/SalesEntries",
                {
                    "$filter": f"InvoiceNumber eq {number}",
                    "$select": "EntryID,EntryNumber,InvoiceNumber,Customer,CustomerName,Journal,Type,Document,DocumentNumber,AmountDC,EntryDate",
                },
            )
        )
