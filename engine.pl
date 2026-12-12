:- module(engine, [
    allowed_flavors/2,
    flavor_affinity/3,
    rank_flavors/3,
    open_at/2,
    place_passes_filters/6,
    place_score/5,
    get_recommendations/6,
    get_recommendations/7
]).
:- use_module(KB).
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(pairs)).
:- use_module(library(error)).

/** <module> Stateless inference engine for the San Telmo empanada system

Pure functions of their arguments plus the static facts in kb.pl.
No assert/retract, no read/write, no cuts. Python owns all state.

Pipeline:
  1. Hard filters (all-or-nothing): diet -> allowed flavors, budget,
     distance, seating, opening hour.
  2. Soft scoring: traits -> flavor affinity -> place score.
  3. Sort in Prolog and return one list.

Input conventions: Diet and Traits are lists of atoms; Budget, Location
and Seating are atoms; Hour is an integer 0..23.
*/

% ==================================================================
% Hard filters
% ==================================================================

%!  menu_flavors(-Flavors:list(atom)) is det.
%
%   Every flavor served by at least one place, sorted and without
%   duplicates. This is the universe of flavors the engine considers.
menu_flavors(Flavors) :-
    findall(F, ( place(_, _, _, _, _, _, Menu), member(F, Menu) ), All),
    sort(All, Flavors).

%!  effective_diet(+Diet:list(atom), -Effective:list(atom)) is det.
%
%   Diet without the restrictions that another active restriction
%   supersedes (see kb:diet_supersedes/2).
effective_diet(Diet, Effective) :-
    exclude(superseded_by(Diet), Diet, Effective).

superseded_by(Diet, Ignored) :-
    member(Winner, Diet),
    diet_supersedes(Winner, Ignored).

%!  allowed_flavors(+Diet:list(atom), -Flavors:list(atom)) is det.
%
%   Hard dietary filter. Flavors on some menu that every effective
%   restriction in Diet permits. Throws a domain_error for unknown diets.
allowed_flavors(Diet, Flavors) :-
    check_diet_list(Diet),
    effective_diet(Diet, Effective),
    menu_flavors(Menu),
    include(diet_permits(Effective), Menu, Flavors).

%!  diet_permits(+Diet:list(atom), +Flavor:atom) is semidet.
diet_permits(Diet, Flavor) :-
    \+ ( member(D, Diet), diet_excludes(D, Excluded), memberchk(Flavor, Excluded) ),
    \+ ( member(D, Diet), diet_only(D, Only),         \+ memberchk(Flavor, Only) ).

%!  open_at(+PlaceId:atom, +Hour:integer) is semidet.
%
%   True if PlaceId has an opening window with From =< Hour < To.
open_at(PlaceId, Hour) :-
    place(PlaceId, _, _, _, _, Hours, _),
    open_in(Hours, Hour).

%!  open_in(+Hours:list, +Hour:integer) is semidet.
%
%   True if some From-To window in Hours has From =< Hour < To.
open_in(Hours, Hour) :-
    once(( member(From-To, Hours), Hour >= From, Hour < To )).

%!  place_passes_filters(+Budget, +Location, +Seating, +Hour, ?PlaceId, -Place) is nondet.
%
%   Hard venue filters: price tier ceiling, walking ceiling, seating, and
%   opening hour. Place = place(Id, Name, PriceARS, DistanceM, HasSeats).
place_passes_filters(Budget, Location, Seating, Hour, Id, place(Id, Name, Price, Dist, Seats)) :-
    place(Id, Name, Price, Dist, Seats, Hours, _),
    within_budget(Budget, Price),
    within_walk(Location, Dist),
    seating_ok(Seating, Seats),
    open_in(Hours, Hour).

within_budget(Tier, Price) :- price_tier(Tier, Cap, _), Price =< Cap.
within_walk(Category, Dist) :- walk_limit(Category, Max), Dist =< Max.

seating_ok(seat, yes).
seating_ok(grab, yes).
seating_ok(grab, no).

% ==================================================================
% Soft scoring
% ==================================================================

%!  flavor_affinity(+Traits:list(atom), +Flavor:atom, -Affinity:integer) is det.
%
%   Number of distinct user traits that Flavor expresses.
flavor_affinity(Traits, Flavor, Affinity) :-
    sort(Traits, Unique),
    flavor_traits(Flavor, FlavorTraits),
    findall(T, ( member(T, Unique), memberchk(T, FlavorTraits) ), Matched),
    length(Matched, Affinity).

