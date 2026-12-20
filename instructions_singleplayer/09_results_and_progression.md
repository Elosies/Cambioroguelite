# Chapter 9 — Results and Progression (the `Run` autoload, part 3)

Matches file: `scripts/run/run.gd`, the "Results" section (`_on_game_end` … `_profile_add`)

When a game ends, `_flush` calls `_on_game_end()` once (Chapter 8.4). Two questions must be answered:
1. **Is the phase done?** If so, did you pass?
2. If done → `_finish_phase(passed)`: pay a reward or take a life.

```mermaid
flowchart TD
  E[game ended] --> O[_on_game_end]
  O -->|phase not done| G[screen = game<br/>CONTINUE -> next game]
  O -->|phase done| F[_finish_phase passed?]
  F -->|yes| R1[reward gold<br/>screen = result]
  F -->|no, life_lost prevented| R2[prevent_life_loss: burn phoenix<br/>retry]
  F -->|no| R3[lives -1]
  R3 -->|lives > 0| R2b[retry phase]
  R3 -->|lives = 0| D[game over<br/>delete save]
  R1 --> C[result_continue]
  C -->|stage 8 boss| V[victory]
  C -->|else| S[open_shop]
```

## 9.1 `_on_game_end`: one `match` per phase

The function starts with stats and the `game_end` event, which lets charms and spells pay in every phase (the *golden* spell is just a `game_end` effect with `gain_gold`):

```gdscript
func _on_game_end() -> void:
	var st: Dictionary = s.stats
	st.games += 1
	var mine: int = game.scores[PLAYER]
	st.best_score = mini(st.best_score, mine)
	if game.seat_count() > 1 and game.winners().has(PLAYER):
		st.wins += 1
	var lines: Array = []                       # text for the end panel
	var gains := {}                             # label -> gold, collected by gain_gold effects
	_fire("game_end", {"seat": PLAYER, "gains": gains})          # charms
	for seat in game.seat_count():
		for id in game._cards_of(seat):                          # the spell of every card still in a hand
			var ctx := {"seat": seat, "holder": seat, "gains": gains, "card": id, "card_owner": game.cards[id].get("owner", -1)}
			Triggers.fire("game_end", ctx, null, _run_action, game._spell(id))
	for label: String in gains:
		lines.append("%s: +$%d" % [label, gains[label]])
	var p: Dictionary = s.progress
	var done := false
	var passed := false
	var title := ""
	match phase_name():
		...
```

### Qualifier: stay under the threshold over 3 games

```gdscript
		"qualifier":
			p.scores.append(mine)
			p.unused += maxi(0, game.turns_left(PLAYER))     # unused turns pay a bonus later
			p.game += 1
			var total := 0
			for x in p.scores:
				total += x
			title = "GAME %d: %d POINTS" % [p.game, mine]
			lines.append("Qualifier total: %d / %d" % [total, qualifier_limit()])
			if total > qualifier_limit():
				done = true                                  # fail early: no point in playing on
				lines.append("Over the threshold - you didn't qualify.")
			elif p.game >= RunData.QUALIFIER_GAMES:
				done = true
				passed = true
				lines.append("Qualified!")
			else:
				lines.append("%d points of room left for %d more game(s)." % [qualifier_limit() - total, RunData.QUALIFIER_GAMES - p.game])
```

### Tourney: the highest score is eliminated

```gdscript
		"tourney":
			var high: int = game.scores.max()
			var tied: Array = []
			for seat in game.seat_count():
				if game.scores[seat] == high:
					tied.append(seat)
			if game.scores.min() == mine:
				p.best += 1                                   # bonus gold for the lowest score
			p.round += 1
			if tied == [PLAYER]:                              # ONLY you are highest: out
				done = true
				title = "ELIMINATED"
				lines.append("You had the highest score (%d)." % mine)
			else:                                             # ties go your way
				tied.erase(PLAYER)
				var out: int = tied[_rng.randi_range(0, tied.size() - 1)]
				p.out.append(game.names[out])
				title = "%s IS ELIMINATED" % game.names[out].to_upper()
				...
				if p.round >= RunData.TOURNEY_ROUNDS:
					done = true
					passed = true
```

Round 1 has 4 players and round 2 has 3. `start_game` skips names that are in `p.out` (Chapter 8.1).

### Boss: best of 5, ties replayed

```gdscript
		"boss":
			var theirs: int = game.scores[1]
			p.games += 1
			if mine < theirs:
				p.wins += 1
				title = "YOU WIN THIS GAME"
			elif mine > theirs:
				p.losses += 1
				title = "%s WINS THIS GAME" % s.boss.name.to_upper()
			else:
				title = "TIE - REPLAY"
			if p.wins >= RunData.BOSS_WINS:
				done = true
				passed = true
			elif p.losses >= RunData.BOSS_WINS:
				done = true
			elif p.games >= RunData.BOSS_MAX_GAMES:          # endless tie safety
				done = true
				passed = p.wins > p.losses
```

Finally:

