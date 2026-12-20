# Chapter 4 — Testing the Rules (pytest-style, headless)

Matches files: `tests/test_rules.gd` (base rules), `tests/test_run.gd` (singleplayer rules and runs)

Rules bugs are the worst kind: the game *looks* fine but the scores are wrong. Because `CambioGame`
is a plain object, you can test it **without opening a window**. It is like running pytest on a pure module.

> The base-rule tests (deal, match, give, cambio, a 300-game fuzz test) are explained in
> [`../instructions/04_testing_the_rules.md`](../instructions/04_testing_the_rules.md). Write those first.
> This chapter adds tests for the singleplayer hooks from Chapter 3.

## 4.1 A test file is a tiny program

```gdscript
extends SceneTree       # the script IS the main loop: no scene needed
## godot --headless --path . --script res://tests/test_run.gd

const G := preload("res://scripts/core/cambio_game.gd")   # short alias (see Ch. 1 gotchas)

var failures := 0


func _init() -> void:
	test_turn_limit()
	test_solo_cambio()
	test_spells()
	print("RESULT: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)          # exit code, like sys.exit(1)


func check(cond: bool, what: String) -> void:   # our own `assert` that doesn't stop the run
	if not cond:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: " + what)
```

| pytest | here |
|---|---|
| `def test_x():` | `func test_x() -> void:` and call it from `_init` |
| `assert a == b, "msg"` | `check(a == b, "msg")` |
| fixtures | small helpers like `_play(g)` and `_set_card(...)` |
| `pytest -q` | `godot --headless --path . --script res://tests/test_run.gd` |

## 4.2 Two helpers that make tests deterministic

```gdscript
## Do everyone's initial peeks so play can start.
func _play(g: G) -> void:
	for seat in g.seat_count():
		while g.peeks_left[seat] > 0:
			g.peek_initial(seat, g._cards_of(seat)[0] if g.peeks_left[seat] > 1 or g._cards_of(seat).size() < 2 else g._cards_of(seat)[1])


## Force a card id to a specific face. Like monkeypatching in pytest.
func _set_card(g: G, id: int, rank: int, suit: int, spell: String = "") -> void:
	g.cards[id] = {"rank": rank, "suit": suit, "spell": spell}
```

Card ids are random, but `_set_card` lets you say "this card is now a hollow red king".
Combined with a fixed seed (`G.new(names, 21)`), every run of the test sees exactly the same game.

## 4.3 Example: turn limits

```gdscript
func test_turn_limit() -> void:
	var g := G.new(["A", "B"], 11, [{"turn_limit": 2}, {"turn_limit": 3}])
	g.start()
	_play(g)
	check(g.turns_left(0) == 2 and g.turns_left(1) == 3, "turn limits reported")
	var guard := 0
	while g.phase == G.Phase.PLAY and guard < 20:     # `guard` = never loop forever in a test
		guard += 1
		g.draw_deck(g.current)
		g.discard_held(g.current)
		if g.turn_state != G.Turn.AWAIT_DRAW:
			g.skip_ability(g.current)
	check(g.phase == G.Phase.ENDED, "round ends when turns run out")
	check(g.turns_taken[0] == 2 and g.turns_taken[1] == 3, "each seat used exactly its turns")
```

## 4.4 Example: solo Cambio ends at once

```gdscript
func test_solo_cambio() -> void:
	var g := G.new(["Solo"], 5, [{"turn_limit": 8}])
	g.start()
	_play(g)
	check(g.call_cambio(0) == "", "solo cambio allowed")
	check(g.phase == G.Phase.ENDED, "solo cambio ends the game immediately")
```

## 4.5 Example: spells change scores

```gdscript
func test_spells() -> void:
	var g := G.new(["P", "AI"], 21)
	g.start([], 0)                           # the deck belongs to seat 0 (spell owner)
	_play(g)
	var mine: Array = g._cards_of(0)
	_set_card(g, mine[0], 13, 1, "hollow")   # red king, but hollow -> 0
	_set_card(g, mine[1], 1, 0)
	_set_card(g, mine[2], 1, 1)
	_set_card(g, mine[3], 1, 2)
	check(g.hand_score(0) == 3, "hollow red king counts 0 (got %d)" % g.hand_score(0))
```

**Tip:** put the actual value in the message (`got %d`). A failing test then tells you *what* happened, not only *that* it failed.

## 4.6 What else is tested in `test_run.gd`

| Test | Checks |
|---|---|
| `test_hand_size_and_peeks` | `hand_size`/`peeks` mods; peeks clamp to hand size; 0 peeks starts play |
| `test_anchor` | an anchored card can't be swapped, matched or given |
| `test_mods` | mods `no_penalty`, `red_king`, `score_offset`; Midas and Double Agent as effects of an `EffectStack` |
| `test_synergies` | charms that react to each other (`tag_count`, `gold_gained` chains) |
| `test_content_registry` | every id in `Content` resolves; tags and shop ids are consistent |
| `test_cheat_swap` | the pickpocket swap moves the right ids |
| `test_custom_deck` | `start(deck)` uses exactly your cards |
| `test_ai_games` | AIs finish hundreds of games without getting stuck (Chapter 6) |
| `test_snapshot_runs` / `simulate_runs` | full roguelite runs played by an AI (Chapter 14) |

## Check it works

```powershell
& $g --headless --path . --script res://tests/test_rules.gd
& $g --headless --path . --script res://tests/test_run.gd
& $g --headless --path . --script res://tests/test_effects.gd
& $g --headless --path . --script res://tests/test_content.gd
```

All should end with `RESULT: PASS (0 failures)`. Break something on purpose, for example change
`value: 0` to `value: 1` in the `hollow` spell in `scripts/content/spells.gd`. Run the tests again and check that one of them fails.
Then undo the change.
