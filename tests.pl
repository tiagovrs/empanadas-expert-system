:- use_module(library(plunit)).
:- use_module(library(readutil)).
:- use_module(library(apply)).
:- use_module(engine).
:- use_module(kb).

% Run:  swipl -g run_tests -t halt tests.pl

ids(Matches, Ids) :- findall(Id, member(match(place(Id,_,_,_,_),_,_,_), Matches), Ids).

:- begin_tests(diet).

test(vegetarian_whitelist) :-
    allowed_flavors([vegetarian], F),
    assertion(F == [humita, queso_y_cebolla, verdura]).

test(no_dairy_whitelist) :-
    allowed_flavors([no_dairy], F),
    assertion(F == [carne_suave, pollo]).

test(halal_drops_pork) :-
    allowed_flavors([halal], F),
    assertion(\+ memberchk(panceta_y_ciruela, F)),
    assertion(\+ memberchk(jamon_y_queso, F)),
    assertion(memberchk(roquefort, F)).

test(no_pork_same_as_halal_for_flavors) :-
    allowed_flavors([no_pork], A),
    allowed_flavors([halal], B),
    assertion(A == B).

test(no_restrictions_returns_all_nine) :-
    allowed_flavors([], F),
    length(F, 9).

test(halal_and_no_dairy_combine) :-
    allowed_flavors([halal, no_dairy], F),
    assertion(F == [carne_suave, pollo]).

% Documents the kept original behavior; see kb:diet_supersedes/2.
test(vegetarian_supersedes_dairy) :-
    allowed_flavors([vegetarian, no_dairy], F),
    assertion(F == [humita, queso_y_cebolla, verdura]).

test(unknown_diet_throws, [throws(error(domain_error(diet, vegan), _))]) :-
    allowed_flavors([vegan], _).

:- end_tests(diet).

:- begin_tests(flavor_ranking).

test(affinity_counts_distinct_traits) :-
    flavor_affinity([familiar, practical, cautious, familiar], pollo, A),
    assertion(A == 3).

test(old_q1a_q2a_q3d_gives_pollo_three) :-
    rank_flavors([], [familiar, practical, cautious], [flavor_score(pollo, 3)|_]).

test(sorted_descending_ties_alphabetical) :-
    rank_flavors([], [bold], R),
    assertion(R = [flavor_score(queso_y_cebolla,1), flavor_score(roquefort,1)|_]),
    pairs_scores(R, Scores),
    msort(Scores, Asc), reverse(Asc, Scores).

test(respects_diet) :-
    rank_flavors([vegetarian], [familiar, cautious], R),
    findall(F, member(flavor_score(F,_), R), Fs),
    assertion(Fs == [humita, queso_y_cebolla, verdura]).

test(no_traits_all_zero) :-
    rank_flavors([], [], R),
    assertion(forall(member(flavor_score(_,S), R), S == 0)).

test(unknown_trait_throws, [throws(error(domain_error(trait, spicy_lover), _))]) :-
    rank_flavors([], [spicy_lover], _).

pairs_scores(R, S) :- findall(X, member(flavor_score(_,X), R), S).

:- end_tests(flavor_ranking).

:- begin_tests(hard_filters).

test(budget_tier_1) :-
    get_recommendations([], tier_1, long, 15, [], M),
    ids(M, Ids), msort(Ids, S),
    assertion(S == [central, mr_cook]).

test(budget_tier_2_includes_tier_1) :-
    get_recommendations([], tier_2, long, 15, [], M),
    ids(M, Ids), msort(Ids, S),
    assertion(S == [big_pizza, central, mr_cook, tienda_empanadas]).

test(walk_short) :-
    get_recommendations([], tier_3, short, 15, [], M),
    ids(M, Ids), msort(Ids, S),
    assertion(S == [mr_cook, rincon_norteno]).

test(walk_medium_includes_short) :-
    get_recommendations([], tier_3, medium, 15, [], M),
    ids(M, Ids),
    assertion(memberchk(mr_cook, Ids)),
    assertion(memberchk(central, Ids)),
    assertion(\+ memberchk(el_hornero, Ids)).

test(seat_requires_seats) :-
    get_recommendations([], tier_3, long, seat, 15, [], M),
    ids(M, Ids), msort(Ids, S),
    assertion(S == [big_pizza, el_hornero, tienda_empanadas]).

test(grab_accepts_all) :-
    get_recommendations([], tier_3, long, grab, 15, [], M),
    length(M, 6).

test(morning_hours) :-
    get_recommendations([], tier_3, long, 8, [], M),
    ids(M, Ids), msort(Ids, S),
    assertion(S == [central, el_hornero, mr_cook, tienda_empanadas]).

