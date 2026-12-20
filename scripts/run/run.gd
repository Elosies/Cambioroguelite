extends Node
## Roguelite run. Owns the run state (stage, phase, lives, gold, charms, deck),
## drives local Cambio games against CambioAI opponents and exposes what
## game.gd renders and calls (view, take_events, send_action, game_updated,
## error_message).

signal game_updated
signal error_message(text: String)
signal changed

const SAVE_PATH := "user://run.save"
const PROFILE_PATH := "user://profile.cfg"
const GAME_SCENE := "res://scenes/game.tscn"
const RUN_SCENE := "res://scenes/run.tscn"
const MENU_SCENE := "res://scenes/menu.tscn"
const PLAYER := 0
const PLAYER_NAME := "You"
const BOSS_SEAT := 1

var active := false        # a run is loaded
var in_game := false       # a local game is being played
var s := {}                # the saved run state
var view := {}
var game: CambioGame
var ais := {}              # seat -> CambioAI
var autopilot: CambioAI    # simulations: an AI plays the player seat
var headless := false      # simulations: no scene changes, no delays

var _events: Array = []
var _in_gold_event := false  # gold_gained effects don't trigger gold_gained again
var _rng := RandomNumberGenerator.new()
var _timers := {}
var _slams := {}
var _version := 0
var _seen := {}
var _game_done := false
var _used_items: Array = []
var tutorial := false      # the scripted tutorial game is running (never saved)
var _tut: TutorialScript

const TutorialScript := preload("res://scripts/run/tutorial.gd")

# =========================================================================
# Run lifecycle
# =========================================================================

## Scripted one-round lesson against a teacher AI. Doesn't touch the saved
## run, the profile or `s`.
func start_tutorial() -> void:
	_end_local_game()
	active = false
	tutorial = true
	_tut = TutorialScript.new()
	game = CambioGame.new([PLAYER_NAME, TutorialScript.TEACHER], 1)
	ais.clear()
	ais[TutorialScript.AI] = CambioAI.new(TutorialScript.AI, "cautious", 1.0, [], 1)
	game.start(RunData.tutorial_deck(), true, PLAYER)
	in_game = true
	_game_done = false
	_used_items.clear()
	_events.clear()
	_timers.clear()
	_slams.clear()
	_seen.clear()
	_flush()
	_goto(GAME_SCENE)


func _leave_tutorial() -> void:
	_end_local_game()
	tutorial = false
	_tut = null
	_goto(MENU_SCENE)


func new_run(seed_text: String = "") -> void:
	tutorial = false
	seed_text = seed_text.strip_edges().to_upper()
	if seed_text == "":
		var r := RandomNumberGenerator.new()
		r.randomize()
		const CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
		for i in 6:
			seed_text += CHARS[r.randi_range(0, CHARS.length() - 1)]
	_rng.seed = hash(seed_text)
	var order: Array = []
	for tier in range(1, 4):
		var candidates: Array = []
		for i in range(Content.bosses().size()):
			if Content.bosses()[i].tier == tier:
				candidates.append(i)
		order.append(candidates[_rng.randi_range(0, candidates.size() - 1)])
	_shuffle(order)
	s = {
		"seed_text": seed_text,
		"stage": 1,
		"phase": 0,
		"attempt": 0,
		"lives": RunData.START_LIVES,
		"gold": RunData.START_GOLD,
		"slots": [],
		"deck": CambioGame.standard_deck(),
		"boss_order": order,
		"boss": {},
		"progress": {},
		"shop": {},
		"result": {},
		"screen": "intro",
		"endless": false,
		"won": false,
		"stats": {
			"games": 0, "wins": 0, "matches": 0, "misses": 0, "cambios": 0,
			"gold_earned": 0, "best_score": 999, "bosses": 0, "items_used": 0,
			"bought": 0, "spells": 0, "lives_lost": 0,
		},
	}
	active = true
	_profile_add("runs", 1)
	_setup_stage()
	_goto(RUN_SCENE)


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func load_run() -> bool:
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var data = str_to_var(f.get_as_text())
	if not data is Dictionary or not data.has("stage"):
		return false
	s = data
	tutorial = false
	_rng.seed = hash(s.seed_text)
	_rng.state = s.get("rng_state", _rng.state)
	active = true
	return true


func continue_run() -> void:
	if not load_run():
		error_message.emit("The saved run could not be loaded.")
		return
	if s.screen == "game":
		start_game()
	else:
		_goto(RUN_SCENE)


func save() -> void:
	if tutorial or not active or s.screen == "gameover" or s.get("dead", false):
		return
	s.rng_state = _rng.state
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(var_to_str(s))


