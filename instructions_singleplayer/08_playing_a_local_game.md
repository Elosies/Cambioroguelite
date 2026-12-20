# Chapter 8 — Playing a Local Game (the `Run` autoload, part 2)

Matches file: `scripts/run/run.gd`, the "Local games" section (`start_game` … `run_info`)

The table scene (`game.gd`, Chapter 12) was written for the multiplayer server. It only expects a **source** object that has:

| Member | Meaning |
|---|---|
| `view` (Dictionary) | what this player is allowed to see right now |
| `take_events() -> Array` | animations and log lines since the last call |
| `send_action(action, card_id)` | "I clicked this" |
| signal `game_updated` | "re-read `view` and `take_events`" |
| signal `error_message(text)` | show a toast |

In singleplayer, **`Run` is that source**. It runs the `CambioGame` in the same process and plays the AIs.
In Python terms `game.gd` depends on a *Protocol*, and `Run` implements it:

```python
class TableSource(Protocol):
    view: dict
    def take_events(self) -> list: ...
    def send_action(self, action: str, card_id: int = -1) -> None: ...
```

```mermaid
sequenceDiagram
  participant UI as game.gd (table)
  participant R as Run
  participant G as CambioGame
  participant AI as CambioAI x N
  UI->>R: send_action("draw")
  R->>G: apply(0, "draw")
  R->>R: _flush(): route events, rebuild view
  R-->>UI: game_updated
  UI->>R: view / take_events()
  loop every frame (_process)
    R->>G: tick(delta)
    R->>AI: decide() / match_choice()
    R->>G: apply(seat, action)
  end
```

## 8.1 `start_game()`: build the table for the current phase

```gdscript
func start_game() -> void:
	_end_local_game()
	var names: Array = [PLAYER_NAME]
	var personalities: Array = [""]
	var seat_mods: Array = [_player_mods()]          # effects -> rule mods (8.2)
	var stage: int = s.stage
	var skill := RunData.skill(stage)
	match phase_name():
		"tourney":                                   # qualifier: nobody else at the table
			for f in s.progress.field:
				if not s.progress.out.has(f.name):   # skip eliminated opponents
					names.append(f.name)
					personalities.append(f.personality)
					seat_mods.append({"turn_limit": turn_cap()})
		"boss":
			names.append(s.boss.name)
			personalities.append("shark")
			seat_mods.append(_boss_mods())           # cheat effects -> rule mods (8.2)
	var game_index: int = s.progress.get("game", s.progress.get("round", s.progress.get("games", 0)))
	var seed_val: int = absi(hash([s.seed_text, stage, s.phase, s.attempt, game_index])) + 1
	game = CambioGame.new(names, seed_val, seat_mods, _build_stack(phase_name() == "boss"))
	ais.clear()
	for seat in range(1, names.size()):
		var cheats: Array = s.boss.cheats if phase_name() == "boss" else []
		ais[seat] = CambioAI.new(seat, personalities[seat], skill, cheats, seed_val + seat * 7919)
	if autopilot:                                    # simulations only (Ch. 14)
		autopilot = CambioAI.new(PLAYER, "shark", autopilot.skill, [], seed_val + 13)
	game.start(s.deck, PLAYER)                       # YOUR deck; its spells belong to seat PLAYER (Ch. 3)
	_fire("game_start", {"seat": PLAYER, "opponents": names.size() - 1})   # e.g. the Spyglass charm
	in_game = true
	_game_done = false
	_used_items.clear()
	_events.clear()
	_timers.clear()
	_slams.clear()
	_seen.clear()
	s.screen = "game"
	save()
	_flush()
	_goto(GAME_SCENE)
```

The three phases differ only in **who sits at the table** and **with which mods**. The game rules stay the same.

## 8.2 Charms and cheats become mods

This is the key modular step. `CambioGame` knows nothing about charms or bosses.
It only knows **mods** and an **EffectStack** (Chapter 3). `Run` fills them from the content data (Chapter 5),
with **no per-charm code**:

```gdscript
func _player_mods() -> Dictionary:
	var base := {"turn_limit": turn_cap(), "peeks": CambioGame.INITIAL_PEEKS}
	return _seat_mods(PLAYER, base, phase_name() == "boss")


func _boss_mods() -> Dictionary:
	return _seat_mods(BOSS_SEAT, {"turn_limit": turn_cap()}, true)


## Resolves a run-level stat (economy, thresholds, ...) for the player.
func stat(name: String, base: Variant = 0) -> Variant:
	return _build_stack(false).stat(PLAYER, name, base)


func _effect_sources(with_boss: bool) -> Array:      # [owner seat, content id]
	var sources: Array = []
	for id: String in s.get("stage_mods", []):
		sources.append([PLAYER, id])
	for id: String in s.get("slots", []):
		sources.append([PLAYER, id])
	if with_boss:
		for id: String in s.boss.cheats:
			sources.append([BOSS_SEAT, id])
	return sources
```