%!  rank_flavors(+Diet:list(atom), +Traits:list(atom), -Ranked:list) is det.
%
%   Ranked = [flavor_score(Flavor, Score), ...] for the flavors Diet
%   allows, by descending Score, ties alphabetical.
rank_flavors(Diet, Traits, Ranked) :-
    check_trait_list(Traits),
    allowed_flavors(Diet, Allowed),
    findall(k(Neg, F)-flavor_score(F, Score),
            ( member(F, Allowed),
              flavor_affinity(Traits, F, Score),
              Neg is -Score ),
            Keyed),
    keysort(Keyed, Sorted),
    pairs_values(Sorted, Ranked).

%!  place_score(+Allowed:list(atom), +Traits:list(atom), +PlaceId:atom,
%!              -Score:integer, -TopFlavors:list(atom)) is semidet.
%
%   Score is the best affinity among the allowed flavors PlaceId serves
%   (menu size does not inflate it). TopFlavors are the flavors reaching
%   it. Fails if the place serves no allowed flavor (dietary hard filter).
place_score(Allowed, Traits, PlaceId, Score, TopFlavors) :-
    place(PlaceId, _, _, _, _, _, Menu),
    findall(F, ( member(F, Menu), memberchk(F, Allowed) ), Offered),
    Offered \== [],
    findall(A-F, ( member(F, Offered), flavor_affinity(Traits, F, A) ), Scored),
    pairs_keys(Scored, Affinities),
    max_list(Affinities, Score),
    findall(F, member(Score-F, Scored), TopFlavors).

% ==================================================================
% Recommendations
% ==================================================================

%!  get_recommendations(+Diet, +Budget, +Location, +Hour, +Traits, -Matches) is det.
%
%   Same as get_recommendations/7 with Seating = grab.
get_recommendations(Diet, Budget, Location, Hour, Traits, Matches) :-
    get_recommendations(Diet, Budget, Location, grab, Hour, Traits, Matches).

%!  get_recommendations(+Diet:list(atom), +Budget:atom, +Location:atom,
%!                      +Seating:atom, +Hour:integer, +Traits:list(atom),
%!                      -Matches:list) is det.
%
%   Matches = [match(Place, Score, TopFlavors, Notes), ...] where
%     Place      = place(Id, Name, PriceARS, DistanceM, HasSeats)
%     Score      = integer, best affinity among allowed flavors
%     TopFlavors = [Flavor, ...]
%     Notes      = [halal_unverified] or []
%   Sorted by Score descending, then DistanceM ascending, then Id.
%   Location is short, medium or long. Throws domain_error or type_error
%   for invalid input. Returns [] when nothing matches.
get_recommendations(Diet, Budget, Location, Seating, Hour, Traits, Matches) :-
    check_inputs(Budget, Location, Seating, Hour, Traits),
    allowed_flavors(Diet, Allowed),
    effective_diet(Diet, Effective),
    findall(k(Neg, Dist, Id)-match(Place, Score, Top, Notes),
            ( place_passes_filters(Budget, Location, Seating, Hour, Id, Place),
              place_score(Allowed, Traits, Id, Score, Top),
              Place = place(_, _, _, Dist, _),
              Neg is -Score,
              place_notes(Effective, Top, Notes) ),
            Keyed),
    keysort(Keyed, Sorted),
    pairs_values(Sorted, Matches).

%!  place_notes(+EffectiveDiet:list(atom), +TopFlavors:list(atom), -Notes:list(atom)) is det.
%
%   halal_unverified when a halal diner is pointed at a meat flavor.
place_notes(Effective, Top, Notes) :-
    (   memberchk(halal, Effective),
        member(F, Top),
        meat_flavor(F)
    ->  Notes = [halal_unverified]
    ;   Notes = []
    ).

% ==================================================================
% Input validation
% ==================================================================

check_inputs(Budget, Location, Seating, Hour, Traits) :-
    must_be(atom, Budget),
    must_be(atom, Location),
    must_be(atom, Seating),
    (   price_tier(Budget, _, _)   -> true ; domain_error(budget, Budget) ),
    (   walk_limit(Location, _)    -> true ; domain_error(location, Location) ),
    (   seating_option(Seating)    -> true ; domain_error(seating, Seating) ),
    must_be(between(0, 23), Hour),
    check_trait_list(Traits).

check_diet_list(Diet) :-
    must_be(list(atom), Diet),
    maplist(check_diet, Diet).

check_diet(D) :- ( diet(D) -> true ; domain_error(diet, D) ).

check_trait_list(Traits) :-
    must_be(list(atom), Traits),
    maplist(check_trait, Traits).

check_trait(T) :- ( trait(T) -> true ; domain_error(trait, T) ).
