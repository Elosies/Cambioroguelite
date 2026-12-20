# Chapter 16 — Recipes and Cheat Sheet

Short, copy-paste "how do I add X" recipes, then a reference page. Since the effect refactoring, new charms, items, spells, cheats, bosses and stage effects are **data only** (Chapter 5). Each recipe shows the one entry you add.
The example content (Lucky Coin, Featherlight, Jester, Deep Breath, Feather, Tax Man, The Collector, Gambler) is **new**; it isn't in the project, so you can follow along.

> General GDScript/Godot reference: [`../instructions/15_reference_cheatsheet.md`](../instructions/15_reference_cheatsheet.md).

---

## Neues Item in 5 Zeilen / New item in 5 lines

Content is **data**. A charm is one entry in `scripts/content/charms.gd` (inside `DATA`); nothing else changes:

```gdscript
"lucky_coin": {"name": "Lucky Coin", "kind": "charm", "rarity": "common", "price": 5, "tags": ["economy", "tempo"],
	"desc": "+$2 per match and +1 turn in every game.",
	"effects": [{"on": "match_success", "do": "gain_gold", "value": 2, "text": "{source}: +${value}."},
				{"stat": "turn_limit", "op": "add", "value": 1}]},
```

1. Add the entry (the id must be unique across **all** content types; append at the end, see Recipe 6 for why).
2. `godot --headless --path . --script res://tests/test_content.gd` → no typos (it names the id, the effect index and the valid names).
3. `godot --headless --path . --script res://tests/test_run.gd` → nothing else broke.
4. `godot --headless --path . --script res://tests/calibrate_run.gd -- --trials=30 --compare=lucky_coin` → how strong is it?
5. Pick the price from that comparison. Shop, save game, tooltips and AI need no changes.

The complete list of stats, events, actions, conditions and so on is in **Chapter 5.7**.
*Synergies* come for free: two charms that touch the same stat stack by `priority`, `per: "tag:x"` scales with the number
of owned items with that tag, and one effect can trigger another through events (Chapter 5.7.4).

## Recipe 1 — A charm that only changes a stat

Example: *"Featherlight: +3 turns but peek at 1 fewer card."*

**`scripts/content/charms.gd`**:
```gdscript
"featherlight": {"name": "Featherlight", "kind": "charm", "rarity": "common", "price": 4, "tags": ["tempo"],
	"desc": "+3 turns, but peek 1 card fewer.",
	"effects": [{"stat": "turn_limit", "op": "add", "value": 3}, {"stat": "peeks", "op": "add", "value": -1, "min": 0}]},
```
That's all. The shop rolls `Content.shop_ids()`, so the charm appears automatically.

## Recipe 2 — A charm that needs a NEW stat or scoring rule

Example: *"Jester: Kings in your hand are worth 0."* Scoring rules are `score_card` **hooks**, which need no engine change:

```gdscript
"jester": {"name": "Jester", "kind": "charm", "rarity": "rare", "price": 7, "tags": ["score"],
	"desc": "Kings in your hand are worth 0.",
	"effects": [{"on": "score_card", "if": "card_is_king", "do": "set_value", "value": 0, "priority": 100}]},
```
(The score conditions are `ScoreRules.CARD_CONDITIONS` / `HAND_CONDITIONS`, listed in 5.7.5. A new condition needs a `match` branch in `ScoreRules` plus its name in that list.)

If you really need a **new number** that the game reads, add it in one place:
1. Read it where it matters: `Run.stat(PLAYER, "my_stat", default)` in `run.gd`, or `effects.stat(seat, "my_stat", default)` in the engine.
2. Add the name to `EffectStack.STATS` so the validator accepts it (and document it in 5.7.1).
3. Use it in content: `{"stat": "my_stat", "op": "add", "value": 1}`.
4. A test in `tests/test_effects.gd` (style of Chapter 4) with a stack built from `[{"stat": "my_stat", ...}]`.