func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


## Leave to the menu; the run is saved and a game in progress restarts on continue.
func quit_to_menu() -> void:
	if tutorial:
		_leave_tutorial()
		return
	if in_game:
		s.slots.append_array(_used_items)
		_used_items.clear()
		_end_local_game()
	save()
	active = false
	_goto(MENU_SCENE)


func abandon_run() -> void:
	_end_local_game()
	delete_save()
	_record_profile()
	active = false
	_goto(MENU_SCENE)


func best_stage() -> int:
	var cfg := ConfigFile.new()
	cfg.load(PROFILE_PATH)
	return cfg.get_value("profile", "best_stage", 0)


func profile() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(PROFILE_PATH)
	return {
		"best_stage": cfg.get_value("profile", "best_stage", 0),
		"runs": cfg.get_value("profile", "runs", 0),
		"victories": cfg.get_value("profile", "victories", 0),
	}


# =========================================================================
# Stages and phases
# =========================================================================

func phase_name() -> String:
	return RunData.PHASES[s.phase]


func _setup_stage() -> void:
	s.phase = 0
	s.attempt = 0
	s.boss = _make_boss(s.stage)
	s.stage_mods = pick_stage_mods(s.seed_text, s.stage)
	begin_phase()


## Stage effects for `stage`, derived from the run seed alone (not from `_rng`, so rolling
## them leaves every other random draw of the run untouched). One per stage, never the
## same as the previous stage's.
static func pick_stage_mods(seed_text: String, stage: int) -> Array:
	var ids: Array = Content.ids("stage_mod")
	if ids.is_empty():
		return []
	var i := absi(hash([seed_text, stage, "stage_mod"])) % ids.size()
	if stage > 1 and i == absi(hash([seed_text, stage - 1, "stage_mod"])) % ids.size():
		i = (i + 1) % ids.size()
	return [ids[i]]


func _make_boss(stage: int) -> Dictionary:
	var order: Array = s.boss_order
	var b: Dictionary = Content.bosses()[order[(stage - 1) % order.size()]]
	var cheats: Array = b.get("cheats", [b.get("cheat")]).duplicate()
	var pool: Array = Content.ids("cheat").filter(func(c): return not cheats.has(c) and not Content.def(c).get("signature", false))
	_shuffle(pool)
	for i in RunData.boss_cheat_count(stage) - cheats.size():
		cheats.append(pool[i])
	var title: String = b.name
	if stage > RunData.FINAL_STAGE:
		title += " " + ["II", "III", "IV", "V", "VI", "VII", "VIII", "IX"][mini(stage - RunData.FINAL_STAGE - 1, 7)]
	return {"name": title, "cheats": cheats, "scene": b.get("scene", "")}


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


func qualifier_limit() -> int:
	return int(stat("qualifier_threshold", RunData.qualifier_threshold(s.stage)))


func turn_cap() -> int:
	return int(stat("turn_cap", RunData.turn_cap(s.stage)))


func phase_description() -> String:
	match phase_name():
		"qualifier":
			return "Play 3 solo games. Your combined score must stay at or below %d.\nCalling Cambio ends a solo game instantly. %d turns per game." % [qualifier_limit(), turn_cap()]
		"tourney":
			return "Three elimination rounds against 3 opponents.\nThe highest score at the table is eliminated each round. Survive both. Ties go your way."
		"boss":
			return "Best of 5 against %s. Ties are replayed.\nThe boss cheats - see its tricks below." % s.boss.name
	return ""


func progress_text() -> String:
	var p: Dictionary = s.progress
	match phase_name():
		"qualifier":
			var total := 0
			for x in p.scores:
				total += x
			return "Game %d/%d   total %d / %d" % [mini(p.game + 1, 3), RunData.QUALIFIER_GAMES, total, qualifier_limit()]
		"tourney":
			return "Round %d/%d   %d players left" % [mini(p.round + 1, 3), RunData.TOURNEY_ROUNDS, 4 - p.out.size()]
		"boss":
			return "Best of 5   You %d - %d %s" % [p.wins, p.losses, s.boss.name]
	return ""


# =========================================================================
# Local games
# =========================================================================