`_build_stack` registers `Content.def(id).effects` of every source in an `EffectStack`.
`_seat_mods` starts from `base` and, for every game-seat stat touched by an effect aimed at that seat
(`target`), asks the stack for the resolved value. Priorities decide conflicts: Cold Hands (`red_king` set 10, priority 310)
beats Heavy Crown (set 30, default 300), so no "applied last" trick is needed.
Run-level stats (`gold_gain`, `shop_discount`, `qualifier_threshold`, ...) are read anywhere with `Run.stat("name", base)`.

**A new charm that changes the rules** is a data row in `scripts/content/charms.gd` (Chapter 5.8). No `if` here,
and for a new *kind* of number only one name in `EffectStack` plus the line that reads it (Chapter 5.7.6).
## 8.3 Player input

```gdscript
func send_action(action: String, card_id: int = -1) -> void:
	if not in_game or game == null:
		return
	var err := game.apply(PLAYER, action, card_id)   # the same entry point the AIs use
	if err != "":
		error_message.emit(err)                       # e.g. "It's not your turn."
	_version += 1
	_flush()
```

## 8.4 `_flush()`: route events, rebuild the view

After **every** change, `_flush` runs. It works like a small message router:

```gdscript
func _flush() -> void:
	if game == null:
		return
	for e in game.take_events():
		_track(e)                                      # stats: matches, misses, cambios
		if e.type == "reveal":                         # private info goes ONLY to the seat that saw it
			for seat in ais:
				if e.to == -1 or e.to == seat:
					ais[seat].remember(e.card, e.rank, e.suit)
			if autopilot and (e.to == -1 or e.to == PLAYER):
				autopilot.remember(e.card, e.rank, e.suit)
		if e.to == -1 or e.to == PLAYER:               # the table only gets OUR events
			_events.append(e)
	if game.phase == CambioGame.Phase.ENDED and not _game_done:
		_game_done = true
		_on_game_end()                                 # Chapter 9
	view = _build_view()
	game_updated.emit()
```

This filter keeps the game fair: an AI only `remember`s reveals addressed to its own seat.
The table only receives events for seat 0 or for everyone.

`_build_view` adds run info to the normal `view_for(PLAYER)`:

```gdscript
func _build_view() -> Dictionary:
	var v := game.view_for(PLAYER)
	var totals := _seat_totals()                       # qualifier total / boss wins
	for i in v.seats.size():
		v.seats[i]["total"] = totals[i] if i < totals.size() else 0
	v["owner_seat"] = -1                               # no "host" in singleplayer
	v["run"] = run_info()                              # stage, lives, gold, items, charms, summary
	return v
```

`run_info()` returns a small dict that the HUD reads (Chapter 12): `stage`, `phase`, `lives`, `gold`,
`items` (`[{index, name, desc}]`, consumables only), `charms` (names), `progress`, `boss_seat`, `total_label`,
and `summary` (the end-of-game text from Chapter 9).

## 8.5 The AI loop: timers without threads

`Run` is a `Node`, so Godot calls its `_process(delta)` every frame. Think of it as the body of a game loop,
called 60 times per second with `delta` ≈ 0.016 s:

```gdscript
func _process(delta: float) -> void:
	if not in_game or game == null or headless or game.phase == CambioGame.Phase.ENDED:
		return
	game.tick(delta)                         # timed rules: match window, give timeout
	for seat in ais:
		_drive(seat, ais[seat], delta)
		if game.phase == CambioGame.Phase.ENDED:
			break
	if autopilot and game.phase != CambioGame.Phase.ENDED:
		_drive(PLAYER, autopilot, delta)
	if not game.events.is_empty():
		_flush()
```

`_drive` holds two independent countdowns per AI:

```gdscript
func _drive(seat: int, ai: CambioAI, delta: float) -> void:
	# 1) Slams run on their own reaction timer, independent of turns.
	if game.match_open and not game.discard.is_empty():
		var top: int = game.discard.back()
		var sl: Dictionary = _slams.get(seat, {})
		if sl.get("top", -1) != top:                          # new card on the pile: decide once
			_slams[seat] = {"top": top, "card": ai.match_choice(game), "time": ai.reaction_time()}
		elif sl.card != -1:
			sl.time -= delta
			if sl.time <= 0.0:
				var card: int = sl.card
				sl.card = -1
				if game.find_owner(card) != -1:               # still there? slam it
					_act(seat, "match", card)
					return
	# 2) Normal moves wait a "thinking" pause that restarts whenever the table changes.
	if _seen.get(seat, -1) != _version:
		_seen[seat] = _version
		_timers[seat] = ai.think_time()
	_timers[seat] = _timers.get(seat, 0.0) - delta
	if _timers[seat] > 0.0:
		return
	_timers[seat] = 0.25                                      # re-check 4x per second
	_ai_turn(seat, ai)
```

