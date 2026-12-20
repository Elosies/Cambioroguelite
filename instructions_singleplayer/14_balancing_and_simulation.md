# Chapter 14 — Balancing and Simulation

Matches files: `tests/test_run.gd` (`simulate_runs`, `_auto_shop`), `tests/calibrate_run.gd`, `scripts/run/run_data.gd`

A roguelite lives or dies on its numbers. Playing 50 runs by hand to check whether stage 4 is too hard
takes days. Instead, **let an AI play the player's seat** a few hundred times and print pass rates. In Python
you would write a Monte Carlo script. This chapter is the same idea.

## 14.1 Two switches on `Run`

```gdscript
var autopilot: CambioAI    # simulations: an AI plays the player seat
var headless := false      # simulations: no scene changes, no delays
```

| Switch | Effect |
|---|---|
| `headless = true` | `_goto()` does nothing (no scenes load), `_process` doesn't drive the game, and the profile isn't written |
| `autopilot = CambioAI.new(0, "shark", 0.75, [], 1)` | seat 0 (you) is played by an AI with the "shark" personality and skill 0.75 |

Together with `play_out()` from Chapter 8.6, a whole game runs **synchronously** in one call, without frames or timers:

```gdscript
run.start_game()
run.play_out()            # loops until game.phase == ENDED (guard: 4000 steps)
run.continue_after_game() # same as pressing CONTINUE
```

> ⚠️ `save()` still writes `user://run.save` in headless mode. A simulation can overwrite a run you are playing.
> The tests call `run.delete_save()` at the end. If you want to be safe, add `if headless: return` at the top of `save()`.
> (Then the save round-trip test must set `headless = false` before calling `save()`.)

## 14.2 Simulating whole runs: a state machine driver

`simulate_runs` in `tests/test_run.gd` presses the "right button" for whatever screen the run is on. This is the
same `s.screen` state machine as in Chapter 7. The test acts as the player:

```gdscript
func simulate_runs(count: int, verbose: bool) -> void:
	var run = RUN_SCRIPT.new()                 # preload("res://scripts/run/run.gd")
	run.headless = true
	root.add_child(run)                        # needs to be in the tree (it's a Node)
	for r in count:
		run.autopilot = CambioAI.new(0, "shark", 0.75, [], 1)
		run.new_run("SIM%d" % r)               # seeded → reproducible
		var guard := 0
		while guard < 400:
			guard += 1
			match run.s.screen:
				"intro", "game":
					run.start_game()
					run.play_out()
					run.continue_after_game()
				"result":
					run.result_continue()
				"shop", "market":
					_auto_shop(run)
					run.leave_shop()
				"victory":
					run.end_run()               # don't go endless
				"gameover":
					break
		...
```

Python equivalent:

```python
while True:
    match run.s["screen"]:
        case "intro" | "game": run.start_game(); run.play_out(); run.continue_after_game()
        case "result":         run.result_continue()
        case "shop" | "market": auto_shop(run); run.leave_shop()
        case "victory":        run.end_run()
        case "gameover":       break
```

`_auto_shop` is a simple **shopping policy**: buy charms, put spells on low cards, buy cards worth ≤ 1 point, and remove a red king
when there is enough gold. A smarter policy gives you a "good player" estimate, and a policy that buys nothing gives a "bad player" estimate.

Run it:

```powershell
& $g --headless --path . --script res://tests/test_run.gd -- --runs=40 --verbose
```

Output (shape):

```
run 0: stage 3 won=false gold=5 slots=["hourglass"] deck=50 stats={...}
...
Stage reached: { 3: 14, 2: 9, 5: 6, ... }
Avg solo qualifier game score: 7.6 over 312 games
  1:boss  failed 12 / 40
  1:qualifier  failed 0 / 40
  ...
RESULT: PASS (0 failures)
```

Read it like this: **"`2:tourney` failed 18 / 31"** means that over half of the runs that reached the stage 2 tourney died there. That is the wall.

## 14.3 Calibrating one phase at a time

`tests/calibrate_run.gd` jumps directly to a given stage and phase, so you don't have to survive stages 1–7 to test stage 8:

```gdscript
run.new_run("CAL%d_%d_%d" % [stage, phase, t])
run.s.stage = stage
run.s.boss = run._make_boss(stage)      # boss for that stage
run.s.phase = phase                      # 0 qualifier, 1 tourney, 2 boss
run.begin_phase()
```

Arguments go after `--`:

| Arg | Default | Meaning |
|---|---|---|
| `--trials=N` | 40 | attempts per stage and phase |
| `--skill=F` | 0.75 | skill of the autopilot (0–1) |
| `--stages=1,4,8` | 1–8 and 10 | which stages |
| `--phase=2` | all | only one phase |
| `--nocheat` | off | the boss has no cheats (to measure what the cheats add) |
| `--cheat=peek` | — | the boss has exactly this cheat |

```powershell
& $g --headless --path . --script res://tests/calibrate_run.gd -- --trials=6 --stages=1,4,8
```

