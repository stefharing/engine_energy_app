import sys
from datetime import date, datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from weekplan import (  # noqa: E402
    AMS,
    MAX_KAARTEN,
    Bon,
    bouw_bonnen,
    kies_stap,
    kleur_voor,
    kort_naam,
    maak_pagina,
    pagina_datums,
    pagina_titel,
    parse_ridder_datum,
    render_pagina,
)

MA = date(2026, 11, 30)  # maandag
NU = datetime(2026, 11, 30, 6, 0, tzinfo=AMS)


def test_datum_van_ridder_is_utc_en_wordt_lokaal():
    dt = parse_ridder_datum("2026-11-24T23:30:00")  # 23:30 UTC = 00:30 de volgende dag
    assert dt.date() == date(2026, 11, 25)
    assert parse_ridder_datum("2026-11-24T10:00:00.1234567Z").hour == 11
    assert parse_ridder_datum("2026-11-24T10:00:00.12Z").hour == 11
    assert parse_ridder_datum(None) is None
    assert parse_ridder_datum("onzin") is None


def test_pagina_datums_doordeweeks():
    paginas = pagina_datums(date(2026, 12, 2))  # woensdag
    assert [p[0] for p in paginas[:5]] == [date(2026, 11, 30) + (date(2026, 12, 1) - date(2026, 11, 30)) * i for i in range(5)]
    assert paginas[5] == [date(2026, 12, 5), date(2026, 12, 6)]


def test_pagina_datums_in_het_weekend_schuiven_werkdagen_door():
    paginas = pagina_datums(date(2026, 12, 5))  # zaterdag
    assert paginas[0] == [date(2026, 12, 7)]  # komende maandag
    assert paginas[4] == [date(2026, 12, 11)]
    assert paginas[5] == [date(2026, 12, 5), date(2026, 12, 6)]  # lopend weekend


def test_titels():
    assert pagina_titel([date(2026, 12, 1)]) == "Dinsdag 1 december"
    assert pagina_titel([date(2026, 12, 5), date(2026, 12, 6)]) == "Weekend 5 en 6 december"
    assert pagina_titel([date(2027, 1, 30), date(2027, 1, 31)]) == "Weekend 30 en 31 januari"
    assert pagina_titel([date(2026, 10, 31), date(2026, 11, 1)]) == "Weekend 31 oktober en 1 november"


def test_bon_met_monteurs_uit_afspraken():
    jo = [{
        "id": 7, "description": "Revisie aggregaat", "startdate": "2026-11-23T07:00:00",
        "endtime": "2026-11-25T15:00:00", "servicemechanic": {"id": 1, "recordtag": "Eric"},
        "servicetype": {"description": "Revisie"},
    }]
    acties = [{"id": 50, "joborder": {"id": 7}}]
    afspraken = [
        {"appointmentaction": {"id": 50}, "employee": {"id": 1, "recordtag": "Eric"}},
        {"appointmentaction": {"id": 50}, "employee": {"id": 2, "recordtag": "Jan"}},
        {"appointmentaction": {"id": 99}, "employee": {"id": 3, "recordtag": "Ander"}},
    ]
    [bon] = bouw_bonnen(jo, acties, afspraken)
    assert bon.naam == "Revisie aggregaat"
    assert bon.monteurs == ["Eric", "Jan"]
    assert (bon.start, bon.eind) == (date(2026, 11, 23), date(2026, 11, 25))


def test_bon_zonder_datum_wordt_overgeslagen_en_zonder_omschrijving_krijgt_ordernummer():
    jo = [
        {"id": 1, "description": "x"},
        {"id": 2, "description": "", "order": {"recordtag": "200052"}, "startdate": "2026-11-23T07:00:00"},
    ]
    [bon] = bouw_bonnen(jo)
    assert (bon.naam, bon.nummer) == ("", "200052")
    [kaart] = maak_pagina(1, [date(2026, 11, 23)], [bon]).kaarten
    assert kaart.titel == "200052"


def test_bon_staat_op_elke_dag_waarop_hij_loopt():
    bon = Bon("Lang", "Revisie", date(2026, 11, 30), date(2026, 12, 2), ["A"])
    dagen = pagina_datums(MA)
    aantallen = [len(maak_pagina(i, d, [bon]).kaarten) for i, d in enumerate(dagen, 1)]
    assert aantallen == [1, 1, 1, 0, 0, 0]
    labels = [maak_pagina(i, dagen[i - 1], [bon]).kaarten[0].label for i in (1, 2, 3)]
    assert labels == ["Revisie · Dag 1 van 3", "Revisie · Dag 2 van 3", "Revisie · Dag 3 van 3"]


def test_weekendpagina_bevat_bonnen_van_zaterdag_en_zondag():
    bonnen = [
        Bon("Za", "Garantie", date(2026, 12, 5), date(2026, 12, 5)),
        Bon("Zo", "Garantie", date(2026, 12, 6), date(2026, 12, 6)),
        Bon("Vr", "Garantie", date(2026, 12, 4), date(2026, 12, 4)),
        Bon("Vr-za", "Garantie", date(2026, 12, 4), date(2026, 12, 5)),
    ]
    pagina = maak_pagina(6, pagina_datums(MA)[5], bonnen)
    assert [k.titel for k in pagina.kaarten] == ["Vr-za", "Za", "Zo"]
    assert pagina.kaarten[0].label.endswith("Dag 2 van 2")