```gdscript
	s.last_game = {"title": title, "lines": lines, "done": done, "passed": passed}   # shown by the end panel
	if done:
		_finish_phase(passed)
	else:
		s.screen = "game"
		save()
```

> **Adding a fourth phase** (e.g. "gauntlet"): add it to `RunData.PHASES`/`PHASE_TITLES`,
> add a progress dict in `begin_phase` (7.5), the seats in `start_game` (8.1), a branch here,
> and a reward in `_finish_phase`. Each phase is one `match` branch in each of those four places.

## 9.2 `_finish_phase`: rewards and lives

```gdscript
func _finish_phase(passed: bool) -> void:
	var lines: Array = []
	var title := ""
	if passed:
		var reward := 0
		match phase_name():
			"qualifier":
				var total := 0
				for x in s.progress.scores:
					total += x
				var margin := clampi((qualifier_limit() - total) / 4, 0, 5)  # $1 per 4 points of room
				var turns := mini(3, s.progress.unused / 2)                  # $1 per 2 unused turns
				reward = 4 + margin + turns
			"tourney":
				reward = 5 + s.progress.best
			"boss":
				reward = 8 + s.stage
				s.stats.bosses += 1
		var bonus := int(stat("phase_reward_bonus", 0))   # Golden Touch, Ledger, ... (Ch. 5.7)
		if bonus > 0:
			reward += bonus                                  # (the real code also lists each charm's share in `lines`)
		_earn(reward)                                        # applies `gold_gain` and fires `gold_gained`
		title = "%s CLEARED" % RunData.PHASE_TITLES[phase_name()]
		s.result = {"passed": true, "title": title, "lines": lines, "reward": reward, "gameover": false}
	else:
		title = "%s FAILED" % RunData.PHASE_TITLES[phase_name()]
		var gameover := false
		var loss := {"seat": PLAYER, "prevented": false, "lines": lines}
		Triggers.fire("life_lost", loss, _build_stack(phase_name() == "boss"), _run_action)   # Phoenix: prevent_life_loss
		if not loss.prevented:
			s.lives -= 1
			s.stats.lives_lost += 1
			gameover = s.lives <= 0
		s.result = {"passed": false, "title": title, "lines": lines, "reward": 0, "gameover": gameover}
	s.screen = "result"
	if s.result.gameover:
		s.dead = true
		_record_profile()
		delete_save()             # roguelite: death is permanent
	else:
		save()
```

**Rewards for playing well.** Qualifying with room to spare, or finishing quickly, pays more.
This makes "call Cambio early" a real decision and not just safety.

> Note: `(qualifier_limit() - total) / 4` is **integer division**, because both sides are `int`.
> GDScript gives you `//`-style behaviour with `/` on ints (and warns about it). Use `/ 4.0` if you want a float.

## 9.3 `result_continue`: where to go next

```gdscript
func result_continue() -> void:
	_end_local_game()
	if s.result.gameover:
		s.screen = "gameover"
		active = false
	elif s.result.passed:
		if phase_name() == "boss" and s.stage == RunData.FINAL_STAGE and not s.endless:
			s.won = true
			s.screen = "victory"
			_profile_add("victories", 1)
			_record_profile()
			save()
		else:
			open_shop()                 # Chapter 10
			return
	else:
		s.attempt += 1                  # new attempt -> new seeds -> new deals
		begin_phase()
		return
	changed.emit()


func choose_endless() -> void:          # the victory screen's "KEEP GOING" button
	s.endless = true
	open_shop()
```

`s.attempt` is part of the game seed (8.1). A retry therefore gives **different** deals.
Otherwise the player could memorise the cards.

## 9.4 How difficulty rises

Nothing here hard-codes difficulty. Each new stage reads the curve from `RunData` (Chapter 5):

| Gets harder | Via |
|---|---|
| AI memory and speed | `RunData.skill(stage)` → `CambioAI.skill` |
| Fewer turns | `RunData.turn_cap(stage)` |
| Lower qualifier limit | `RunData.qualifier_threshold(stage)` |
| More boss cheats | `RunData.boss_cheat_count(stage)` (drawn from `Content.ids("cheat")`) |
| Stage effects | one `stage_mod` per stage (`Run.pick_stage_mods`, Chapter 5.3) |
| Better shop items (good for you) | `RunData.rarity_roll(rng, stage)` |

## Check it works

```gdscript
extends SceneTree
func _init() -> void:
	var run = load("res://scripts/run/run.gd").new()
	run.headless = true
	root.add_child(run)
	run.new_run("RESULTS")
	run.autopilot = CambioAI.new(0, "shark", 0.9, [], 1)
	for i in 3:
		if run.s.screen != "game" and run.s.screen != "intro":
			break
		run.start_game()
		run.play_out()
		print(run.s.last_game.title, "  ", run.s.last_game.lines)
	print("screen: ", run.s.screen, "  result: ", run.s.get("result", {}))
	run.delete_save()     # headless still writes user://run.save; clean up
	quit()
```

You should see up to three `GAME n: x POINTS` lines and then `screen: result` with a reward or a lost life.
(With `headless = true` the profile is not written, but the run save is, so the script deletes it.)