func start_game() -> void:
	_end_local_game()
	var names: Array = [PLAYER_NAME]
	var personalities: Array = [""]
	var seat_mods: Array = [_player_mods()]
	var stage: int = s.stage
	var skill := RunData.skill(stage)
	match phase_name():
		"tourney":
			for f in s.progress.field:
				if not s.progress.out.has(f.name):
					names.append(f.name)
					personalities.append(f.personality)
					seat_mods.append({"turn_limit": turn_cap()})
		"boss":
			names.append(s.boss.name)
			personalities.append("shark")
			seat_mods.append(_boss_mods())
	var game_index: int = s.progress.get("game", s.progress.get("round", s.progress.get("games", 0)))
	var seed_val: int = absi(hash([s.seed_text, stage, s.phase, s.attempt, game_index])) + 1
	game = CambioGame.new(names, seed_val, seat_mods, _build_stack(phase_name() == "boss"))
	ais.clear()
	for seat in range(1, names.size()):
		var cheats: Array = s.boss.cheats if phase_name() == "boss" else []
		var sk := skill
		ais[seat] = CambioAI.new(seat, personalities[seat], sk, cheats, seed_val + seat * 7919)
	if autopilot:
		autopilot = CambioAI.new(PLAYER, "shark", autopilot.skill, [], seed_val + 13)
	game.start(s.deck, false, PLAYER)
	_fire("game_start", {"seat": PLAYER, "opponents": names.size() - 1})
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


func _player_mods() -> Dictionary:
	var base := {"turn_limit": turn_cap(), "peeks": CambioGame.INITIAL_PEEKS}
	return _seat_mods(PLAYER, base, phase_name() == "boss")


func _boss_mods() -> Dictionary:
	return _seat_mods(BOSS_SEAT, {"turn_limit": turn_cap()}, true)


## Resolves a run-level stat (economy, thresholds, ...) for the player.
func stat(name: String, base: Variant = 0) -> Variant:
	return _build_stack(false).stat(PLAYER, name, base)


## Registers the effects of the stage effects, owned charms and (when `with_boss`) the
## boss cheats. Single place where later sources (synergies) hook in.
func _build_stack(with_boss: bool) -> EffectStack:
	var stack := EffectStack.new()
	for src: Array in _effect_sources(with_boss):
		stack.add_source(src[0], Content.def(src[1]).get("effects", []), src[1])
	return stack


func _effect_sources(with_boss: bool) -> Array:
	var sources: Array = []
	for id: String in s.get("stage_mods", []):
		sources.append([PLAYER, id])
	for id: String in s.get("slots", []):
		sources.append([PLAYER, id])
	if with_boss:
		for id: String in s.boss.cheats:
			sources.append([BOSS_SEAT, id])
	return sources


## Seat mods = `base` plus every stat touched by an effect of the owned charms
## and (when `with_boss`) the boss cheats, resolved through the EffectStack.
func _seat_mods(seat: int, base: Dictionary, with_boss: bool) -> Dictionary:
	var stack := _build_stack(with_boss)
	var touched := {}
	for src: Array in _effect_sources(with_boss):
		for e: Dictionary in Content.def(src[1]).get("effects", []):
			var target: String = e.get("target", EffectStack.TARGET_SELF)
			var hits: bool = target == EffectStack.TARGET_ALL \
				or (target == EffectStack.TARGET_SELF) == (src[0] == seat)
			if hits and CambioGame.DEFAULT_MODS.has(e.get("stat", "")):
				touched[e.stat] = true
	var m := base.duplicate()
	for name: String in touched:
		m[name] = stack.stat(seat, name, m.get(name, CambioGame.DEFAULT_MODS[name]))
	return m


func send_action(action: String, card_id: int = -1) -> void:
	if not in_game or game == null:
		return
	if tutorial:
		var why := _tut.reject(game, action, card_id)
		if why != "":
			error_message.emit(why)
			return
	var err := game.apply(PLAYER, action, card_id)
	if err != "":
		error_message.emit(err)
	elif tutorial:
		_tut.advance_player()
	_version += 1
	_flush()


func take_events() -> Array:
	var out := _events
	_events = []
	return out


## Uses the consumable in slot `index` during a game. Returns "" or an error.
func use_item(index: int) -> String:
	if tutorial:
		return "No items in the tutorial."
	if not in_game or game == null or game.phase == CambioGame.Phase.ENDED:
		return "You can only use items during a game."
	if index < 0 or index >= s.slots.size():
		return "No such item."
	var id: String = s.slots[index]
	var ctx := {"seat": PLAYER, "opponents": game.seat_count() - 1, "turn_limit": game.turn_limit(PLAYER)}
	var effects: Array = _item_effects(id, "use")
	if effects.is_empty():
		return "That isn't usable."
	for e: Dictionary in effects:
		if not Triggers.holds(e.get("if", ""), ctx, _build_stack(false), PLAYER):
			return e.get("fail", "That isn't usable.")
	_fire_item(id, "use", ctx)
	s.slots.remove_at(index)
	_used_items.append(id)
	s.stats.items_used += 1
	_version += 1
	_flush()
	return ""


