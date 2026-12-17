# Chapter 16 — Recipes and Cheat Sheet

Short, copy-paste "how do I add X" recipes, then a reference page. Each recipe lists **every** file you touch, in order.
The example content (Featherlight, Jester, Deep Breath, Feather, Tax Man, The Collector, Gambler) is **new**. It isn't in the project yet,
so you can follow along and try it out.

> General GDScript/Godot reference: [`../instructions/15_reference_cheatsheet.md`](../instructions/15_reference_cheatsheet.md).

---

## Recipe 1 — A charm that only needs existing mods

Example: *"Featherlight: you get 3 extra turns but peek at 1 fewer card."* Both are existing engine mods.

**`run_data.gd`** → `SHOP_ITEMS`:
```gdscript
	"featherlight": {"name": "Featherlight", "kind": "charm", "rarity": "common", "price": 4, "desc": "+3 turns, but peek 1 card fewer."},
```
**`run.gd`** → `_player_mods()`:
```gdscript
	if has_charm("featherlight"):
		m.turn_limit += 3
		m.peeks = maxi(0, m.peeks - 1)
```
That's all. The shop picks it up automatically: `_item_offer` loops over `SHOP_ITEMS` and filters by rarity.

## Recipe 2 — A charm that needs a NEW rule in the engine

Example: *"Jester: Jacks in your hand are worth 0."*

1. **`cambio_game.gd`** → `DEFAULT_MODS` (so every seat has the key, and multiplayer is unaffected):
   ```gdscript
   	"jacks_zero": false,    # jacks in this seat's hand are worth 0
   ```
2. **`cambio_game.gd`** → `card_value(id, holder)`, before the thorn line:
   ```gdscript
   	if c.rank == 11 and m.jacks_zero:
   		v = 0
   ```
3. **`run_data.gd`** → `SHOP_ITEMS`:
   ```gdscript
   	"jester": {"name": "Jester", "kind": "charm", "rarity": "rare", "price": 7, "desc": "Jacks in your hand are worth 0."},
   ```
4. **`run.gd`** → `_player_mods()`:
   ```gdscript
   	if has_charm("jester"):
   		m.jacks_zero = true
   ```
5. **`tests/test_run.gd`**: a test in the style of Chapter 4 (a jack is normally worth 10):
   ```gdscript
   func test_jester() -> void:
   	var g := G.new(["P", "AI"], 61, [{"jacks_zero": true}, {}])
   	g.start()
   	var mine: int = g._cards_of(0)[0]
   	var theirs: int = g._cards_of(1)[0]
   	_set_card(g, mine, 11, 0)
   	_set_card(g, theirs, 11, 0)
   	check(g.card_value(mine, 0) == 0, "jester: jack worth 0")
   	check(g.card_value(theirs, 1) == 10, "no jester: jack worth 10")
   ```
   Add `test_jester()` to `_init`. Seats you don't give mods to (and keys you leave out) get `DEFAULT_MODS`, because `_init` merges the two.

> Rule of thumb: **game rules → engine mod**. Money/lives/shop → `run.gd`. This keeps `CambioGame` free of roguelite knowledge.

## Recipe 3 — A consumable item

Example: *"Deep Breath: +1 turn and peek at one of your cards."*

**`run_data.gd`** → `SHOP_ITEMS`:
```gdscript
	"deep_breath": {"name": "Deep Breath", "kind": "item", "rarity": "rare", "price": 5, "desc": "Use in a game: +1 turn and peek at one of your cards."},
```
**`run.gd`** → `use_item()` → add a branch to the `match id:`:
```gdscript
		"deep_breath":
			if game.turn_limit(PLAYER) <= 0:
				return "No turn limit to extend."
			game.add_turns(PLAYER, 1)
			game.grant_peek(PLAYER, "own")
			game.events.append({"to": -1, "type": "log", "text": "Deep breath! Click one of your cards to peek."})
```
Return an error string **before** changing anything. The code after the `match` removes the item from the slot, and you don't want that to happen when the item had no effect.
The table's USE button (Chapter 12) works for every `kind == "item"`, so no UI change is needed.

## Recipe 4 — A card spell

Example: *"Feather: worth 2 less while YOU hold it."*

1. **`run_data.gd`** → `SPELLS` (the colour is used for the label on the 3D card and in the hub):
   ```gdscript
   	"feather": {"name": "Feather", "rarity": "common", "price": 5, "color": Color(0.85, 0.85, 1.0), "desc": "Worth 2 less while you hold it."},
   ```
2. **`cambio_game.gd`** → `SPELL_NAMES` (used for the game log):
   ```gdscript
   	"golden": "Golden", "echo": "Echo", "thorn": "Thorn", "feather": "Feather",
   ```
3. **`cambio_game.gd`** → `card_value`, next to the thorn line:
   ```gdscript
   	if c.get("spell", "") == "feather" and holder == spell_owner:
   		v -= 2
   ```
4. *(Optional)* **`cambio_ai.gd`**: AIs value cards with `game.card_value(...)` (see `_value`, Chapter 6),
   so the spell is handled automatically when an AI holds it. Only spells that trigger on an **action** (like bounty on a match)
   need special AI code.

The market rolls `RunData.SPELLS.keys()`, so the spell appears there automatically.

