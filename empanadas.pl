:- dynamic known/2.

% ==========================================
% 1. PLACES & ACTIVE FILTERS
% ==========================================

% place(Id, Name, PriceARS, DistanceMeters, HasSeats, TimeSlots, FlavorsList)
place(rincon_norteno, "Rincón Norteño San Telmo", 2500, 100, no, [afternoon, night],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort, panceta_y_ciruela, cheeseburger, verdura]).

place(mr_cook, "Mr.Cook", 1200, 400, no, [morning, afternoon, night],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort, cheeseburger, verdura]).

place(big_pizza, "BIG PIZZA SAN TELMO 2", 1600, 650, yes, [afternoon, night],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort, cheeseburger, verdura]).

place(tienda_empanadas, "Tienda de Empanadas", 1600, 750, yes, [morning, afternoon, night],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort, cheeseburger, verdura]).

place(central, "Central de empanadas y pizzas", 1100, 850, no, [morning, afternoon, night],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort, cheeseburger, verdura]).

place(el_hornero, "EL Hornero de San Telmo", 4200, 1200, yes, [morning, afternoon, night],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort, verdura]).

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

% --- Combined Candidate Place Rule ---
candidate_place(Id, Name, PriceARS, DistanceMeters, HasSeats) :-
    place(Id, Name, PriceARS, DistanceMeters, HasSeats, TimeSlots, _),
    matches_budget(PriceARS),
    matches_distance(DistanceMeters),
    matches_seating(HasSeats),
    matches_time(TimeSlots).


% ==========================================
% 2. FLAVORS, PERSONALITY QUESTIONS & SCORING
% ==========================================

% True if PlaceId includes Flavor in its FlavorsList
place_serves_flavor(PlaceId, Flavor) :-
    place(PlaceId, _, _, _, _, _, FlavorsList),
    member(Flavor, FlavorsList).

% Candidate places that serve one of the user's top-scoring personality flavors
recommended_place_for_top_flavor(Id, Name, PriceARS, DistanceMeters, HasSeats, Flavor, DisplayName, Score) :-
    candidate_place(Id, Name, PriceARS, DistanceMeters, HasSeats),
    top_flavor(Flavor, DisplayName, Score, _),
    place_serves_flavor(Id, Flavor).

% --- Flavor Classification Helpers ---
vegetarian_flavor(humita).
vegetarian_flavor(queso_y_cebolla).
vegetarian_flavor(verdura).

dairy_free_meat_flavor(carne_suave).
dairy_free_meat_flavor(pollo).

pork_or_panceta_flavor(panceta_y_ciruela).
pork_or_panceta_flavor(jamon_y_queso).

meat_flavor(carne_suave).
meat_flavor(pollo).
meat_flavor(panceta_y_ciruela).
meat_flavor(jamon_y_queso).
meat_flavor(cheeseburger).

% --- Base Flavor Eligibility ---
% 1. If vegetarian = yes: only humita, queso_y_cebolla, verdura
eligible_flavor(Flavor) :-
    known(vegetarian, yes),
    !,
    vegetarian_flavor(Flavor).

% 2. Otherwise (not vegetarian), start from all known flavors
eligible_flavor(Flavor) :-
    known(vegetarian, no),
    flavor(Flavor, _, _),
    \+ forbidden_by_halal(Flavor),
    \+ forbidden_by_pork(Flavor),
    allowed_by_dairy(Flavor).

forbidden_by_halal(Flavor) :-
    known(eats_halal, yes),
    pork_or_panceta_flavor(Flavor).

forbidden_by_pork(Flavor) :-
    known(eats_pork, no),
    pork_or_panceta_flavor(Flavor).

% If user cannot eat dairy (no), only allow carne_suave or pollo
allowed_by_dairy(Flavor) :-
    known(can_eat_dairy, no),
    !,
    dairy_free_meat_flavor(Flavor).

allowed_by_dairy(_Flavor) :-
    known(can_eat_dairy, yes).

% --- Place & Flavor Matching on place/7 ---
place_offers_eligible_flavor(PlaceId, Flavor) :-
    place(PlaceId, _, _, _, _, _, FlavorsList),
    member(Flavor, FlavorsList),
    eligible_flavor(Flavor).

% Candidate place filtered by existing rules + at least one eligible flavor
recommended_place(Id, Name, PriceARS, DistanceMeters, HasSeats, Flavor) :-
    candidate_place(Id, Name, PriceARS, DistanceMeters, HasSeats),
    place_offers_eligible_flavor(Id, Flavor).

% --- Halal Verification Note for Meat Options ---
halal_meat_warning(Flavor, "the place might not be halal, consider checking before going") :-
    known(vegetarian, no),
    known(eats_halal, yes),
    meat_flavor(Flavor).

% answer_flavors(QuestionId, AnswerOption, FlavorsList)
% Q1: How do you react to unfamiliar experiences?
answer_flavors(q1, a, [jamon_y_queso, pollo, carne_suave]).
answer_flavors(q1, b, [queso_y_cebolla, roquefort]).
answer_flavors(q1, c, [panceta_y_ciruela, cheeseburger]).

% Q2: How would you describe the way you make decisions?
answer_flavors(q2, a, [pollo, carne_suave]).
answer_flavors(q2, b, [humita, verdura]).
answer_flavors(q2, c, [roquefort, queso_y_cebolla]).
answer_flavors(q2, d, [panceta_y_ciruela, cheeseburger]).

% Q3: You're at a party where you don't know anyone. What do you do?
answer_flavors(q3, a, [carne_suave, cheeseburger]).
answer_flavors(q3, b, [humita]).
answer_flavors(q3, c, [queso_y_cebolla, roquefort, panceta_y_ciruela]).
answer_flavors(q3, d, [jamon_y_queso, pollo]).

% Points earned by Flavor from a single answered question
point_from_question(Flavor, 1) :-
    known(QuestionId, Answer),
    answer_flavors(QuestionId, Answer, Flavors),
    member(Flavor, Flavors).

% Total points (0..3) for a given Flavor
flavor_score(Flavor, Score) :-
    flavor(Flavor, _, _),
    findall(1, point_from_question(Flavor, 1), Points),
    sum_list(Points, Score).

% All flavors paired with their scores, sorted highest first
ranked_flavors(Sorted) :-
    findall(Score-Flavor, flavor_score(Flavor, Score), Pairs),
    keysort(Pairs, Asc),
    reverse(Asc, Sorted).

% Top-scoring flavor(s): backtracks over all flavors tied at MaxScore
top_flavor(Flavor, DisplayName, Score, Traits) :-
    ranked_flavors([MaxScore-_ | _]),
    flavor(Flavor, DisplayName, Traits),
    flavor_score(Flavor, MaxScore),
    Score = MaxScore.

% Convenience predicate returning a list of all tied top flavors:
% top_flavors_list(TopList) where each item is top(Flavor, DisplayName, Score, Traits)
top_flavors_list(TopList) :-
    findall(
        top(Flavor, DisplayName, Score, Traits),
        top_flavor(Flavor, DisplayName, Score, Traits),
        TopList
    ).