## Called from the end-of-game panel.
func continue_after_game() -> void:
	if game == null or game.phase != CambioGame.Phase.ENDED:
		return
	if tutorial:
		_leave_tutorial()
		return
	if s.screen == "game":
		start_game()
	else:
		_end_local_game()
		_goto(RUN_SCENE)


func _end_local_game() -> void:
	in_game = false
	game = null
	ais.clear()
	view = {}


func _process(delta: float) -> void:
	if not in_game or game == null or headless or game.phase == CambioGame.Phase.ENDED:
		return
	# The tutorial has no give timeout and the Teacher only moves on its scripted turns.
	if tutorial and not _tut.is_ai_step():
		return
	if not tutorial:
		game.tick(delta)
	for seat in ais:
		_drive(seat, ais[seat], delta)
		if game.phase == CambioGame.Phase.ENDED:
			break
	if autopilot and game.phase != CambioGame.Phase.ENDED:
		_drive(PLAYER, autopilot, delta)
	if not game.events.is_empty():
		_flush()


func _drive(seat: int, ai: CambioAI, delta: float) -> void:
	# Slams run on their own reaction timer, independent of turns.
	if not tutorial and game.match_open and not game.discard.is_empty():
		var top: int = game.discard.back()
		var sl: Dictionary = _slams.get(seat, {})
		if sl.get("top", -1) != top:
			_slams[seat] = {"top": top, "card": ai.match_choice(game), "time": ai.reaction_time()}
		elif sl.card != -1:
			sl.time -= delta
			if sl.time <= 0.0:
				var card: int = sl.card
				sl.card = -1
				if game.find_owner(card) != -1:
					_act(seat, "match", card)
					return
	if _seen.get(seat, -1) != _version:
		_seen[seat] = _version
		_timers[seat] = ai.think_time()
	_timers[seat] = _timers.get(seat, 0.0) - delta
	if _timers[seat] > 0.0:
		return
	_timers[seat] = 0.25
	_ai_turn(seat, ai)


func _ai_turn(seat: int, ai: CambioAI) -> bool:
	var pp := ai.pickpocket_choice(game, PLAYER)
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
	if err != "" and action != "match":
		_fallback(seat)
	_version += 1
	_flush()


## Keeps the table moving if an AI decision turns out to be illegal.
func _fallback(seat: int) -> void:
	if game.pending_gives.has(seat):
		game.give_card(seat, game._givable(seat)[0])
		return
	if game.phase == CambioGame.Phase.PEEK and game.peeks_left[seat] > 0:
		game.peek_initial(seat, game._cards_of(seat)[0])
		return
	if game.phase != CambioGame.Phase.PLAY or game.current != seat:
		return
	match game.turn_state:
		CambioGame.Turn.AWAIT_DRAW:
			game.draw_deck(seat)
		CambioGame.Turn.HOLDING_DECK:
			game.discard_held(seat)
		CambioGame.Turn.HOLDING_DISCARD:
			game.swap_held(seat, game._swappable(seat)[0])
		_:
			game.skip_ability(seat)


## Simulations: plays the current game to the end without timers.
func play_out() -> void:
	var guard := 0
	while game.phase != CambioGame.Phase.ENDED and guard < 4000:
		guard += 1
		var acted := false
		var seats: Array = ais.keys()
		if autopilot:
			seats.append(PLAYER)
		for seat in seats:
			var ai: CambioAI = ais[seat] if ais.has(seat) else autopilot
			if game.match_open and not game.discard.is_empty():
				var top: int = game.discard.back()
				if _slams.get(seat, -1) != top:
					_slams[seat] = top
					var card := ai.match_choice(game)
					if card != -1:
						_act(seat, "match", card)
						acted = true
			if game.phase == CambioGame.Phase.ENDED:
				break
			if _ai_turn(seat, ai):
				acted = true
			if game.phase == CambioGame.Phase.ENDED:
				break
		if not acted:
			game.tick(CambioGame.GIVE_TIMEOUT)
			_flush()
	if game.phase != CambioGame.Phase.ENDED:
		game._end_round("Stalled.")
		_flush()


