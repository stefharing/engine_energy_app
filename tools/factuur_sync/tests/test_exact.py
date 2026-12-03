"""Tests voor exact.py met een nep-Exact (geen netwerk nodig)."""

import json
import sys
from pathlib import Path
from urllib.parse import parse_qs

import httpx
import pytest
from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import app as app_module  # noqa: E402
from exact import ExactAuth, ExactClient, ExactConfig, ExactError, ExactNotConnected  # noqa: E402


class FakeExact:
    def __init__(self):
        self.refreshes = 0
        self.calls = []

    def __call__(self, request: httpx.Request) -> httpx.Response:
        path = request.url.path
        self.calls.append(path)
        if path == "/api/oauth2/token":
            form = {k: v[0] for k, v in parse_qs(request.content.decode()).items()}
            assert form["client_id"] == "cid" and form["client_secret"] == "geheim"
            if form["grant_type"] == "authorization_code":
                assert form["code"] == "CODE1"
                n = 0
            else:
                if form["refresh_token"] != f"r{self.refreshes}":
                    return httpx.Response(400, text="invalid_grant")  # oud token hergebruikt
                self.refreshes += 1
                n = self.refreshes
            return httpx.Response(200, json={"access_token": f"a{n}", "refresh_token": f"r{n}", "expires_in": "600"})
        assert request.headers["authorization"].startswith("Bearer a")
        if path == "/api/v1/current/Me":
            return httpx.Response(200, json={"d": {"results": [{"CurrentDivision": 123456}]}})
        if path == "/api/v1/123456/salesentry/SalesEntries":
            assert request.url.params["$filter"] == "InvoiceNumber eq 2024001"
            return httpx.Response(200, json={"d": {"results": [{"EntryID": "g-1", "InvoiceNumber": 2024001}]}})
        return httpx.Response(404, text="onbekend")


@pytest.fixture
def setup(tmp_path):
    fake = FakeExact()
    cfg = ExactConfig("cid", "geheim", "https://x.github.io/cb/", token_file=tmp_path / "t.json")
    now = [1000.0]
    auth = ExactAuth(cfg, transport=httpx.MockTransport(fake), clock=lambda: now[0])
    client = ExactClient(auth, transport=httpx.MockTransport(fake))
    return fake, auth, client, now, cfg


def test_authorize_url(setup):
    _, auth, *_ = setup
    url = auth.authorize_url()
    assert url.startswith("https://start.exactonline.nl/api/oauth2/auth?")
    assert "client_id=cid" in url and "response_type=code" in url
    assert "redirect_uri=https%3A%2F%2Fx.github.io%2Fcb%2F" in url


def test_not_connected_until_code_exchanged(setup):
    _, auth, client, *_ = setup
    assert not auth.is_connected()
    with pytest.raises(ExactNotConnected):
        client.division()
    auth.exchange_code(" CODE1 ")
    assert auth.is_connected()


def test_refresh_rotates_token_and_is_saved(setup):
    fake, auth, _, now, cfg = setup
    auth.exchange_code("CODE1")
    assert auth.access_token() == "a0"      # nog geldig, geen refresh
    assert fake.refreshes == 0
    now[0] += 590                            # bijna verlopen
    assert auth.access_token() == "a1"
    assert json.loads(cfg.token_file.read_text())["refresh_token"] == "r1"
    now[0] += 590
    assert auth.access_token() == "a2"       # werkt alleen als r1 werd bewaard
    assert oct(cfg.token_file.stat().st_mode & 0o777) == "0o600"


def test_dead_refresh_token_asks_for_new_login(setup):
    fake, auth, _, now, cfg = setup
    auth.exchange_code("CODE1")
    cfg.token_file.write_text(json.dumps({"access_token": "x", "refresh_token": "fout", "expires_at": 0}))
    with pytest.raises(ExactNotConnected):
        auth.access_token()


def test_find_sales_entries(setup):
    _, auth, client, *_ = setup
    auth.exchange_code("CODE1")
    assert client.division() == 123456
    assert client.find_sales_entries("2024001")[0]["EntryID"] == "g-1"
    with pytest.raises(ValueError, match="numeriek"):
        client.find_sales_entries("F-7")


def test_rate_limit_error():
    def limited(request):
        if request.url.path == "/api/oauth2/token":
            return httpx.Response(200, json={"access_token": "a", "refresh_token": "r", "expires_in": 600})
        return httpx.Response(429, text="te veel", headers={"Retry-After": "42"})

    import tempfile
    cfg = ExactConfig("c", "s", "https://r/", token_file=Path(tempfile.mkdtemp()) / "t.json")
    auth = ExactAuth(cfg, transport=httpx.MockTransport(limited))
    auth.exchange_code("x")
    with pytest.raises(ExactError) as exc:
        ExactClient(auth, transport=httpx.MockTransport(limited)).division()
    assert exc.value.status == 429 and exc.value.retry_after == 42


def test_api_endpoints(setup, monkeypatch):
    fake, auth, client, *_ = setup
    for k in ("EXACT_CLIENT_ID", "EXACT_CLIENT_SECRET", "EXACT_REDIRECT_URI"):
        monkeypatch.setenv(k, "x")
    app_module.app.dependency_overrides[app_module.get_exact_auth] = lambda: auth
    app_module.app.dependency_overrides[app_module.get_exact_client] = lambda: client
    try:
        c = TestClient(app_module.app, raise_server_exceptions=False)
        assert c.get("/api/exact/sales-entries", params={"invoice_number": "2024001"}).status_code == 401
        assert c.post("/api/exact/code", json={"code": "  "}).status_code == 400
        assert c.post("/api/exact/code", json={"code": "CODE1"}).json()["connected"] is True
        r = c.get("/api/exact/sales-entries", params={"invoice_number": "2024001"}).json()
        assert r["division"] == 123456 and r["items"][0]["EntryID"] == "g-1"
        assert c.get("/api/exact/authorize-url").json()["url"].startswith("https://start.exactonline.nl")
        assert c.post("/api/exact/disconnect").json()["connected"] is False
    finally:
        app_module.app.dependency_overrides.clear()


def test_status_when_not_configured(monkeypatch):
    for k in ("EXACT_CLIENT_ID", "EXACT_CLIENT_SECRET", "EXACT_REDIRECT_URI"):
        monkeypatch.delenv(k, raising=False)
    r = TestClient(app_module.app).get("/api/exact/status").json()
    assert r == {"configured": False, "connected": False}
