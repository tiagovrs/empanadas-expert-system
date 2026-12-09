% place(Id, Name, PriceARS, DistanceMeters, HasSeats, TimeSlots)

place(rincon_norteno, "Rincón Norteño San Telmo", 2500, 100, no, [afternoon, night]).
place(mr_cook,        "Mr.Cook",                   1200, 400, no, [morning, afternoon, night]).
place(big_pizza,      "BIG PIZZA SAN TELMO 2",     1600, 650, yes, [afternoon, night]).
place(tienda_empanadas,"Tienda de Empanadas",      1600, 750, yes, [morning, afternoon, night]).
place(central,        "Central de empanadas y pizzas", 1100, 850, no, [morning, afternoon, night]).
place(el_hornero,     "EL Hornero de San Telmo",   4200, 1200, yes, [morning, afternoon, night]).

% --- Budget ($ = tier_1, $$ = tier_2, $$$ = tier_3 / any price) ---
budget_cap(tier_1, 1200).
budget_cap(tier_2, 1600).
budget_cap(tier_3, 999999).

matches_budget(PriceARS) :-
    known(budget_tier, Tier),
    budget_cap(Tier, MaxPrice),
    PriceARS =< MaxPrice.

% --- Distance (short < 500m, medium < 1000m, long >= 1000m) ---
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

% --- Seating (seat vs grab) ---
matches_seating(yes) :- known(seating, seat).
matches_seating(_)   :- known(seating, grab).

% --- Time of Day (single-valued: morning, afternoon, night) ---
matches_time(TimeSlots) :-
    known(time_of_day, Slot),
    member(Slot, TimeSlots).

% --- Combined Candidate Rule ---
candidate_place(Id, Name, PriceARS, DistanceMeters, HasSeats) :-
    place(Id, Name, PriceARS, DistanceMeters, HasSeats, TimeSlots),
    matches_budget(PriceARS),
    matches_distance(DistanceMeters),
    matches_seating(HasSeats),
    matches_time(TimeSlots).