func _flush() -> void:
	if game == null:
		return
	for e in game.take_events():
		if not tutorial:
			_track(e)
		if e.type == "reveal":
			for seat in ais:
				if e.to == -1 or e.to == seat:
					ais[seat].remember(e.card, e.rank, e.suit)
			if autopilot and (e.to == -1 or e.to == PLAYER):
				autopilot.remember(e.card, e.rank, e.suit)
		if e.to == -1 or e.to == PLAYER:
			_events.append(e)
	if tutorial:
		_tut.update(game)
	if game.phase == CambioGame.Phase.ENDED and not _game_done:
		_game_done = true
		if not tutorial:
			_on_game_end()
	view = _build_view()
	game_updated.emit()


func _track(e: Dictionary) -> void:
	match e.type:
		"match":
			if e.seat == PLAYER:
				if e.ok:
					s.stats.matches += 1
				else:
					s.stats.misses += 1
		"cambio":
			if e.seat == PLAYER:
				s.stats.cambios += 1
		"effect":
			_run_action({"effect": e, "owner": e.owner, "source": e.source}, {"seat": e.seat})


func _build_view() -> Dictionary:
	var v := game.view_for(PLAYER)
	if tutorial:
		return _tutorial_view(v)
	var totals := _seat_totals()
	for i in v.seats.size():
		v.seats[i]["total"] = totals[i] if i < totals.size() else 0
	v["owner_seat"] = -1
	v["run"] = run_info()
	return v


func _tutorial_view(v: Dictionary) -> Dictionary:
	for seat in v.seats:
		seat["total"] = 0
	v["owner_seat"] = -1
	var run := {"total_label": "", "boss_seat": -1}
	if game.phase == CambioGame.Phase.ENDED:
		var won: bool = game.winners().has(PLAYER)
		run["summary"] = {
			"title": "TUTORIAL COMPLETE" if won else "TUTORIAL OVER",
			"passed": won,
			"lines": [
				"You finish on %d points, the Teacher on %d - it's still holding your red King." % [game.scores[PLAYER], game.scores[TutorialScript.AI]],
				"Lowest score wins. Peek, match, steal and call Cambio at the right time.",
				"Ready? Start a real run from SINGLEPLAYER.",
			],
		}
	v["run"] = run
	v["tutorial"] = _tut.view(game)
	return v


func _seat_totals() -> Array:
	var out: Array = []
	for i in game.seat_count():
		out.append(0)
	match phase_name():
		"qualifier":
			for x in s.progress.scores:
				out[0] += x
		"boss":
			out[0] = s.progress.wins
			if out.size() > 1:
				out[1] = s.progress.losses
	return out


## Extra HUD info for game.gd.
func run_info() -> Dictionary:
	var items: Array = []
	var charms: Array = []
	for i in s.slots.size():
		var d: Dictionary = Content.def(s.slots[i])
		if d.kind == "item":
			items.append({"index": i, "name": d.name, "desc": d.desc})
		else:
			charms.append(d.name)
	return {
		"stage": s.stage,
		"phase": RunData.PHASE_TITLES[phase_name()],
		"lives": s.lives,
		"gold": s.gold,
		"items": items,
		"charms": charms,
		"progress": progress_text(),
		"boss_seat": 1 if phase_name() == "boss" else -1,
		"boss_scene": s.boss.get("scene", "") if phase_name() == "boss" else "",
		"total_label": {"qualifier": "total", "tourney": "", "boss": "wins"}[phase_name()],
		"summary": s.get("last_game", {}),
	}


# =========================================================================
# Results
# =========================================================================

