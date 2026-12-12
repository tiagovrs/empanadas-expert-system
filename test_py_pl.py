"""PySWIP smoke test: Python -> Prolog -> Python, end to end.
 
Run:  python -m pytest test_py_pl.py -q  
"""
import pytest
 
from app import App
from cli import EmpanadaEngine
 
 
@pytest.fixture(scope="module")
def eng():
    return EmpanadaEngine()
 
 
def test_vocab_loaded(eng):
    v = eng.vocab()
    assert v["diets"] == ["vegetarian", "halal", "no_pork", "no_dairy"]
    assert v["tiers"]["tier_1"] == {"max_price": 1200, "symbol": "$"}
    assert len(v["flavors"]) == 9 and len(v["answers"]) == 11
 
 
def test_rank_flavors_types_and_order(eng):
    r = eng.rank_flavors(["familiar", "practical", "cautious"])
    assert r[0] == {"flavor": "pollo", "name": "Pollo", "score": 3}
    assert all(type(x["flavor"]) is str and type(x["score"]) is int for x in r)
    scores = [x["score"] for x in r]
    assert scores == sorted(scores, reverse=True) and len(r) == 9
 
 
def test_rank_flavors_respects_diet(eng):
    r = eng.rank_flavors(["bold"], diet=["vegetarian"])
    assert [x["flavor"] for x in r] == ["queso_y_cebolla", "humita", "verdura"]
 
 
def test_recommendations_shape_and_unicode(eng):
    recs = eng.get_recommendations([], "tier_3", "short", 19, ["bold"])
    assert [p["id"] for p in recs] == ["rincon_norteno", "mr_cook"]
    first = recs[0]
    assert first["name"] == "Rincón Norteño San Telmo"   # accents survive
    assert isinstance(first["price_ars"], int) and first["has_seats"] is False
    assert first["top_flavors"] == [
        {"flavor": "queso_y_cebolla", "name": "Queso y cebolla"},
        {"flavor": "roquefort", "name": "Roquefort"}]
    assert first["notes"] == []
 
 
def test_halal_note_roundtrip(eng):
    recs = eng.get_recommendations(["halal"], "tier_3", "long", 19, ["familiar"], seating="seat")
    assert recs and all(p["has_seats"] for p in recs)
    assert all(p["notes"] == ["halal_unverified"] for p in recs)
 
 
def test_empty_result_is_empty_list(eng):
    assert eng.get_recommendations([], "tier_3", "long", 3, []) == []
 
 
def test_ties_sorted_by_distance(eng):
    recs = eng.get_recommendations([], "tier_3", "long", 19, [])
    assert [p["distance_m"] for p in recs] == sorted(p["distance_m"] for p in recs)
 
 
@pytest.mark.parametrize("kwargs", [
    dict(diet=["vegan"]), dict(budget="tier_9"), dict(location="far"),
    dict(hour=24), dict(hour="12"), dict(traits=["spicy_lover"]),
    dict(seating="sit"), dict(budget="tier_1, halt"),
])
def test_invalid_input_rejected_before_prolog(eng, kwargs):
    args = dict(diet=[], budget="tier_1", location="long", hour=12, traits=[])
    args.update(kwargs)
    with pytest.raises(ValueError):
        eng.get_recommendations(**args)
 
 
def test_repeated_calls_are_stateless(eng):
    a = eng.get_recommendations(["no_dairy"], "tier_2", "medium", 13, ["practical"])
    eng.get_recommendations([], "tier_3", "long", 19, ["bold"])
    assert eng.get_recommendations(["no_dairy"], "tier_2", "medium", 13, ["practical"]) == a
 
 
def run_app(eng, inputs):
    script = iter(inputs)
    out = []
    places = App(eng, ask=lambda _: next(script), say=out.append).run()
    return places, "\n".join(out)
 
 
def test_full_cli_flow_scripted(eng):
    # vegetarian n, halal n, eats pork n, dairy y,
    # budget 3 ($$$), walk 3 (long), seating 2 (grab), time 3 (night),
    # quiz 1 / 1 / 4  (q1 a, q2 a, q3 d -> familiar, practical, cautious)
    places, text = run_app(eng, ["n", "n", "n", "y", "3", "3", "2", "3", "1", "1", "4"])
    assert "Pollo" in text and "vegan options" in text
    assert "1 - $" in text and "3 - $$$" in text
    assert "1 - Short distance" in text and "2 - Grab and go" in text
    assert "3 - Night" in text and "4 - Stick close" in text
    assert [p["id"] for p in places][0] == "rincon_norteno"      # closest of the ties
    assert len(places) == 6 and all(p["score"] == 3 for p in places)
    assert all([f["flavor"] for f in p["top_flavors"]] == ["pollo"] for p in places)
    assert "panceta" not in text.lower()                          # no_pork applied
 
 
def test_time_of_day_maps_to_opening_hours(eng):
    # morning: rincon_norteno and big_pizza are closed
    morning, _ = run_app(eng, ["n", "y", "y", "3", "3", "2", "1", "1", "1", "1"])
    assert {p["id"] for p in morning} == {"mr_cook", "tienda_empanadas", "central", "el_hornero"}
    # night: all six are open
    night, _ = run_app(eng, ["n", "y", "y", "3", "3", "2", "3", "1", "1", "1"])
    assert len(night) == 6
 
 
def test_menu_choices_map_to_filters(eng):
    # $ budget, short walk, seat: no place qualifies
    none, text = run_app(eng, ["n", "y", "y", "1", "1", "1", "3", "1", "1", "1"])
    assert none == [] and "No place matches" in text
    # $$ budget, medium walk, grab, afternoon
    mid, _ = run_app(eng, ["n", "y", "y", "2", "2", "2", "2", "1", "1", "1"])
    assert {p["id"] for p in mid} == {"mr_cook", "big_pizza", "tienda_empanadas", "central"}
 
 
def test_bad_menu_input_reprompts(eng):
    inputs = ["n", "y", "y",
              "0", "x", "4", "", "3",     # budget: four bad answers, then 3
              "3", "2", "3",
              "5", "1", "1", "1"]         # quiz q1 has 3 options: 5 is rejected
    places, text = run_app(eng, inputs)
    assert text.count("Type a number from 1 to 3.") == 5
    assert places
 
 
if __name__ == "__main__":
    raise SystemExit(pytest.main([__file__, "-q"]))
 