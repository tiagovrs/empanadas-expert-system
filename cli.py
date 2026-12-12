"""Thin PySWIP wrapper around the stateless Prolog engine.

Python owns all state. Prolog (kb.pl + engine.pl) only answers questions.
Inputs cross the boundary as atoms, integers and lists of atoms, built into
a query string after validation against the vocabulary in kb.pl. Results
come back as plain atoms, numbers and lists, never as compound terms:
the sorted match/4 list is destructured inside the Prolog query.
"""
from __future__ import annotations

from pathlib import Path
from typing import Iterable, Sequence

from pyswip import Prolog

HERE = Path(__file__).resolve().parent


class EmpanadaEngine:
    """Loads kb.pl and engine.pl once and exposes plain Python functions."""

    _loaded_from: Path | None = None  # PySWIP's Prolog() is process-wide

    def __init__(self, base_dir: Path | str = HERE):
        base = Path(base_dir).resolve()
        self._prolog = Prolog()
        if EmpanadaEngine._loaded_from is None:
            self._prolog.consult((base / "kb.pl").as_posix())
            self._prolog.consult((base / "engine.pl").as_posix())
            EmpanadaEngine._loaded_from = base
        self._vocab = self._load_vocab()

    # ------------------------------------------------------------------
    # Vocabulary (static facts read from kb.pl, cached)
    # ------------------------------------------------------------------
    def _all(self, query: str) -> list[dict]:
        """Run a query to exhaustion. Always consumes the generator so the
        Prolog query is closed before the next one starts."""
        return list(self._prolog.query(query))

    def _load_vocab(self) -> dict:
        tiers = {r["T"]: {"max_price": r["C"], "symbol": r["S"]}
                 for r in self._all("kb:price_tier(T, C, S)")}
        return {
            "diets": [r["D"] for r in self._all("kb:diet(D)")],
            "tiers": tiers,
            "walks": [r["W"] for r in self._all("kb:walk_limit(W, _)")],
            "seatings": [r["S"] for r in self._all("kb:seating_option(S)")],
            "traits": [r["T"] for r in self._all("kb:trait(T)")],
            "flavors": {r["F"]: r["N"] for r in self._all("kb:flavor(F, N)")},
            "answers": {(r["Q"], r["A"]): r["T"]
                        for r in self._all("kb:answer_trait(Q, A, T)")},
        }

    def vocab(self) -> dict:
        return self._vocab

    def trait_for_answer(self, question: str, answer: str) -> str:
        """Trait expressed by a quiz answer, e.g. ('q1', 'a') -> 'familiar'."""
        try:
            return self._vocab["answers"][(question, answer)]
        except KeyError:
            raise ValueError(f"unknown quiz answer: {question}/{answer}") from None

    # ------------------------------------------------------------------
    # Validation and serialization
    # ------------------------------------------------------------------
    @staticmethod
    def _check_member(name: str, value: str, allowed: Iterable[str]) -> str:
        allowed = list(allowed)
        if value not in allowed:
            raise ValueError(f"invalid {name} {value!r}; expected one of {allowed}")
        return value

    def _atoms(self, name: str, values: Sequence[str], allowed: Iterable[str]) -> str:
        """Render a validated list of atoms: [a,b,c]. Values come only from
        the kb vocabulary, so nothing user-typed reaches the query string."""
        allowed = list(allowed)
        checked = [self._check_member(name, v, allowed) for v in values]
        return "[" + ",".join(checked) + "]"

    # ------------------------------------------------------------------
    # Public API
    # ------------------------------------------------------------------
    def rank_flavors(self, traits: Sequence[str], diet: Sequence[str] = ()) -> list[dict]:
        """Flavors allowed by `diet`, best match for `traits` first.

        Returns [{"flavor", "name", "score"}, ...]."""
        v = self._vocab
        diet_t = self._atoms("diet", diet, v["diets"])
        traits_t = self._atoms("trait", traits, v["traits"])
        rows = self._all(
            f"engine:rank_flavors({diet_t}, {traits_t}, R), "
            f"nth1(_, R, flavor_score(F, S))"
        )
        return [{"flavor": r["F"], "name": v["flavors"][r["F"]], "score": r["S"]}
                for r in rows]

    def get_recommendations(self, diet: Sequence[str], budget: str, location: str,
                            hour: int, traits: Sequence[str],
                            seating: str = "grab") -> list[dict]:
        """Ranked places that pass every hard filter.

        location is 'short', 'medium' or 'long'; hour is 0..23.
        Returns [{"id", "name", "price_ars", "distance_m", "has_seats",
                  "score", "top_flavors": [{"flavor","name"}], "notes"}, ...]
        best first."""
        v = self._vocab
        diet_t = self._atoms("diet", diet, v["diets"])
        traits_t = self._atoms("trait", traits, v["traits"])
        self._check_member("budget", budget, v["tiers"])
        self._check_member("location", location, v["walks"])
        self._check_member("seating", seating, v["seatings"])
        if isinstance(hour, bool) or not isinstance(hour, int) or not 0 <= hour <= 23:
            raise ValueError(f"invalid hour {hour!r}; expected an integer 0..23")

        rows = self._all(
            f"engine:get_recommendations({diet_t}, {budget}, {location}, {seating}, "
            f"{hour}, {traits_t}, Ms), "
            f"nth1(_, Ms, match(place(Id, Name, Price, Dist, Seats), Score, Top, Notes))"
        )
        return [{
            "id": r["Id"],
            "name": r["Name"],
            "price_ars": r["Price"],
            "distance_m": r["Dist"],
            "has_seats": r["Seats"] == "yes",
            "score": r["Score"],
            "top_flavors": [{"flavor": f, "name": v["flavors"][f]} for f in r["Top"]],
            "notes": list(r["Notes"]),
        } for r in rows]