Real output (6 trials, so it is noisy):

```
stage  1:  qualifier 100%  tourney  66%  boss  50%   solo avg 6.8 (limit 40)
stage  4:  qualifier  83%  tourney  50%  boss  16%   solo avg 7.8 (limit 32)
stage  8:  qualifier  50%  tourney  83%  boss  16%   solo avg 9.1 (limit 28)
```

* The percentages are the **pass rate** for that phase.
* `solo avg` is the average score of **one** qualifier game. The limit applies to the sum of **3** games, so 3 × 9.1 ≈ 27 vs 28 at stage 8 is tight.
* Use `--trials=40` or more before trusting a number. With 6 trials, one lucky game changes the result by 16%.

Comparing the same stage with and without cheats tells you how much each cheat is worth:

```powershell
& $g --headless --path . --script res://tests/calibrate_run.gd -- --trials=40 --stages=4 --phase=2 --nocheat
& $g --headless --path . --script res://tests/calibrate_run.gd -- --trials=40 --stages=4 --phase=2 --cheat=peek
```

To measure what a **charm, item, spell or stage effect** is worth, use the on/off comparison. It simulates every phase twice (without and with the content) on the same seeds:

```powershell
& $g --headless --path . --script res://tests/calibrate_run.gd -- --trials=40 --stages=4 --compare=hourglass,midas
```

```
stage  4 hourglass [charm    ]  qualifier  90% -> 100% (+10)  tourney  40% ->  50% (+10)  boss  60% ->  60% (+0)  solo avg 7.1 -> 6.5 (-0.6)
```

(10 trials, so noisy.) Details: Chapter 5.9.

## 14.4 The knobs: mostly data under `scripts/content/` and `run_data.gd`

Everything you tune is in one file (Chapter 5). The main knobs:

| Knob | Where | Makes the game… |
|---|---|---|
| `qualifier_threshold(stage)` table `[40, 37, 34, …]` | difficulty function | lower = harder qualifier |
| `skill(stage)` = `0.3 + 0.09 * (stage-1)` | difficulty function | higher = smarter AIs in every phase |
| `turn_cap(stage)` 8 → 7 → 6 | difficulty function | fewer turns = less time to fix a bad hand |
| `boss_cheat_count(stage)` | difficulty function | more cheats on later bosses |
| `START_GOLD`, `START_LIVES` | constants | a more forgiving start |
| `price` of charms, items and spells in `scripts/content/` | data | cheaper = more power per run |
| gold rewards in `Run._finish_phase` | run.gd (Ch. 9) | more gold = stronger builds |

A good loop:

1. Choose a **target curve**, for example "a skill 0.75 player clears the stage 1 boss 70% of the time, and the stage 8 boss 25%".
2. Run `calibrate_run.gd --trials=40`.
3. Change **one** knob.
4. Run it again and compare. Keep notes in a text file. Python habits apply here: one variable at a time.

> Tip: the autopilot doesn't use items, and it shops simply. Real players do better, so aim the simulated pass
> rates somewhat **lower** than what you want humans to feel.

## 14.5 Deterministic = debuggable

Runs are seeded (`new_run("SIM3")`). When the simulation shows something odd, for example negative gold,
start the same seed in the real game: menu → SEED `SIM3`. You get the same deck, shops and AI decisions as long as
you make the same choices. `_test_save_roundtrip` also checks that `"SEEDX"` gives the same shop twice.

## 14.6 Writing your own experiment

Copy `calibrate_run.gd` to `tests/my_experiment.gd` and change the loop. For example, to measure how much a charm helps:

```gdscript
extends SceneTree

const RUN_SCRIPT := preload("res://scripts/run/run.gd")

func _init() -> void:
	var run = RUN_SCRIPT.new()
	run.headless = true
	root.add_child(run)
	for charm in ["", "hourglass"]:              # without vs with
		var passed := 0
		for t in 40:
			run.autopilot = CambioAI.new(0, "shark", 0.75, [], 1)
			run.new_run("EXP%d" % t)
			if charm != "":
				run.s.slots.append(charm)
			run.s.stage = 4
			run.s.boss = run._make_boss(4)
			run.s.phase = 2
			run.begin_phase()
			var guard := 0
			while run.s.screen in ["intro", "game"] and guard < 20:
				guard += 1
				run.start_game()
				run.play_out()
				run.continue_after_game()
			if run.s.result.passed:
				passed += 1
		print("%-10s boss pass %d%%" % [charm if charm != "" else "(none)", 100 * passed / 40])
	run.delete_save()
	run.queue_free()
	quit()
```

## Check it works

```powershell
& $g --headless --path . --script res://tests/calibrate_run.gd -- --trials=6 --stages=1,4,8
```

You get three `stage …` lines with percentages and no `ERROR` lines.
Then change the first value of the `qualifier_threshold` table from `40` to `15` and run it again with `--stages=1 --phase=0`.
The qualifier pass rate drops sharply. Change it back afterwards.