## Recipe 5 — A boss cheat

Where the code goes depends on what the cheat does:

| The cheat… | Goes in | Existing example |
|---|---|---|
| changes the **boss's** rules | `Run._boss_mods()` | overtime, slippery, crooked |
| changes **your** rules in boss games | `Run._player_mods()` inside `if phase_name() == "boss":` | blindfold, heavy_crown |
| changes how the boss **plays** | `CambioAI`, with `if cheats.has("…")` | marked_deck, pickpocket, quick_hands |

Example: *"Tax Man: you get 1 turn fewer."*

**`run_data.gd`** → `CHEATS`:
```gdscript
	"tax_man": {"name": "Tax Man", "desc": "You get 1 turn fewer per game."},
```
**`run.gd`** → `_player_mods()`, inside the boss block:
```gdscript
		if s.boss.cheats.has("tax_man"):
			m.turn_limit = maxi(3, m.turn_limit - 1)
```
Later bosses draw extra cheats from all `CHEATS` keys (`_make_boss`), so the new cheat can also appear as a bonus cheat.

## Recipe 6 — A boss

**`run_data.gd`** → `BOSSES`:
```gdscript
	{"name": "The Collector", "cheat": "tax_man"},
```
That's all. The boss order is a shuffle of `range(BOSSES.size())` made in `new_run`.

> ⚠️ Changing `BOSSES` changes which boss an **existing save** gets, because the save stores indices into the list.
> Add new bosses at the **end** of the list, and test with a fresh run.

## Recipe 7 — An AI personality

**`run_data.gd`** → `PERSONALITIES`:
```gdscript
	"gambler": {"name": "Gambler", "cambio_at": 9, "swap_margin": 0.2, "steal": true, "blind": 0.08, "speed": 0.9, "take_max": 5},
```
Tourney opponents pick from `PERSONALITIES.keys()` (`begin_phase`). The keys are explained in Chapter 6.

## Recipe 8 — Other things

| I want to… | Go to |
|---|---|
| make a stage harder or easier | Chapter 14.4 knobs → `run_data.gd` difficulty functions |
| add a phase (e.g. an "elite" fight) | Chapter 9 "how to add a phase" |
| add a character or hat | Chapter 13.8 |
| change prices, reroll cost or removal cost | Chapter 10 |
| change what the hub shows | Chapter 11, `_refresh()` in `run_screen.gd` |
| add a sound | [`../instructions/12_sound_synthesis.md`](../instructions/12_sound_synthesis.md) |

> ?? Ids must be unique within a table, or you get *Parse Error: Key "�" was already used in this dictionary*.
> (`second_wind` already exists as a charm, for example.) Search `run_data.gd` for the id first.

**After every recipe:** run both tests (below) and try one run with a fixed seed.

---

## Cheat sheet

### Commands

```powershell
$g = "C:\Users\skye5\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"

& $g --path . -e                                                   # open the editor
& $g --path .                                                      # run the game
& $g --headless --path . --script res://tests/test_rules.gd        # engine tests
& $g --headless --path . --script res://tests/test_run.gd          # run tests + 12 simulated runs
& $g --headless --path . --script res://tests/test_run.gd -- --runs=40 --verbose
& $g --headless --path . --script res://tests/calibrate_run.gd -- --trials=40 --stages=1,4,8
& $g --headless --path . --export-release "CambioWindows" ..\Cambio-Solo\Cambio.exe
```

Reset all saves: delete `%APPDATA%\Godot\app_userdata\Cambio\`.

### File map

```
scripts/
├── core/cambio_game.gd      rules engine (Ch. 3)      ← game rules, mods, spells
├── run/run_data.gd          content tables (Ch. 5)    ← add things here first
├── run/cambio_ai.gd         AI players (Ch. 6)        ← how opponents/bosses play
├── run/run.gd               Run autoload (Ch. 7–10)   ← run state, save, phases, shop
├── run/run_screen.gd        hub UI (Ch. 11)
├── game/game.gd             3D table (Ch. 12)
├── game/card_3d.gd          one 3D card (+ spell label)
├── ui/menu.gd               main menu (Ch. 13)
└── cosmetics/               characters & hats (Ch. 13)
tests/                       test_rules, test_run, calibrate_run (Ch. 4, 14)
characters/  hats/           cosmetic scenes
```

### Where does the code for … go?

| Thing | Data | Behaviour |
|---|---|---|
| charm | `SHOP_ITEMS` (kind charm) | `_player_mods` / result code |
| consumable | `SHOP_ITEMS` (kind item) | `use_item` |
| instant | `SHOP_ITEMS` (kind instant) | `buy` |
| spell | `SPELLS` + `SPELL_NAMES` | `card_value` / `apply` in the engine |
| cheat | `CHEATS` | `_boss_mods` / `_player_mods` / `CambioAI` |
| boss | `BOSSES` | — |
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
* Something random goes wrong? Note the seed (shown in the hub) and replay it.

## Check it works

Follow **Recipe 1** (Featherlight), run `test_run.gd` and get `RESULT: PASS`, then start a run with seed `FEATHER` and
reroll the shop until Featherlight shows up. Buy it, and check that the next game shows 3 more turns.
Remove it again afterwards, or keep it if you like it.
