:- encoding(utf8).
:- module(kb, [
    place/7,
    price_tier/3, walk_limit/2, seating_option/1,
    diet/1, diet_only/2, diet_excludes/2, diet_supersedes/2, meat_flavor/1,
    flavor/2, flavor_traits/2, trait/1, answer_trait/3
]).

/** <module> Static knowledge base for the San Telmo empanada expert system

Facts only: no rules, no cuts, no I/O, no dynamic state.
All reasoning lives in engine.pl.
*/

% ------------------------------------------------------------------
% Places
% ------------------------------------------------------------------

%!  place(?Id:atom, ?Name:atom, ?PriceARS:integer, ?DistanceM:integer,
%!        ?HasSeats:atom, ?Hours:list, ?Flavors:list(atom))
%
%   One self-contained record per venue.
%     DistanceM  walking distance from the team's fixed starting point.
%     HasSeats   yes or no.
%     Hours      list of From-To windows (24h clock); open when
%                From =< Hour < To. Stopgap windows derived from the old
%                time slots: morning 6-12, afternoon 12-18, night 17-24.
%                Replace with real opening hours when available.
%     Flavors    the venue's menu. The flavors the system knows about are
%                whatever appears in these lists.
place(rincon_norteno, 'Rincón Norteño San Telmo', 2500, 100, no,
      [12-18, 17-24],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort,
       panceta_y_ciruela, cheeseburger, verdura]).

place(mr_cook, 'Mr.Cook', 1200, 400, no,
      [6-12, 12-18, 17-24],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort,
       cheeseburger, verdura]).

place(big_pizza, 'BIG PIZZA SAN TELMO 2', 1600, 650, yes,
      [12-18, 17-24],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort,
       cheeseburger, verdura]).

place(tienda_empanadas, 'Tienda de Empanadas', 1600, 750, yes,
      [6-12, 12-18, 17-24],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort,
       cheeseburger, verdura]).

place(central, 'Central de empanadas y pizzas', 1100, 850, no,
      [6-12, 12-18, 17-24],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort,
       cheeseburger, verdura]).

place(el_hornero, 'EL Hornero de San Telmo', 4200, 1200, yes,
      [6-12, 12-18, 17-24],
      [jamon_y_queso, carne_suave, pollo, humita, queso_y_cebolla, roquefort,
       verdura]).

% ------------------------------------------------------------------
% Limits: budget, distance, seating
% ------------------------------------------------------------------

%!  price_tier(?Tier:atom, ?MaxPriceARS:integer, ?Symbol:atom)
%   Tiers are ceilings: a higher tier also admits cheaper places.
price_tier(tier_1,   1200, '$').
price_tier(tier_2,   1600, '$$').
price_tier(tier_3, 999999, '$$$').

%!  walk_limit(?Category:atom, ?MaxMeters:integer)
%   short < 500 m, medium 500-999 m, long >= 1000 m. Ceilings as well.
walk_limit(short,    499).
walk_limit(medium,   999).
walk_limit(long,  999999).

%!  seating_option(?Option:atom)
%   seat requires HasSeats = yes. grab accepts any place.
seating_option(seat).
seating_option(grab).

% -----------------------------https://gemini.google.com/u/2/app/109b1f016994f9f4?pageId=none-------------------------------------
% Dietary options
% ------------------------------------------------------------------

%!  diet(?Diet:atom)
diet(vegetarian).
diet(halal).
diet(no_pork).
diet(no_dairy).

%!  diet_only(?Diet:atom, ?Flavors:list(atom))
%   When Diet is active, ONLY these flavors are allowed.
diet_only(vegetarian, [humita, queso_y_cebolla, verdura]).
diet_only(no_dairy,   [carne_suave, pollo]).

%!  diet_excludes(?Diet:atom, ?Flavors:list(atom))
%   When Diet is active, these flavors are removed.
diet_excludes(halal,   [panceta_y_ciruela, jamon_y_queso]).
diet_excludes(no_pork, [panceta_y_ciruela, jamon_y_queso]).

%!  diet_supersedes(?Winner:atom, ?Ignored:atom)
%   When Winner is active, Ignored is not applied. This keeps the original
%   behavior: a vegetarian skips the halal, pork and dairy rules.
%   To make dairy apply to vegetarians too, delete the no_dairy line.
diet_supersedes(vegetarian, halal).
diet_supersedes(vegetarian, no_pork).
diet_supersedes(vegetarian, no_dairy).

%!  meat_flavor(?Flavor:atom)
%   Used for the "halal not verified" note.
meat_flavor(carne_suave).
meat_flavor(pollo).
meat_flavor(panceta_y_ciruela).
meat_flavor(jamon_y_queso).
meat_flavor(cheeseburger).

% ------------------------------------------------------------------
% Flavors and personality
% ------------------------------------------------------------------

%!  flavor(?Flavor:atom, ?DisplayName:atom)
flavor(jamon_y_queso,      'Jamón y queso').
flavor(carne_suave,        'Carne suave').
flavor(pollo,              'Pollo').
flavor(humita,             'Humita').
flavor(queso_y_cebolla,    'Queso y cebolla').
flavor(roquefort,          'Roquefort').
flavor(panceta_y_ciruela,  'Panceta, queso y ciruelas').
flavor(cheeseburger,       'Cheeseburger').
flavor(verdura,            'Verdura').

%!  trait(?Trait:atom)
trait(familiar).
trait(bold).
trait(playful).
trait(practical).
trait(thoughtful).
trait(decisive).
trait(inventive).
trait(easygoing).
trait(reserved).
trait(confident).
trait(cautious).

%!  flavor_traits(?Flavor:atom, ?Traits:list(atom))
%   Personality-to-flavor affinity. Equivalent to the old
%   answer_flavors/3 table: each old answer is now one named trait.
flavor_traits(jamon_y_queso,     [familiar, cautious]).
flavor_traits(carne_suave,       [familiar, practical, easygoing]).
flavor_traits(pollo,             [familiar, practical, cautious]).
flavor_traits(humita,            [thoughtful, reserved]).
flavor_traits(queso_y_cebolla,   [bold, decisive, confident]).
flavor_traits(roquefort,         [bold, decisive, confident]).
flavor_traits(panceta_y_ciruela, [playful, inventive, confident]).
flavor_traits(cheeseburger,      [playful, inventive, easygoing]).
flavor_traits(verdura,           [thoughtful]).

%!  answer_trait(?Question:atom, ?Answer:atom, ?Trait:atom)
%   Which trait a quiz answer expresses. Python uses this to turn answers
%   into the trait list it sends to the engine.
answer_trait(q1, a, familiar).
answer_trait(q1, b, bold).
answer_trait(q1, c, playful).
answer_trait(q2, a, practical).
answer_trait(q2, b, thoughtful).
answer_trait(q2, c, decisive).
answer_trait(q2, d, inventive).
answer_trait(q3, a, easygoing).
answer_trait(q3, b, reserved).
answer_trait(q3, c, confident).
answer_trait(q3, d, cautious).
