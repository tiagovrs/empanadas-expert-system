# How the empanada finder works

This program recommends empanada places in San Telmo, Buenos Aires. It asks about your diet, your limits and your personality. Then it ranks places and flavors for you.

Python talks to the user. Prolog does the reasoning. The two never share state.

## Files

| File | Job |
|---|---|
| `KB.pl` | Static facts: places, hours, prices, diets, flavors, traits. No rules. |
| `engine.pl` | Rules that filter and rank. Reads `KB.pl`. Changes nothing. |
| `prolog_client.py` | Loads both Prolog files once. Offers plain Python functions. |
| `app.py` | The console interface. Runs the four steps. Keeps the user's answers. |
| `tests.pl` | Tests for the engine. Run with SWI-Prolog alone. |
| `test_bridge.py` | Tests for the Python-to-Prolog bridge. |

## The one rule

Python owns all state. Prolog only answers questions.

- Python collects the answers and holds them in a `Session`.
- Python sends every answer to Prolog as an argument.
- Prolog returns a result. It stores nothing between calls.
- `engine.pl` must not use `read`, `write`, `assert`, `retract` or cuts (`!`). A test in `tests.pl` checks this.
- `KB.pl` must contain facts only. A test checks this too.

## How a session runs

`app.py` runs four steps.

1. **Diet.** Are you vegetarian? If not, do you need halal food? If not, do you eat pork? Then: can you eat dairy? The halal and pork questions are skipped when they cannot change the answer.
2. **Limits.** Four questions, each answered by typing a number: budget (`$`, `$$`, `$$$`), walking distance (short, medium, long), seating (sit or grab and go), and time of day (morning, afternoon, night).
3. **Personality.** Three quiz questions, answered by typing 1, 2, 3 or 4. Each answer becomes a trait, such as `familiar` or `bold`. Python calls `rank_flavors` and shows the flavor ranking.
4. **Places.** Python combines everything and calls `get_recommendations`. It prints the ranked places.

Only the diet questions use `y` or `n`. Every other question shows a numbered list. The user types a number, and the app asks again if the number is not on the list.

**Time of day becomes an hour.** The engine works with an hour from 0 to 23, so `app.py` turns each time of day into one hour: morning is 9, afternoon is 15 and night is 20. Each hour sits inside its stopgap window and outside the 17:00 overlap. The table is `TIME_CHOICES` in `app.py`.

## `KB.pl`: the facts

Each fact has one job. The comments in the file give the details.

| Fact | Meaning |
|---|---|
| `place(Id, Name, Price, Dist, Seats, Hours, Flavors)` | One record per venue. `Hours` is a list of `From-To` windows. `Flavors` is the menu. |
| `price_tier(Tier, MaxARS, Symbol)` | Budget ceilings: `tier_1` is 1,200, `tier_2` is 1,600, `tier_3` is any price. |
| `walk_limit(Category, MaxMeters)` | `short` is under 500 m, `medium` is under 1,000 m, `long` is any distance. |
| `seating_option(Option)` | `seat` or `grab`. |
| `diet(Diet)` | `vegetarian`, `halal`, `no_pork`, `no_dairy`. |
| `diet_only(Diet, Flavors)` | With this diet, only these flavors are allowed. |
| `diet_excludes(Diet, Flavors)` | With this diet, these flavors are removed. |
| `diet_supersedes(Winner, Ignored)` | When `Winner` is active, `Ignored` is not applied. |
| `meat_flavor(Flavor)` | Flavors that trigger the halal note. |
| `flavor(Flavor, DisplayName)` | The name shown to the user. |
| `flavor_traits(Flavor, Traits)` | Which personality traits a flavor expresses. |
| `trait(Trait)` | The list of valid traits. |
| `answer_trait(Question, Option, Trait)` | Which trait a quiz answer expresses. |

Hours are open on the left and closed on the right. A window `17-24` includes 17:00 and excludes 24:00. The windows `12-18` and `17-24` overlap at 17:00 on purpose.