func _on_game_end() -> void:
	var st: Dictionary = s.stats
	st.games += 1
	var mine: int = game.scores[PLAYER]
	st.best_score = mini(st.best_score, mine)
	if game.seat_count() > 1 and game.winners().has(PLAYER):
		st.wins += 1
	var lines: Array = []
	var gains := {}
	# game_end fires once for the stack (charms) and once for every card still in a hand (its spell).
	_fire("game_end", {"seat": PLAYER, "gains": gains})
	for seat in game.seat_count():
		for id in game._cards_of(seat):
			var ctx := {"seat": seat, "holder": seat, "gains": gains, "card": id, "card_owner": game.cards[id].get("owner", -1)}
			Triggers.fire("game_end", ctx, null, _run_action, game._spell(id))
	for label: String in gains:
		lines.append("%s: +$%d" % [label, gains[label]])
	var p: Dictionary = s.progress
	var done := false
	var passed := false
	var title := ""
	match phase_name():
		"qualifier":
			p.scores.append(mine)
			p.unused += maxi(0, game.turns_left(PLAYER))
			p.game += 1
			var total := 0
			for x in p.scores:
				total += x
			title = "GAME %d: %d POINTS" % [p.game, mine]
			lines.append("Qualifier total: %d / %d" % [total, qualifier_limit()])
			if total > qualifier_limit():
				done = true
				lines.append("Over the threshold - you didn't qualify.")
			elif p.game >= RunData.QUALIFIER_GAMES:
				done = true
				passed = true
				lines.append("Qualified!")
			else:
				lines.append("%d points of room left for %d more game(s)." % [qualifier_limit() - total, RunData.QUALIFIER_GAMES - p.game])
		"tourney":
			var high: int = game.scores.max()
			var tied: Array = []
			for seat in game.seat_count():
				if game.scores[seat] == high:
					tied.append(seat)
			if game.scores.min() == mine:
				p.best += 1
			p.round += 1
			if tied == [PLAYER]:
				done = true
				title = "ELIMINATED"
				lines.append("You had the highest score (%d)." % mine)
			else:
				tied.erase(PLAYER)
				var out: int = tied[_rng.randi_range(0, tied.size() - 1)]
				p.out.append(game.names[out])
				title = "%s IS ELIMINATED" % game.names[out].to_upper()
				lines.append("%s had the highest score (%d). You scored %d." % [game.names[out], high, mine])
				if p.round >= RunData.TOURNEY_ROUNDS:
					done = true
					passed = true
					lines.append("You survived the tourney!")
				else:
					lines.append("Next round: %d players." % (game.seat_count() - 1))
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
			lines.append("Series: You %d - %d %s" % [p.wins, p.losses, s.boss.name])
			if p.wins >= RunData.BOSS_WINS:
				done = true
				passed = true
			elif p.losses >= RunData.BOSS_WINS:
				done = true
			elif p.games >= RunData.BOSS_MAX_GAMES:
				done = true
				passed = p.wins > p.losses
	s.last_game = {"title": title, "lines": lines, "done": done, "passed": passed}
	if done:
		_finish_phase(passed)
	else:
		s.screen = "game"
		save()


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
				var margin := clampi((qualifier_limit() - total) / 4, 0, 5)
				var turns := mini(3, s.progress.unused / 2)
				reward = 4 + margin + turns
				lines.append("Qualified: $4   margin bonus: $%d   unused turns: $%d" % [margin, turns])
			"tourney":
				reward = 5 + s.progress.best
				lines.append("Survived: $5   lowest score bonus: $%d" % s.progress.best)
			"boss":
				reward = 8 + s.stage
				s.stats.bosses += 1
				lines.append("Boss defeated: $%d" % reward)
		var bonus := int(stat("phase_reward_bonus", 0))
		if bonus > 0:
			reward += bonus
			var stk := _build_stack(false)
			for id: String in s.slots:
				for e: Dictionary in Content.def(id).get("effects", []):
					if e.get("stat") == "phase_reward_bonus" and e.op == "add":
						var shown := stk.effect_value(PLAYER, e)
						if shown > 0:
							lines.append("%s: +$%d" % [Content.def(id).name, shown])
		_earn(reward)
		title = "%s CLEARED" % RunData.PHASE_TITLES[phase_name()]
		s.result = {"passed": true, "title": title, "lines": lines, "reward": reward, "gameover": false}
	else:
		title = "%s FAILED" % RunData.PHASE_TITLES[phase_name()]
		var gameover := false
		var loss := {"seat": PLAYER, "prevented": false, "lines": lines}
		Triggers.fire("life_lost", loss, _build_stack(phase_name() == "boss"), _run_action)
		if not loss.prevented:
			s.lives -= 1
			s.stats.lives_lost += 1
			lines.append("You lose a life. %d left." % s.lives)
			gameover = s.lives <= 0
		lines.append("Game over." if gameover else "You must replay this phase.")
		s.result = {"passed": false, "title": title, "lines": lines, "reward": 0, "gameover": gameover}
	s.screen = "result"
	if s.result.gameover:
		s.dead = true
		_record_profile()
		delete_save()
	else:
		save()


## From the result screen.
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
			open_shop()
			return
	else:
		s.attempt += 1
		begin_phase()
		return
	changed.emit()


func choose_endless() -> void:
	s.endless = true
	open_shop()


func end_run() -> void:
	_game_over()
	changed.emit()


func _game_over() -> void:
	s.screen = "gameover"
	_record_profile()
	delete_save()


func _record_profile() -> void:
	var cfg := ConfigFile.new()
	cfg.load(PROFILE_PATH)
	cfg.set_value("profile", "best_stage", maxi(cfg.get_value("profile", "best_stage", 0), s.get("stage", 0)))
	if not headless:
		cfg.save(PROFILE_PATH)


