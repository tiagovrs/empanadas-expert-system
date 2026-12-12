"""Console UI for the San Telmo empanada expert system.

Python owns every question, answer and piece of session state. The Prolog
engine is only called twice: once to rank flavors (step 3) and once to rank
places (step 4).
"""
from __future__ import annotations

from dataclasses import dataclass, field
from typing import Callable

from prolog_client import EmpanadaEngine

# Quiz wording. The option texts below are PLACEHOLDERS written from each
# option's trait: replace them with your original wording. What matters is
# the (question, option) keys, which map to traits in kb.pl (answer_trait/3).
QUIZ = [
    ("q1", "How do you react to unfamiliar experiences?", {
        "a": "I prefer to stay with what I already know.",
        "b": "I face them head-on; strong flavors don't scare me.",
        "c": "I treat them like a game and try to have fun.",
    }),
    ("q2", "How would you describe the way you make decisions?", {
        "a": "Practical: I pick what's convenient and reliable.",
        "b": "I think it over carefully before choosing.",
        "c": "I decide fast and stick to it.",
        "d": "I follow my imagination, the weirder the better.",
    }),
    ("q3", "You're at a party where you don't know anyone. What do you do?", {
        "a": "Go with the flow and chat with whoever is nearby.",
        "b": "Stay on the side and observe.",
        "c": "Introduce myself to people with confidence.",
        "d": "Stick close to the one person I kind of know.",
    }),
]

HOUR_HINT = "morning 6-12, afternoon 12-18, night 17-24"


@dataclass
class Session:
    diet: list[str] = field(default_factory=list)
    budget: str = "tier_3"
    location: str = "long"
    seating: str = "grab"
    hour: int = 12
    answers: dict[str, str] = field(default_factory=dict)
    traits: list[str] = field(default_factory=list)


class App:
    def __init__(self, engine: EmpanadaEngine,
                 ask: Callable[[str], str] = input,
                 say: Callable[[str], None] = print):
        self.engine, self.ask, self.say = engine, ask, say
        self.s = Session()

    # ---- input helpers ------------------------------------------------
    def _yes_no(self, prompt: str) -> bool:
        while True:
            a = self.ask(f"{prompt} [y/n]: ").strip().lower()
            if a in ("y", "yes", "s", "si", "sí"):
                return True
            if a in ("n", "no"):
                return False
            self.say("Please answer y or n.")

    def _choice(self, prompt: str, options: dict[str, str]) -> str:
        """options: key -> label. Returns the chosen key."""
        self.say(prompt)
        for k, label in options.items():
            self.say(f"  {k}) {label}")
        while True:
            a = self.ask("> ").strip().lower()
            if a in options:
                return a
            self.say(f"Choose one of: {', '.join(options)}")

    def _hour(self) -> int:
        while True:
            a = self.ask(f"What hour will you eat? (0-23; {HOUR_HINT}): ").strip()
            if a.isdigit() and 0 <= int(a) <= 23:
                return int(a)
            self.say("Enter a whole number from 0 to 23.")

    # ---- the four steps ----------------------------------------------
    def step1_diet(self) -> None:
        self.say("\n== Step 1/4: Dietary restrictions ==")
        self.say("(Note: no place in the knowledge base offers vegan options.)")
        diet: list[str] = []
        if self._yes_no("Are you vegetarian?"):
            diet.append("vegetarian")  # halal/pork questions are skipped
        else:
            if self._yes_no("Do you need halal food?"):
                diet.append("halal")   # pork question is skipped
            elif not self._yes_no("Do you eat pork?"):
                diet.append("no_pork")
        if not self._yes_no("Can you eat dairy?"):
            diet.append("no_dairy")
        self.s.diet = diet

    def step2_limits(self) -> None:
        self.say("\n== Step 2/4: Limitations ==")
        tiers = self.engine.vocab()["tiers"]
        by_symbol = {d["symbol"]: t for t, d in tiers.items()}
        labels = {d["symbol"]: (f"up to {d['max_price']:,} ARS" if d["max_price"] < 100000
                                else "any price") for d in tiers.values()}
        self.s.budget = by_symbol[self._choice("Budget?", labels)]
        self.s.location = self._choice(
            "How far will you walk?",
            {"short": "short (< 500 m)", "medium": "medium (< 1,000 m)",
             "long": "long (any distance)"})
        self.s.seating = self._choice(
            "Seating?", {"seat": "I want a table", "grab": "Grab and go is fine"})
        self.s.hour = self._hour()

    def step3_personality(self) -> list[dict]:
        self.say("\n== Step 3/4: Which empanada are you? ==")
        for qid, text, options in QUIZ:
            self.s.answers[qid] = self._choice(f"\n{text}", options)
        self.s.traits = [self.engine.trait_for_answer(q, a)
                         for q, a in self.s.answers.items()]
        ranked = self.engine.rank_flavors(self.s.traits, diet=self.s.diet)
        self.say("\nYour flavor ranking:")
        for r in ranked:
            self.say(f"  {r['score']}  {r['name']}")
        return ranked

    def step4_places(self) -> list[dict]:
        self.say("\n== Step 4/4: Where to go ==")
        s = self.s
        places = self.engine.get_recommendations(
            s.diet, s.budget, s.location, s.hour, s.traits, seating=s.seating)
        if not places:
            self.say("No place matches all your limits. Try a higher budget, "
                     "a longer walk, grab-and-go, or a different hour.")
            return places
        for i, p in enumerate(places, 1):
            flavors = ", ".join(f["name"] for f in p["top_flavors"])
            seats = "seating" if p["has_seats"] else "counter only"
            self.say(f"{i}. {p['name']}  ({p['price_ars']:,} ARS, "
                     f"{p['distance_m']} m, {seats})")
            self.say(f"   Try: {flavors}   [match {p['score']}/3]")
            if "halal_unverified" in p["notes"]:
                self.say("   Note: the place might not be halal, "
                         "consider checking before going")
        return places

    def run(self) -> list[dict]:
        self.say("Empanada finder, San Telmo, Buenos Aires")
        self.step1_diet()
        self.step2_limits()
        self.step3_personality()
        return self.step4_places()


def main() -> None:
    App(EmpanadaEngine()).run()


if __name__ == "__main__":
    main()
