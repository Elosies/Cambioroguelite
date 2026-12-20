# Chapter 7 — Run State and Saving (the `Run` autoload, part 1)

Matches file: `scripts/run/run.gd`, lines 1–240

`Run` is the brain of the singleplayer game. It is long (~1000 lines), so this course splits it over four chapters:

| Chapter | Part of `run.gd` |
|---|---|
| **7 (this one)** | the state dict, new/save/load, stages and phases |
| 8 | playing one local game against AIs |
| 9 | results: pass/fail, rewards, lives |
| 10 | shops |

If you want it more modular, you can later split these into four scripts (see 7.7). The course keeps one file
so the line numbers match the project.

## 7.1 Why an autoload?

`Run` is registered in `project.godot` as an **autoload** (Chapter 2). That makes it a node which:
* exists from game start to game end, even while scenes change (menu → hub → table → hub …);
* is reachable from anywhere as `Run.something`, like a module-level singleton in Python.

```gdscript
extends Node
## Singleplayer roguelite run. Owns the run state (stage, phase, lives, gold,
## charms, deck), drives local Cambio games against CambioAI opponents and
## exposes view, take_events, send_action, game_updated, error_message for game.gd.

signal game_updated                 # the table should redraw
signal error_message(text: String)  # show a toast
signal changed                      # the hub screen should redraw

const SAVE_PATH := "user://run.save"
const PROFILE_PATH := "user://profile.cfg"
const GAME_SCENE := "res://scenes/game.tscn"
const RUN_SCENE := "res://scenes/run.tscn"
const MENU_SCENE := "res://scenes/menu.tscn"
const PLAYER := 0                   # the human is always seat 0
const PLAYER_NAME := "You"

var active := false        # a run is loaded
var in_game := false       # a local game is being played
var s := {}                # THE saved run state (see 7.2)
var view := {}             # what the table shows (Chapter 8)
var game: CambioGame       # the current game, or null
var ais := {}              # seat -> CambioAI
var autopilot: CambioAI    # simulations: an AI plays the player seat
var headless := false      # simulations: no scene changes, no delays
```

## 7.2 One dictionary is the whole run

All run progress lives in **one plain dictionary `s`**. Anything not in `s` is temporary.

```python
# The Python version of the same idea:
s = {
    "seed_text": "K7PX2M", "stage": 1, "phase": 0, "attempt": 0,
    "lives": 1, "gold": 4,
    "slots": ["hourglass", "peek_potion"],   # charm/item ids from Content (scripts/content/)
    "deck": [{"rank": 5, "suit": 2, "spell": "bounty"}, ...],
    "boss_order": [3, 0, 7, ...], "boss": {"name": "The Dealer", "cheats": ["marked_deck"]},
    "progress": {...},            # per phase, see 7.5
    "shop": {...}, "result": {...},
    "screen": "intro",            # which hub page to show (7.6)
    "endless": False, "won": False,
    "stats": {"games": 0, "wins": 0, ...},
}
json.dump(s, f)   # saving is trivial
```

This rule pays off everywhere:
* **Saving** is one line, because there is nothing else to save.
* **Debugging**: `print(Run.s)` shows everything.
* **UI**: screens just read `Run.s` and redraw. They never keep their own copy (Chapter 11).

> **Rule:** only store plain data in `s`: ints, floats, strings, bools, arrays and dictionaries.
> Never store nodes or objects such as a `CambioGame`. They can't be saved.

## 7.3 Starting a run and the seed

```gdscript
func new_run(seed_text: String = "") -> void:
	seed_text = seed_text.strip_edges().to_upper()
	if seed_text == "":
		var r := RandomNumberGenerator.new()
		r.randomize()
		const CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"   # no 0/O/1/I: easy to read aloud
		for i in 6:
			seed_text += CHARS[r.randi_range(0, CHARS.length() - 1)]
	_rng.seed = hash(seed_text)
	var order: Array = range(Content.bosses().size())
	_shuffle(order)                               # boss order for this run
	s = { ...see 7.2... }
	active = true
	_profile_add("runs", 1)
	_setup_stage()
	_goto(RUN_SCENE)
```