The engine finds the known flavors by reading the menus. A flavor that no place serves does not exist for the engine.

## `engine.pl`: the rules

The engine works in three stages.

**Stage 1: hard filters.** A place that fails any filter is removed.

- **Diet.** `allowed_flavors/2` keeps the flavors that every active diet permits. A place with no allowed flavor is removed.
- **Budget.** The price must be at or below the tier ceiling. A higher tier also admits cheaper places.
- **Distance.** The distance must be at or below the walking ceiling. A longer walk also admits closer places.
- **Seating.** `seat` needs a place with seats. `grab` accepts any place.
- **Hour.** The hour must fall inside one of the place's windows.

**Stage 2: soft scoring.** Scoring never removes a place.

- **Flavor affinity.** The affinity of a flavor is the number of your traits that it expresses. Each trait counts once.
- **Place score.** The score of a place is the highest affinity among the allowed flavors it serves. The size of the menu does not raise the score.
- **Top flavors.** These are the allowed flavors that reach the place score.

**Stage 3: sorting.** Prolog sorts the result with `keysort/2`.

- Places: by score (highest first), then by distance (closest first), then by id.
- Flavors: by affinity (highest first), then alphabetically.

### Public predicates

| Predicate | Returns |
|---|---|
| `rank_flavors(+Diet, +Traits, -Ranked)` | `[flavor_score(Flavor, Score), ...]` |
| `get_recommendations(+Diet, +Budget, +Location, +Hour, +Traits, -Matches)` | The same as the seven-argument version, with seating set to `grab`. |
| `get_recommendations(+Diet, +Budget, +Location, +Seating, +Hour, +Traits, -Matches)` | `[match(Place, Score, TopFlavors, Notes), ...]` |
| `allowed_flavors(+Diet, -Flavors)` | The flavors the diet allows. |
| `flavor_affinity(+Traits, +Flavor, -Affinity)` | A number. |
| `place_passes_filters(+Budget, +Location, +Seating, +Hour, ?Id, -Place)` | Places that pass the venue filters. |
| `place_score(+Allowed, +Traits, +Id, -Score, -Top)` | Fails if the place serves no allowed flavor. |
| `open_at(+Id, +Hour)` | True if the place is open at that hour. |

In a `match`, `Place` is `place(Id, Name, PriceARS, DistanceM, HasSeats)`. `Notes` is `[halal_unverified]` or `[]`.

If an input is invalid, the engine raises a `domain_error` or `type_error`. If nothing matches, it returns `[]`.

### Diet rules

- **Vegetarian** allows only `humita`, `queso_y_cebolla` and `verdura`.
- **Halal** and **no pork** both remove `panceta_y_ciruela` and `jamon_y_queso`.
- **No dairy** allows only `carne_suave` and `pollo`.
- Active diets combine. Halal plus no dairy allows `carne_suave` and `pollo`.
- **Vegetarian wins over the others.** A vegetarian who cannot eat dairy still gets `queso_y_cebolla`. This keeps your original behavior. See "Known limits" to change it.
- **Halal note.** If halal is active and the top flavors include a meat flavor, the place gets the note `halal_unverified`. The app prints: "the place might not be halal, consider checking before going".

## `prolog_client.py`: the bridge

`EmpanadaEngine` loads `KB.pl` and `engine.pl` once. It offers three calls:

```python
engine.rank_flavors(traits, diet=())
engine.get_recommendations(diet, budget, location, hour, traits, seating="grab")
engine.trait_for_answer("q1", "a")   # -> "familiar"
```

It also offers `engine.vocab()`, which returns the valid diets, budgets, traits and flavors read from `KB.pl`.

**Validation.** Python checks every input against `vocab()` before it builds a query. A bad value raises `ValueError`. Only words from `KB.pl` reach the query string, so a typed value cannot inject Prolog code.

**Input format.** Python sends atoms, integers and lists of atoms. For example: `[vegetarian]`, `tier_2`, `19`, `[familiar,bold]`.