def test_te_veel_bonnen_worden_afgekapt_met_telling():
    bonnen = [Bon(f"Bon {i:02d}", "Garantie", MA, MA) for i in range(MAX_KAARTEN + 3)]
    pagina = maak_pagina(1, [MA], bonnen)
    assert len(pagina.kaarten) == MAX_KAARTEN
    assert pagina.verborgen == 3
    assert "+ 3 bon(nen) niet getoond" in render_pagina(pagina, MA, NU)


def test_kleur_is_stabiel_en_bekende_types_hebben_vaste_kleur():
    assert kleur_voor("Revisie") == kleur_voor(" revisie ")
    assert kleur_voor("Onbekend type") == kleur_voor("onbekend type")
    assert kleur_voor("") == "#44546A"


def test_html_ontsnapt_tekst_en_toont_vandaag():
    bon = Bon("<script>x</script>", "Revisie", MA, MA, ["O'Neil"])
    out = render_pagina(maak_pagina(1, [MA], [bon]), MA, NU)
    assert "<script>x" not in out
    assert "&lt;script&gt;" in out
    assert "bijgewerkt om 06:00" in out
    assert "Vandaag" in out
    assert "Maandag 30 november" in out
    anders = render_pagina(maak_pagina(2, [date(2026, 12, 1)], [bon]), MA, NU)
    assert "Vandaag" not in anders


def test_lege_dag_toont_melding():
    out = render_pagina(maak_pagina(1, [MA], []), MA, NU)
    assert "Geen servicebonnen gepland" in out


def test_korte_naam_laat_extra_voornamen_weg_maar_houdt_tussenvoegsels():
    assert kort_naam("Steffan Martinus Maria Haring") == "Steffan Haring"
    assert kort_naam("Brenda van der Drift") == "Brenda van der Drift"
    assert kort_naam("Jan J. de Vries") == "Jan de Vries"
    assert kort_naam("Eric") == "Eric"
    assert kort_naam("Eric Jansen") == "Eric Jansen"


def test_objectweergave_toont_objectnaam_en_bonnummer_en_valt_terug():
    jo = [{
        "id": 7, "recordtag": "200052.1", "description": "Revisie aggregaat",
        "startdate": "2026-11-30T07:00:00", "serviceobject": {"description": "Aggregaat hal 2"},
        "servicemechanic": {"id": 1, "recordtag": "Eric"}, "servicetype": {"description": "Revisie"},
    }]
    bon = bouw_bonnen(jo)[0]
    assert (bon.object_naam, bon.nummer) == ("Aggregaat hal 2", "200052.1")
    [standaard] = maak_pagina(1, [MA], [bon]).kaarten
    assert standaard.titel == "Revisie aggregaat"
    assert standaard.label == "Revisie · Aggregaat hal 2 · 200052.1"
    [obj] = maak_pagina(1, [MA], [bon], object_weergave=True).kaarten
    assert (obj.titel, obj.label, obj.monteurs) == ("Aggregaat hal 2", "200052.1", ["Eric"])
    zonder = Bon("Losse bon", "Garantie", MA, MA, ["Eric"])
    [kaart] = maak_pagina(1, [MA], [zonder], object_weergave=True).kaarten
    assert kaart.titel == "Losse bon"


def test_bon_zonder_omschrijving_toont_objectnaam_groot_met_type_en_nummer():
    bon = Bon("", "Onderhoud", MA, MA, ["Eric"], "Koelunit 4", "200049.1")
    [kaart] = maak_pagina(1, [MA], [bon]).kaarten
    assert kaart.titel == "Koelunit 4"
    assert kaart.label == "Onderhoud · 200049.1"


def test_niets_wordt_afgekapt_en_teksten_mogen_over_meer_regels():
    lang = "Revisie van de hoofdaggregaat in het noordelijke machinegebouw " * 2
    bon = Bon(lang.strip(), "Revisie", MA, MA, ["Steffan Haring", "Eric Jansen"], "Object met een erg lange naam", "200052.1")
    out = render_pagina(maak_pagina(1, [MA], [bon]), MA, NU)
    assert lang.strip() in out
    assert "text-overflow" not in out
    regel = next(r for r in out.splitlines() if r.startswith(".naam{") or r.startswith(".sub{"))
    assert "nowrap" not in regel


def test_stap_wordt_kleiner_als_er_meer_of_langere_teksten_zijn():
    paar = maak_pagina(1, [MA], [Bon("Kort", "Revisie", MA, MA, ["Eric"])]).kaarten
    veel = maak_pagina(
        1, [MA], [Bon(f"Een vrij lange omschrijving van bon {i}", "Revisie", MA, MA, ["Eric", "Jan"]) for i in range(MAX_KAARTEN)]
    ).kaarten
    assert kies_stap(paar)["naam"] > kies_stap(veel)["naam"]
    assert kies_stap(paar)["kolommen"] == 1


def test_bovenbalk_toont_dag_week_en_tabs():
    out = render_pagina(maak_pagina(3, [date(2026, 12, 2)], []), MA, NU)
    assert "Woensdag" in out and "2 december" in out
    assert "<small>WEEK</small>49" in out
    assert '<div class="tab actief">Wo</div>' in out