func _profile_add(key: String, amount: int) -> void:
	if headless:
		return
	var cfg := ConfigFile.new()
	cfg.load(PROFILE_PATH)
	cfg.set_value("profile", key, cfg.get_value("profile", key, 0) + amount)
	cfg.save(PROFILE_PATH)


# =========================================================================
# Shops
# =========================================================================

func has_charm(id: String) -> bool:
	return s.get("slots", []).has(id)


func interest_cap() -> int:
	return int(stat("interest_cap", 5))


func open_shop() -> void:
	var interest := mini(interest_cap(), s.gold / 5)
	_earn(interest)
	s.shop = {"kind": "shop", "offers": _roll_offers("shop"), "rerolls": 0, "removals": s.shop.get("removals", 0), "interest": interest}
	s.screen = "shop"
	save()
	changed.emit()


func open_market() -> void:
	s.shop = {"kind": "market", "offers": _roll_offers("market"), "rerolls": 0, "removals": s.shop.get("removals", 0), "interest": 0}
	s.screen = "market"
	save()
	changed.emit()


func leave_shop() -> void:
	if s.screen == "shop":
		if phase_name() == "boss":
			open_market()
		else:
			s.phase += 1
			s.attempt = 0
			begin_phase()
	elif s.screen == "market":
		s.stage += 1
		_record_profile()
		_setup_stage()


func price(offer: Dictionary) -> int:
	return maxi(1, int(offer.price) - int(stat("shop_discount", 0)))


func reroll_cost() -> int:
	return (3 if s.shop.kind == "market" else 2) + s.shop.rerolls


func removal_cost() -> int:
	return 3 + s.shop.get("removals", 0)


func reroll() -> String:
	var cost := reroll_cost()
	if s.gold < cost:
		return "Not enough gold."
	s.gold -= cost
	s.shop.rerolls += 1
	s.shop.offers = _roll_offers(s.shop.kind)
	save()
	changed.emit()
	return ""


## `target` is a deck index (spell offers only).
func buy(index: int, target: int = -1) -> String:
	var offers: Array = s.shop.offers
	if index < 0 or index >= offers.size():
		return "No such offer."
	var o: Dictionary = offers[index]
	if o.sold:
		return "Already sold."
	var cost := price(o)
	if s.gold < cost:
		return "Not enough gold."
	match o.type:
		"item":
			var d: Dictionary = Content.def(o.id)
			if d.kind == "instant":
				_fire_item(o.id, "purchase", {"seat": PLAYER})
			else:
				if s.slots.size() >= RunData.MAX_SLOTS:
					return "All %d slots are full. Sell something first." % RunData.MAX_SLOTS
				if d.kind == "charm" and has_charm(o.id):
					return "You already have that charm."
				s.slots.append(o.id)
		"card":
			s.deck.append(o.card.duplicate())
		"spell":
			if target < 0 or target >= s.deck.size():
				return "Pick a card for the spell."
			if s.deck[target].spell != "":
				return "That card already carries a spell."
			s.deck[target].spell = o.id
			s.stats.spells += 1
	s.gold -= cost
	o.sold = true
	s.stats.bought += 1
	save()
	changed.emit()
	return ""


func sell_value(slot: int) -> int:
	return maxi(1, int(Content.def(s.slots[slot]).price) / 2)


func sell(slot: int) -> String:
	if slot < 0 or slot >= s.slots.size():
		return "Nothing there."
	s.gold += sell_value(slot)
	s.slots.remove_at(slot)
	save()
	changed.emit()
	return ""


func remove_card(index: int) -> String:
	if s.deck.size() <= RunData.MIN_DECK:
		return "Your deck can't go below %d cards." % RunData.MIN_DECK
	if index < 0 or index >= s.deck.size():
		return "No such card."
	var cost := removal_cost()
	if s.gold < cost:
		return "Not enough gold."
	s.gold -= cost
	s.shop.removals = s.shop.get("removals", 0) + 1
	s.deck.remove_at(index)
	save()
	changed.emit()
	return ""


func _roll_offers(kind: String) -> Array:
	var out: Array = []
	if kind == "shop":
		for i in 2:
			out.append(_item_offer(RunData.rarity_roll(_rng, s.stage), out))
		for i in 2:
			var c := {"rank": _rng.randi_range(1, 13), "suit": _rng.randi_range(0, 3), "spell": ""}
			out.append({"type": "card", "card": c, "price": _card_price(c), "sold": false})
	else:
		var spells: Array = Content.ids("spell")
		_shuffle(spells)
		for i in 3:
			var sp: Dictionary = Content.def(spells[i])
			out.append({"type": "spell", "id": spells[i], "price": sp.price, "sold": false})
		var special := _special_card()
		out.append({"type": "card", "card": special, "price": _card_price(special) + (3 if special.spell != "" else 0), "sold": false})
		out.append(_item_offer("legendary" if _rng.randf() < 0.35 else "rare", out))
	return out