**The `_version` trick.** `_version` goes up by one on every action. Each AI remembers the version it last saw (`_seen`).
If the table changed, its thinking pause starts again. So AIs never act in the same frame as something else,
and the game feels like people taking turns. It is like a debounce in a UI.

```gdscript
func _ai_turn(seat: int, ai: CambioAI) -> bool:
	var pp := ai.pickpocket_choice(game, PLAYER)               # boss cheat, before normal moves
	if not pp.is_empty() and game.cheat_swap(seat, pp[0], pp[1]) == "":
		ai.remember(pp[1], game.cards[pp[1]].rank, game.cards[pp[1]].suit)
		_version += 1
		_flush()
		return true
	var d := ai.decide(game)
	if d.is_empty():
		return false
	_act(seat, d[0], d[1])
	return true


func _act(seat: int, action: String, card_id: int) -> void:
	var err := game.apply(seat, action, card_id)
	if err != "" and action != "match":     # a failed slam is fine; anything else must not stall
		_fallback(seat)
	_version += 1
	_flush()
```

`_fallback` is a **safety net**. If an AI decision is illegal (a bug), it does the simplest legal move instead
(draw, discard, skip …), so the table never freezes. Mistakes are cheap in a game, but a stalled game is fatal.

## 8.6 Items during a game

```gdscript
func use_item(index: int) -> String:
	if not in_game or game == null or game.phase == CambioGame.Phase.ENDED:
		return "You can only use items during a game."
	if index < 0 or index >= s.slots.size():
		return "No such item."
	var id: String = s.slots[index]
	match id:
		"peek_potion":
			game.grant_peek(PLAYER, "own")             # next click on your card = a free peek
			game.events.append({"to": -1, "type": "log", "text": "You drink a Peek Potion. Click one of your cards to peek."})
		"opera_glass":
			if game.seat_count() < 2:
				return "There's nobody to spy on."
			game.grant_peek(PLAYER, "other")
			game.events.append({"to": -1, "type": "log", "text": "Opera Glass ready. Click an opponent's card to peek."})
		"sand_timer":
			if game.turn_limit(PLAYER) <= 0:
				return "No turn limit to extend."
			game.add_turns(PLAYER, 3)
		_:
			return "That isn't usable."
	s.slots.remove_at(index)
	_used_items.append(id)                             # refunded if you quit mid-game (Ch. 7.4)
	s.stats.items_used += 1
	_version += 1
	_flush()
	return ""
```

The pattern for **returning an error string** (`""` = OK) is used everywhere in `Run` and `CambioGame`.
Python would raise an exception; this way the UI simply shows the returned string in a toast.

## 8.7 Between games

```gdscript
## Called from the end-of-game panel's CONTINUE button.
func continue_after_game() -> void:
	if game == null or game.phase != CambioGame.Phase.ENDED:
		return
	if s.screen == "game":          # the phase isn't over: next game straight away
		start_game()
	else:                            # Chapter 9 set screen = "result": back to the hub
		_end_local_game()
		_goto(RUN_SCENE)
```

## 8.8 `play_out()`: the same game without timers

For tests and simulations, the frame-by-frame loop is too slow. `play_out()` runs the whole game in a plain `while` loop.
It lets every AI act as soon as it can, and fast-forwards time when nobody can act:

```gdscript
func play_out() -> void:
	var guard := 0
	while game.phase != CambioGame.Phase.ENDED and guard < 4000:
		guard += 1
		var acted := false
		... # for each seat: maybe slam, then _ai_turn
		if not acted:
			game.tick(CambioGame.GIVE_TIMEOUT)
			_flush()
	if game.phase != CambioGame.Phase.ENDED:
		game._end_round("Stalled.")
		_flush()
```

Chapter 14 uses it to simulate thousands of runs.

## Check it works

1. Start the game, choose **NEW RUN** and press **PLAY**. The qualifier is a solo table with a TURNS LEFT counter.
2. Play a game to the end. The end panel shows the qualifier total and **CONTINUE** starts game 2.
3. Buy a *Peek Potion* in a shop (or add `Run.s.slots.append("peek_potion")` in the debugger).
   During a game, click USE and then one of your cards: it flips for a moment.
4. Headless: `test_run.gd` → `test_ai_games` and `simulate_runs` must pass.