A new **action** (something that happens on an event) goes into the matching dispatcher (`Run._run_action` or `CambioGame._act`) and
into the action list of `Triggers` (see 5.7.6), then it is usable from data.

> Rule of thumb: **game rules → engine (`CambioGame`)**, money/lives/shop → `run.gd`, everything that is only *numbers or reactions* → content data.

## Recipe 3 — A consumable item

Example: *"Deep Breath: +1 turn and peek at one of your cards."*

```gdscript
# scripts/content/items.gd
"deep_breath": {"name": "Deep Breath", "kind": "item", "rarity": "rare", "price": 5, "tags": ["tempo", "vision"],
	"desc": "Use in a game: +1 turn and peek at one of your cards.",
	"effects": [{"on": "use", "if": "has_turn_limit", "fail": "No turn limit to extend.", "do": "add_turns", "value": 1},
				{"on": "use", "do": "grant_peek", "mode": "own", "text": "Deep breath! Click one of your cards to peek."}]},
```
An `if` with a `fail` text on a `use` effect is checked **before** anything happens, so a failed use does not consume the item (see 5.7.5 for the condition names).
`kind: "instant"` items run their `purchase` effects when bought instead (the Heart is `gain_life` on `purchase`).
The USE button works for every `kind == "item"`.

## Recipe 4 — A card spell

Example: *"Feather: worth 2 less, whoever holds it."*

```gdscript
# scripts/content/spells.gd
"feather": {"name": "Feather", "rarity": "common", "price": 5, "color": Color(0.85, 0.85, 1.0), "tags": ["score"],
	"desc": "Worth 2 less in any hand.",
	"effects": [{"on": "score_card", "do": "add_value", "value": -2, "priority": 300}]},
```
The colour is used for the label on the 3D card and in the hub, the name for the log. Spells that react to an **action** use triggers
(Bounty: `match_success`, `who: "any"`, `add_score`; Golden: `game_end`, `gain_gold`; Thorn: a hook with `if: "holder_is_enemy"`). The AI values cards through `game.score_card(...)`,
so score hooks work for it automatically. The market rolls `Content.ids("spell")`.

## Recipe 5 — A boss cheat

A cheat is an `effects` list with an extra choice: **who** it affects.

| The cheat… | Effect |
|---|---|
| changes the **boss's** rules | a normal stat/hook effect (default target = the cheat's owner) |
| changes **your** rules in boss games | `"target": "opponents"` (blindfold, heavy_crown, heartbreak) |
| changes how the boss **plays** | an `ai_*` stat (`ai_sees_top_deck`, `ai_reaction_mul`, `ai_cheat_swaps`) |

Example: *"Tax Man: you get 1 turn fewer."*
```gdscript
# scripts/content/cheats.gd
"tax_man": {"name": "Tax Man", "tags": ["tempo"], "desc": "You get 1 turn fewer per game.",
	"effects": [{"stat": "turn_limit", "op": "add", "value": -1, "target": "opponents", "min": 3}]},
```
Later bosses draw extra cheats from all cheats that are not a boss's `signature` (`_make_boss`), so the new cheat can also appear as a bonus cheat.

## Recipe 6 — A boss

```gdscript
# scripts/content/bosses.gd, at the END of LIST
{"id": "collector", "name": "The Collector", "cheat": "tax_man", "tags": ["tempo"]},
```
(`"cheats": [...]` gives several signature cheats, `"scene"` a custom 3D character.) The boss order is a shuffle of the boss indices made in `new_run`.

> ⚠️ Content order matters: the save stores boss indices and the RNG consumes content in declaration order.
> Add new content at the **end** of its list, and test with a fresh run. The snapshot in `test_run.gd` only stays stable if existing order is unchanged.

## Recipe 6b — A stage effect

```gdscript
# scripts/content/stage_mods.gd
"tight_clock": {"name": "Tight Clock", "tags": ["tempo"], "desc": "Everyone gets 1 turn fewer per game.",
	"effects": [{"stat": "turn_cap", "op": "add", "value": -1, "target": "all", "min": 3}]},
```
One stage effect is picked per stage from the seed (never the same twice in a row). Its effects use `target: "all"`.