func _item_offer(rarity: String, taken: Array) -> Dictionary:
	var pool: Array = []
	for id in Content.shop_ids():
		var d: Dictionary = Content.def(id)
		if d.rarity != rarity or (d.kind == "charm" and has_charm(id)):
			continue
		if taken.any(func(o): return o.get("id", "") == id):
			continue
		pool.append(id)
	if pool.is_empty() and rarity != "common":
		return _item_offer("common", taken)
	var id: String = pool[_rng.randi_range(0, pool.size() - 1)]
	return {"type": "item", "id": id, "price": Content.def(id).price, "sold": false}


func _special_card() -> Dictionary:
	var roll := _rng.randf()
	if roll < 0.4:
		return {"rank": 13, "suit": [0, 3][_rng.randi_range(0, 1)], "spell": ""}
	var spells: Array = Content.ids("spell")
	return {"rank": _rng.randi_range(1, 4), "suit": _rng.randi_range(0, 3), "spell": spells[_rng.randi_range(0, spells.size() - 1)]}


func _card_price(c: Dictionary) -> int:
	var v := CambioGame.point_value(c.rank, c.suit)
	if v < 0:
		return 5
	if v <= 2:
		return 4
	if v <= 5:
		return 3
	return 2


# =========================================================================
# Helpers
# =========================================================================

func _earn(amount: int) -> void:
	if amount > 0:
		amount = int(stat("gold_gain", amount))
	s.gold += amount
	s.stats.gold_earned += amount
	if amount > 0 and not _in_gold_event:
		_in_gold_event = true
		_fire("gold_gained", {"seat": PLAYER, "amount": amount})
		_in_gold_event = false


## Fires a run-level trigger event against the current charms/cheats.
func _fire(on: String, ctx: Dictionary) -> void:
	Triggers.fire(on, ctx, _build_stack(phase_name() == "boss"), _run_action)


## The effects of item/instant `id` that react to event `on` ("use", "purchase").
func _item_effects(id: String, on: String) -> Array:
	return Content.def(id).get("effects", []).filter(func(e: Dictionary) -> bool: return e.get("on") == on)


## Fires `on` for the effects of one item only (not the rest of the stack).
func _fire_item(id: String, on: String, ctx: Dictionary) -> void:
	var stack := EffectStack.new()
	stack.add_source(PLAYER, Content.def(id).get("effects", []), id)
	Triggers.fire(on, ctx, stack, _run_action)


## Executes one trigger action that affects the run (gold, lives, the board at game start).
func _run_action(entry: Dictionary, ctx: Dictionary) -> void:
	var e: Dictionary = entry.effect
	var source: String = entry.get("source", "")
	var name: String = Content.def(source).get("name", source) if Content.has_id(source) else source
	match e.get("do", ""):
		"gain_life":
			s.lives += int(e.get("value", 1))
		"grant_peek":
			game.grant_peek(PLAYER, e.mode)
			game.events.append({"to": -1, "type": "log", "text": e.text})
		"add_turns":
			game.add_turns(PLAYER, int(e.get("value", 0)))
		"gain_gold":
			var value := int(e.get("value", 0))
			if e.has("per"):
				value *= _build_stack(phase_name() == "boss").per_count(int(entry.get("owner", PLAYER)), e.per)
			var gained := int(stat("gold_gain", value)) if value > 0 else value
			_earn(value)
			if ctx.has("gains"):
				var label: String = e.get("label", name)
				ctx.gains[label] = int(ctx.gains.get(label, 0)) + gained
			elif e.has("text"):
				_events.append({"to": -1, "type": "log", "text": e.text.format({"source": name, "value": value})})
		"reveal_random_opponent_card":
			var pool: Array = []
			for seat in range(1, game.seat_count()):
				pool.append_array(game._cards_of(seat))
			if not pool.is_empty():
				game.reveal_card(pool[_rng.randi_range(0, pool.size() - 1)], PLAYER)
		"prevent_life_loss":
			ctx["prevented"] = true
			if e.get("consume", false):
				s.slots.erase(source)
			if e.has("text"):
				ctx.lines.append(e.text.format({"source": name}))
		_:
			push_error("Run: unknown trigger action '%s'" % e.get("do", ""))


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _goto(path: String) -> void:
	if headless:
		return
	get_tree().change_scene_to_file.call_deferred(path)