**Output format.** Python gets plain dictionaries back. A match looks like this:

```python
{"id": "mr_cook", "name": "Mr.Cook", "price_ars": 1200, "distance_m": 400,
 "has_seats": False, "score": 2,
 "top_flavors": [{"flavor": "pollo", "name": "Pollo"}], "notes": []}
```

**Why the query uses `nth1/3`.** PySWIP 0.3.3 turns a compound term inside a list into a display string. Names with commas or brackets would then break any parser. So Prolog returns one sorted list, and the Python query walks it with `nth1/3`. Each solution gives plain atoms, numbers and lists. If you change the shape of `match/4`, change that query in `get_recommendations` to match.

## Tests

Run the commands from the `empanadas/` folder.

```bash
swipl -g run_tests -t halt tests.pl      # engine only, no Python
python -m pytest test_bridge.py -q       # Python to Prolog and back
```

`tests.pl` covers diets, flavor ranking, each hard filter, sort order, the halal note, input errors and the purity rules. `test_bridge.py` covers the types PySWIP returns, accented names, invalid input, repeated calls, and scripted runs of the app. The scripted runs check the numbered menus, the time-of-day mapping and the retry on a bad number.

## How to change things

| I want to... | Do this |
|---|---|
| Add or edit a place | Edit its `place/7` record in `KB.pl`. |
| Use real opening hours | Replace the `Hours` list in each `place/7` record. |
| Add a flavor | Add it to `flavor/2` and `flavor_traits/2`. Add it to at least one menu. Add it to `meat_flavor/1` if it has meat. Check the `diet_only` and `diet_excludes` lists. |
| Add a trait | Add it to `trait/1`. Add it to the `flavor_traits/2` lists that should have it. Link it to a quiz answer in `answer_trait/3`. |
| Add or change a quiz question | Edit `answer_trait/3` in `KB.pl` and the `QUIZ` list in `app.py`. The question and option keys (`q1`, `a`, `b`...) must match in both files. The user sees the options as 1, 2, 3, 4 in the order you list them. |
| Change the wording or order of a menu question | Edit `WALK_CHOICES`, `SEATING_CHOICES` or `TIME_CHOICES` in `app.py`. Budget labels come from the symbols in `price_tier/3`. |
| Change what "morning", "afternoon" or "night" means | Edit the hour in `TIME_CHOICES` in `app.py`. If you use real opening hours, check that each hour still gives the result you want. |
| Add a diet | Add it to `diet/1`. Add a `diet_only/2` or `diet_excludes/2` fact. Add a question in `step1_diet` in `app.py`. |
| Change budget or walking limits | Edit `price_tier/3` or `walk_limit/2`. |
| Change how places are scored | Edit `place_score/5` in `engine.pl`. Update the tests. |
| Change the sort order | Edit the `k(...)` key in `get_recommendations/7`. Update the tests. |

After you change a `.pl` file, restart the Python process. The bridge loads the files once.

## Known limits

- **Quiz wording is a placeholder.** The option text in `app.py` was written from each answer's trait. Replace it with your original wording.
- **Trait names are labels.** I chose them from the flavor descriptions in your README. Rename them if you want.
- **Opening hours are stopgaps.** They come from the old morning, afternoon and night slots.
- **Time of day is one hour.** Morning, afternoon and night stand for 9, 15 and 20. A place that opens at 10:00 would still count as open in the morning.
- **Vegetarian wins over no dairy.** To make dairy apply to vegetarians, delete `diet_supersedes(vegetarian, no_dairy)` in `KB.pl`. Then check that `humita`, `verdura` and `queso_y_cebolla` suit a dairy-free diet. Update the test `vegetarian_supersedes_dairy`.
- **No vegan options.** No place in the knowledge base offers them.
- **Halal is not verified.** The system only warns. It does not know which places are halal.
- **One engine per process.** PySWIP shares one Prolog instance across the whole Python process.