## Recipe 6c — A synergy between two items

Synergies are not coded; they emerge from shared stats and tags:
* **Shared stat:** `loose_change` (`gold_gain add 1`) boosts every other gold source. Order is `priority` (low runs first; see 5.7.2).
* **Scaling by tags:** `ledger` pays `phase_reward_bonus add 1` with `"per": "tag:economy"`; each extra economy item raises it.
* **Conditioned reaction:** `informant` triggers on `peek` only `if: "tag_count(vision) >= 2"`.
* **Event chain:** an action that fires another event (`gain_gold` → `gold_gained`) lets one item feed another; loops are prevented.

Give both items a shared tag (`"tags": ["economy"]`) and `test_content.gd` verifies it; `--compare=all` shows the strength.
## Recipe 7 — An AI personality

**`run_data.gd`** → `PERSONALITIES`:
```gdscript
	"gambler": {"name": "Gambler", "cambio_at": 9, "swap_margin": 0.2, "steal": true, "blind": 0.08, "speed": 0.9, "take_max": 5},
```
Tourney opponents pick from `PERSONALITIES.keys()` (`begin_phase`). The keys are explained in Chapter 6.

## Recipe 8 — Other things

| I want to… | Go to |
|---|---|
| make a stage harder or easier | Chapter 14.4 knobs → `run_data.gd` difficulty functions, or a stage effect (Recipe 6b) |
| see the full list of stats/events/actions/conditions | Chapter 5.7 |
| measure how strong new content is | Chapter 5.9, `calibrate_run.gd --compare` |
| add a phase (e.g. an "elite" fight) | Chapter 9 "how to add a phase" |
| add a character or hat | Chapter 13.8 |
| change prices, reroll cost or removal cost | Chapter 10 |
| change what the hub shows | Chapter 11, `_refresh()` in `run_screen.gd` |
| add a sound | [`../instructions/12_sound_synthesis.md`](../instructions/12_sound_synthesis.md) |

> ?? Ids must be unique within a table, or you get *Parse Error: Key "�" was already used in this dictionary*.
> (`second_wind` already exists as a charm, for example.) Search `scripts/content/` for the id first (`test_content.gd` reports duplicates).

**After every recipe:** run the tests (below) and try one run with a fixed seed.

---

## Cheat sheet

### Commands

```powershell
$g = "C:\Users\skye5\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe"

& $g --path . -e                                                   # open the editor
& $g --path .                                                      # run the game
& $g --headless --path . --script res://tests/test_rules.gd        # engine tests
& $g --headless --path . --script res://tests/test_effects.gd      # effect stack, triggers, synergies
& $g --headless --path . --script res://tests/test_content.gd      # validates ALL content (typos)
& $g --headless --path . --script res://tests/test_run.gd          # run tests + 12 simulated runs
& $g --headless --path . --script res://tests/test_run.gd -- --runs=40 --verbose
& $g --headless --path . --script res://tests/calibrate_run.gd -- --trials=40 --stages=1,4,8
& $g --headless --path . --script res://tests/calibrate_run.gd -- --trials=30 --compare=lucky_coin   # on/off strength
& $g --headless --path . --export-release "CambioWindows" ..\Cambio-Solo\Cambio.exe
```