test(hour_17_in_both_afternoon_and_night) :-
    assertion(open_at(rincon_norteno, 17)),
    assertion(open_at(big_pizza, 17)).

test(boundaries) :-
    assertion(\+ open_at(mr_cook, 5)),
    assertion(open_at(mr_cook, 6)),
    assertion(open_at(mr_cook, 23)),
    assertion(\+ open_at(rincon_norteno, 11)).

test(closed_overnight_returns_empty) :-
    get_recommendations([], tier_3, long, 3, [], M),
    assertion(M == []).

test(diet_can_empty_result_set) :-
    % Nothing is open at 03:00, whatever the diet.
    get_recommendations([vegetarian], tier_1, short, 3, [], M),
    assertion(M == []).

test(bad_budget_throws, [throws(error(domain_error(budget, tier_9), _))]) :-
    get_recommendations([], tier_9, long, 15, [], _).

test(bad_hour_throws, [throws(error(type_error(_,_), _))]) :-
    get_recommendations([], tier_1, long, 25, [], _).

:- end_tests(hard_filters).

:- begin_tests(scoring_and_sorting).

test(place_score_is_best_affinity_not_sum) :-
    allowed_flavors([], A),
    place_score(A, [familiar], mr_cook, Score, Top),
    assertion(Score == 1),
    assertion(Top == [jamon_y_queso, carne_suave, pollo]).

test(place_without_allowed_flavor_fails) :-
    \+ place_score([panceta_y_ciruela], [], el_hornero, _, _).

test(sorted_by_score_then_distance) :-
    % Only rincon_norteno serves panceta (playful+inventive+confident = 3).
    get_recommendations([], tier_3, long, 19, [playful, inventive, confident], M),
    M = [match(place(First,_,_,_,_), S1, Top, _) | Rest],
    assertion(First == rincon_norteno),
    assertion(S1 == 3),
    assertion(Top == [panceta_y_ciruela]),
    forall(member(match(_, S, _, _), Rest), S =< S1).

test(ties_broken_by_distance) :-
    get_recommendations([], tier_3, long, 19, [], M),
    ids(M, Ids),
    assertion(Ids == [rincon_norteno, mr_cook, big_pizza, tienda_empanadas, central, el_hornero]).

test(halal_note_on_meat) :-
    get_recommendations([halal], tier_3, long, 19, [familiar, practical], M),
    forall(member(match(_, _, _, Notes), M), Notes == [halal_unverified]).

test(no_halal_note_for_vegetarian) :-
    get_recommendations([vegetarian, halal], tier_3, long, 19, [], M),
    assertion(M \== []),
    forall(member(match(_, _, _, Notes), M), Notes == []).

test(no_halal_note_without_halal) :-
    get_recommendations([], tier_3, long, 19, [familiar], M),
    forall(member(match(_, _, _, Notes), M), Notes == []).

test(deterministic, [true(N == 1)]) :-
    aggregate_all(count, get_recommendations([], tier_3, long, 19, [bold], _), N).

:- end_tests(scoring_and_sorting).

% ------------------------------------------------------------------
% Boundary rules, checked against the source itself
% ------------------------------------------------------------------

:- begin_tests(purity).

forbidden(read/1).     forbidden(read/2).
forbidden(write/1).    forbidden(write/2).
forbidden(print/1).    forbidden(format/1).    forbidden(format/2).
forbidden(assert/1).   forbidden(asserta/1).   forbidden(assertz/1).
forbidden(retract/1).  forbidden(retractall/1).
forbidden(nb_setval/2). forbidden(b_setval/2).
forbidden(!/0).

source_terms(Module, Terms) :-
    module_property(Module, file(File)),
    read_file_to_terms(File, Terms, []).

test(engine_has_no_io_state_or_cuts) :-
    source_terms(engine, Terms),
    findall(N/A,
            ( member(T, Terms), T = (_ :- Body),
              sub_term(S, Body), callable(S), \+ var(S),
              functor(S, N, A), forbidden(N/A) ),
            Bad),
    assertion(Bad == []).

test(kb_is_facts_only) :-
    findall(N/A,
            ( current_predicate(kb:N/A),
              functor(H, N, A),
              \+ predicate_property(kb:H, imported_from(_)),
              clause(kb:H, Body), Body \== true ),
            Rules),
    assertion(Rules == []).

test(kb_has_no_dynamic_predicates) :-
    findall(N/A,
            ( current_predicate(kb:N/A), functor(H, N, A),
              predicate_property(kb:H, dynamic) ),
            Dyn),
    assertion(Dyn == []).

:- end_tests(purity).