**All randomness in a run comes from `_rng`**, a `RandomNumberGenerator` seeded from the seed text.
It is like `random.Random(seed)` in Python. Never use the global `randi()` inside `Run`:
it would make seeds irreproducible.

```gdscript
func _shuffle(a: Array) -> void:   # Fisher-Yates with OUR rng (Array.shuffle() uses the global one)
	for i in range(a.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
```

Each game gets its own seed derived from the run (Chapter 8):
`hash([seed_text, stage, phase, attempt, game_index])`. So replaying the same seed gives the same games,
no matter how many times you open the shop in between.

## 7.4 Saving and loading

```gdscript
func save() -> void:
	if not active or s.screen == "gameover" or s.get("dead", false):
		return                                   # a dead run is never saved
	s.rng_state = _rng.state                     # remember where the RNG was
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(var_to_str(s))


func load_run() -> bool:
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var data = str_to_var(f.get_as_text())
	if not data is Dictionary or not data.has("stage"):
		return false                             # corrupt or old file
	s = data
	_rng.seed = hash(s.seed_text)
	_rng.state = s.get("rng_state", _rng.state)  # continue the SAME random sequence
	active = true
	return true
```

| Python | GDScript |
|---|---|
| `repr(d)` / `json.dumps(d)` | `var_to_str(d)` |
| `ast.literal_eval(text)` | `str_to_var(text)` |
| `open(path, "w")` | `FileAccess.open(path, FileAccess.WRITE)` |
| `os.path.exists` | `FileAccess.file_exists` |
| `random.getstate()` | `_rng.state` |

`var_to_str` is better than JSON here because it keeps ints as ints and supports `Color`.
JSON turns every number into a float.

`user://` is a per-user folder. On Windows it is `%APPDATA%\Godot\app_userdata\<project name>\`.
Open `run.save` in Notepad: it is readable text, which is handy for debugging.

**When to save:** after every change that matters: `begin_phase`, `start_game`, after each result, and after each purchase.
Because of this, **quitting is never a problem**, not even by killing the process.

```gdscript
## Leave to the menu; the run is saved and a game in progress restarts on continue.
func quit_to_menu() -> void:
	if in_game:
		s.slots.append_array(_used_items)   # refund items used in the abandoned game
		_used_items.clear()
		_end_local_game()
	save()
	active = false
	_goto(MENU_SCENE)
```

A game in progress is **not** saved card by card. When you continue, the game restarts with the same seed.
This is simpler than saving a `CambioGame`, and fair: you get the same deal again.

## 7.5 Stages and phases

```mermaid
flowchart LR
  subgraph Stage N
    Q[qualifier<br/>3 solo games] --> S1[shop] --> T[tourney<br/>vs 3 AIs] --> S2[shop] --> B[boss<br/>best of 5] --> S3[shop] --> M[market]
  end
  M --> N2[Stage N+1<br/>harder]
```

`s.stage` is a number and `s.phase` is an index into `RunData.PHASES`:

```gdscript
func phase_name() -> String:
	return RunData.PHASES[s.phase]    # "qualifier" | "tourney" | "boss"


func _setup_stage() -> void:          # called for every new stage
	s.phase = 0
	s.attempt = 0
	s.boss = _make_boss(s.stage)
	begin_phase()
```

Each phase keeps its own progress dict in `s.progress`, reset by `begin_phase()`:

```gdscript
## Resets the current phase (also used to retry after losing a life).
func begin_phase() -> void:
	match phase_name():
		"qualifier":
			s.progress = {"game": 0, "scores": [], "unused": 0}
		"tourney":
			var names: Array = RunData.AI_NAMES.duplicate()
			_shuffle(names)
			var kinds: Array = RunData.PERSONALITIES.keys()
			var field: Array = []
			for i in 3:
				field.append({"name": names[i], "personality": kinds[_rng.randi_range(0, kinds.size() - 1)]})
			s.progress = {"round": 0, "field": field, "out": [], "best": 0}
		"boss":
			s.progress = {"wins": 0, "losses": 0, "games": 0}
	s.screen = "intro"
	save()
	changed.emit()