Reset all saves: delete `%APPDATA%\Godot\app_userdata\Cambio\`.

### File map

```
scripts/
├── core/cambio_game.gd      rules engine (Ch. 3)      ← game rules
├── content/                 charms, items, spells, cheats, bosses, stage_mods (Ch. 5) ← add things here first
│   └── content_validator.gd checks all content (test_content.gd)
├── effects/                 effect_stack, triggers, score_rules (Ch. 5.7)
├── run/run_data.gd          constants, difficulty, personalities (Ch. 5)
├── run/cambio_ai.gd         AI players (Ch. 6)        ← how opponents/bosses play
├── run/run.gd               Run autoload (Ch. 7–10)   ← run state, save, phases, shop
├── run/run_screen.gd        hub UI (Ch. 11)
├── game/game.gd             3D table (Ch. 12)
├── game/card_3d.gd          one 3D card (+ spell label)
├── ui/menu.gd               main menu (Ch. 13)
└── cosmetics/               characters & hats (Ch. 13)
tests/                       test_rules, test_run, test_effects, test_content, calibrate_run (Ch. 4, 14)
characters/  hats/           cosmetic scenes
```

### Where does the code for … go?

| Thing | Data | Behaviour |
|---|---|---|
| charm | `content/charms.gd` | its `effects` (no code) |
| consumable | `content/items.gd` (kind item) | `on: use` effects |
| instant | `content/items.gd` (kind instant) | `on: purchase` effects |
| spell | `content/spells.gd` | hooks/triggers in `effects` |
| cheat | `content/cheats.gd` | `effects` (`target`, `ai_*` stats) |
| boss | `content/bosses.gd` | — |
| stage effect | `content/stage_mods.gd` | `effects` with `target: "all"` |
| new stat / action / condition | `EffectStack` / `Triggers` / `ScoreRules` name lists | the code that reads it (Recipe 2) |
| personality | `PERSONALITIES` | — |
| difficulty | difficulty functions | — |
| character/hat | `CosmeticData` | a `.tscn` scene |

### Run state `Run.s` (most-used keys)

| Key | Type | Meaning |
|---|---|---|
| `stage`, `phase`, `attempt` | int | where you are (phase 0/1/2 = qualifier/tourney/boss) |
| `lives`, `gold` | int | resources |
| `slots` | Array[String] | charm/item ids (max `MAX_SLOTS` = 5) |
| `deck` | Array[Dictionary] | `{rank, suit, spell}` |
| `screen` | String | intro / game / result / shop / market / victory / gameover |
| `boss` | Dictionary | `{name, cheats}` |
| `progress`, `result`, `shop` | Dictionary | per-phase data, last result, current offers |

### GDScript ↔ Python: the 10 things you'll trip on

| Python | GDScript | Note |
|---|---|---|
| `x = 5` | `var x := 5` | `:=` infers the type. With a Variant (e.g. `dict.get()`) write `var x: int = …` |
| `None` | `null` | |
| `d["k"]` | `d.k` or `d["k"]` | `d.k` only works for string keys |
| `len(a)` | `a.size()` | |
| `a // b` (ints) | `a / b` | int / int is already integer division! Use `float(a) / b` |
| `a or b and c` | `a or (b and c)` | use parentheses, or you get a warning |
| `lambda x: x+1` | `func(x): return x + 1` | captures locals **by value** (Chapter 11) |
| `self.x` | `x` | `self` is optional |
| `import` | `class_name` / `preload()` / autoload | no imports. Names are global |
| `copy.deepcopy(d)` | `d.duplicate(true)` | dicts/arrays are passed by reference, like Python |

### Debugging

* `print(x)` / `prints(a, b)` → the Output panel, or the terminal in headless mode.
* `push_error("msg")` → shows up red in the Debugger, with a stack trace.
* Put a breakpoint by clicking left of a line number in the script editor, then run with F5.
* While the game runs: **Remote** tab in the Scene dock → click `Run` → inspect `s` live.
* `test_content.gd` fails with `id: effects[i]: <problem> (valid: ...)`: fix that entry; the message names the id, the effect index and the valid values.
* Something random goes wrong? Note the seed (shown in the hub) and replay it.

## Check it works

Follow **Recipe 1** (Featherlight), run `test_content.gd` and `test_run.gd` and get `RESULT: PASS`, then start a run with seed `FEATHER` and
reroll the shop until Featherlight shows up. Buy it, and check that the next game shows 3 more turns.
Remove it again afterwards, or keep it if you like it.
