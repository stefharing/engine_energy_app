from datetime import datetime
from zoneinfo import ZoneInfo

import core

TZ = ZoneInfo("Europe/Amsterdam")
P = {"actief": True, "dagen": [4], "tijd": "17:00"}   # vrijdag 17:00


def nu(d, u, m=0):
    return datetime(2026, 12, d, u, m, tzinfo=TZ)


def test_vrijdag_na_tijd():
    assert core.is_aan_de_beurt(P, nu(4, 17, 3))      # vr 4 dec


def test_voor_de_tijd():
    assert not core.is_aan_de_beurt(P, nu(4, 16, 59))


def test_andere_dag():
    assert not core.is_aan_de_beurt(P, nu(3, 17, 5))  # donderdag


def test_te_laat():
    assert not core.is_aan_de_beurt(P, nu(4, 23, 30))


def test_niet_dubbel():
    assert not core.is_aan_de_beurt({**P, "laatsteRun": "2026-12-04"}, nu(4, 17, 20))


def test_uitgezet():
    assert not core.is_aan_de_beurt({**P, "actief": False}, nu(4, 17, 5))
