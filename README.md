# Technical Overview: Empanada Place Recommendation in Prolog

This overview explains the Prolog design for filtering San Telmo empanada venues. Python and PySWIP gather user input, reset working memory, and assert `known/2` facts; Prolog evaluates the candidate rules. Dietary restriction filtering is deferred and will plug into this pipeline later.

---

## 1. Knowledge Base and Working Memory

Store venue facts as ground `place/6` clauses and declare `known/2` as dynamic so PySWIP can assert and retract user answers per session.

```prolog
:- dynamic known/2.

% place(Id, Name, PriceARS, DistanceMeters, HasSeats, TimeSlots)
place(rincon_norteno,    "Rincón Norteño San Telmo",     2500, 100,  no,  [afternoon, night]).
place(mr_cook,           "Mr.Cook",                       1200, 400,  no,  [morning, afternoon, night]).
place(big_pizza,         "BIG PIZZA SAN TELMO 2",         1600, 650,  yes, [afternoon, night]).
place(tienda_empanadas,  "Tienda de Empanadas",           1600, 750,  yes, [morning, afternoon, night]).
place(central,           "Central de empanadas y pizzas", 1100, 850,  no,  [morning, afternoon, night]).
place(el_hornero,        "EL Hornero de San Telmo",       4200, 1200, yes, [morning, afternoon, night]).
```

Key design choices:
* **Raw values in facts:** Keep exact prices in ARS and distances in meters on `place/6`, and derive tiers or walk categories in rules.
* **Single-valued askables:** Model budget, max walk, seating, and time of day as single-valued `known/2` facts so each prompt sets one binding value.
* **Deferred dietary state:** Pass `known(dietary_restrictions, List)` from Python for future rules, without blocking candidate selection now.

---

## 2. Filter Rules

Each filter reads its corresponding `known/2` fact and tests one property of the candidate place.

```prolog
% --- Budget ($ = tier_1, $$ = tier_2, $$$ = tier_3 / any price) ---
budget_cap(tier_1, 1200).
budget_cap(tier_2, 1600).
budget_cap(tier_3, 999999).

matches_budget(PriceARS) :-
    known(budget_tier, Tier),
    budget_cap(Tier, MaxPrice),
    PriceARS =< MaxPrice.

% --- Distance (short < 500m, medium 500m..999m, long >= 1000m) ---
walk_category(Meters, short)  :- Meters < 500.
walk_category(Meters, medium) :- Meters >= 500, Meters < 1000.
walk_category(Meters, long)   :- Meters >= 1000.

walk_rank(short,  1).
walk_rank(medium, 2).
walk_rank(long,   3).

matches_distance(Meters) :-
    known(max_walk, MaxWalk),
    walk_category(Meters, PlaceWalk),
    walk_rank(PlaceWalk, PlaceRank),
    walk_rank(MaxWalk, MaxRank),
    PlaceRank =< MaxRank.

% --- Seating (seat requires yes; grab accepts any place) ---
matches_seating(yes) :- known(seating, seat).
matches_seating(_)   :- known(seating, grab).

% --- Time of Day (single-valued: morning, afternoon, night) ---
matches_time(TimeSlots) :-
    known(time_of_day, Slot),
    member(Slot, TimeSlots).
```

How the thresholds work:
* **Cumulative ceilings:** Selecting `tier_2` (`$$`) allows places up to `1600` ARS (including `tier_1`). Selecting `tier_3` (`$$$`) sets the cap to `999999`, matching all listed prices. Selecting `medium` walk allows `short` and `medium` distances (`PlaceRank =< MaxRank`).
* **Asymmetric seating:** Selecting `seat` requires `HasSeats = yes`; selecting `grab` matches any venue because seated venues also serve takeout.
* **Single slot lookup:** `matches_time/1` checks `member(Slot, TimeSlots)` for the single `Slot` in `known(time_of_day, Slot)`, avoiding duplicate solutions per place.

---

## 3. Candidate Rule and PySWIP Integration

Combine the active filters in `candidate_place/5`, and add dietary checking once per-place or per-flavor dietary facts exist.

```prolog
candidate_place(Id, Name, PriceARS, DistanceMeters, HasSeats) :-
    place(Id, Name, PriceARS, DistanceMeters, HasSeats, TimeSlots),
    matches_budget(PriceARS),
    matches_distance(DistanceMeters),
    matches_seating(HasSeats),
    matches_time(TimeSlots).
```

Expected PySWIP workflow:
1. Call `retractall(known(_, _))` at the start of a session to clear prior answers.
2. Assert `known(budget_tier, ...)`, `known(max_walk, ...)`, `known(seating, ...)`, and `known(time_of_day, ...)` (plus `known(dietary_restrictions, ...)`).
3. Query `candidate_place(Id, Name, PriceARS, DistanceMeters, HasSeats)` and collect matching dictionaries in Python.