```

**The boss** is built once per stage: its signature cheat(s) plus random extra cheats on later stages (signature cheats of other bosses are never handed out):

```gdscript
func _make_boss(stage: int) -> Dictionary:
	var order: Array = s.boss_order
	var b: Dictionary = Content.bosses()[order[(stage - 1) % order.size()]]
	var cheats: Array = b.get("cheats", [b.get("cheat")]).duplicate()
	var pool: Array = Content.ids("cheat").filter(func(c): return not cheats.has(c) and not Content.def(c).get("signature", false))   # lambda, like Python
	_shuffle(pool)
	for i in RunData.boss_cheat_count(stage) - cheats.size():
		cheats.append(pool[i])
	var title: String = b.name
	if stage > RunData.FINAL_STAGE:           # endless: "The Dealer II"
		title += " " + ["II", "III", "IV", "V", "VI", "VII", "VIII", "IX"][mini(stage - RunData.FINAL_STAGE - 1, 7)]
	return {"name": title, "cheats": cheats, "scene": b.get("scene", "")}
```

Small helpers turn the state into text for the UI: `phase_description()`, `progress_text()`,
`qualifier_limit()` (the threshold plus 6 with the *Second Wind* charm) and `turn_cap()`.

## 7.6 `s.screen`: which page is showing

The hub (Chapter 11) shows a different page depending on `s.screen`. It acts as the run's state machine:

```mermaid
stateDiagram-v2
  [*] --> intro: new_run / begin_phase
  intro --> game: start_game
  game --> game: next game of the phase
  game --> result: phase finished
  result --> intro: failed, lives left (retry)
  result --> shop: passed
  result --> gameover: out of lives
  shop --> intro: leave (next phase)
  shop --> market: leave after boss
  market --> intro: leave (next stage)
  result --> victory: beat stage 8 boss
  victory --> intro: endless mode
```

Because `s.screen` is saved, **"continue run" lands exactly where you left off**:

```gdscript
func continue_run() -> void:
	if not load_run():
		error_message.emit("The saved run could not be loaded.")
		return
	if s.screen == "game":
		start_game()          # restart the interrupted game (same seed)
	else:
		_goto(RUN_SCENE)
```

## 7.7 Scene changes and the profile

```gdscript
func _goto(path: String) -> void:
	if headless:
		return                               # simulations never change scene
	get_tree().change_scene_to_file.call_deferred(path)
```

`call_deferred` means "do it at the end of this frame". It avoids freeing the scene whose button you just clicked
while its code is still running.

The **profile** (best stage, number of runs, victories) lasts across runs. It uses a `ConfigFile`, which is like Python's
`configparser`:

```gdscript
func profile() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(PROFILE_PATH)
	return {
		"best_stage": cfg.get_value("profile", "best_stage", 0),   # section, key, default
		"runs": cfg.get_value("profile", "runs", 0),
		"victories": cfg.get_value("profile", "victories", 0),
	}
```

> **Optional refactor for more modularity.** Keep `run.gd` as the façade the rest of the game talks to,
> and move code into helpers that receive the run:
> `run_shop.gd` (Chapter 10), `run_results.gd` (Chapter 9), `run_local_game.gd` (Chapter 8).
> Each would be a `RefCounted` with `var run` and functions like `func buy(index, target)`.
> Do this only once the file bothers you. A working single file beats a broken split.

## Check it works

```gdscript
extends SceneTree
func _init() -> void:
	var run = load("res://scripts/run/run.gd").new()
	run.headless = true
	root.add_child(run)
	run.new_run("TEST01")
	print(run.s.stage, " ", run.phase_name(), " ", run.s.boss)
	run.s.gold = 99
	run.save()
	run.s = {}
	print("loaded: ", run.load_run(), "  gold: ", run.s.gold)
	run.delete_save()
	quit()
```

Expected: `1 qualifier {"name": ..., "cheats": [...]}`, then `loaded: true  gold: 99`.
Run it twice: the boss is the same both times, because the seed is fixed.
