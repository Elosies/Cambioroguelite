extends SceneTree
## Singleplayer tests: new rule modifiers/spells plus headless roguelite run
## simulations (an AI plays the player seat).
##   godot --headless --path . --script res://tests/test_run.gd [-- --runs=20 --verbose]
## The "safety net" tests pin the current behaviour of every charm, item, boss
## cheat and spell plus a fixed-seed simulate_runs snapshot, so refactors can
## be shown to be behaviour-neutral. After an intended balance change, print
## the new snapshot with `-- --snapshot` and paste it into SNAPSHOT.

const G := preload("res://scripts/core/cambio_game.gd")
const RUN_SCRIPT := preload("res://scripts/run/run.gd")

## Player mods each mod-changing charm adds on top of the base mods.
const CHARM_MODS := {
	"hourglass": {"turn_limit": 10},
	"third_eye": {"peeks": 3},
	"oracle": {"peeks": 99},
	"iron_gut": {"no_penalty": true},
	"lead_weight": {"score_offset": -2},
	"cold_hands": {"red_king": 10},
}
const NON_MOD_SLOTS := ["double_agent", "midas", "sticky_fingers", "piggy_bank", "coupon", "second_wind", "golden_touch", "spyglass", "phoenix", "peek_potion", "opera_glass", "sand_timer", "loose_change", "ledger", "informant"]
## Boss cheats that change the boss seat's mods (stage 1: turn cap 8).
const BOSS_MODS := {
	"overtime": {"turn_limit": 10},
	"short_hand": {"hand_size": 3, "peeks": 1, "turn_limit": 6},
	"xray": {"peeks": 3},
	"slippery": {"no_penalty": true},
	"crooked": {"score_offset": -1},
}
## Boss cheats that change the player's mods during the boss phase.
const PLAYER_VS_BOSS_MODS := {
	"blindfold": {"peeks": 1},
	"heavy_crown": {"red_king": 30},
}
## Cheats handled in CambioAI, as scoring hooks or not at all in the mods.
const NO_MOD_CHEATS := ["marked_deck", "pickpocket", "quick_hands", "heart_seal", "heartbreak"]

const SNAPSHOT_RUNS := 8
## simulate_runs(SNAPSHOT_RUNS) with seeds SIM0.. - tied to Godot's RNG and hash.
const SNAPSHOT := [
	"SIM0: stage=1 won=false lives=0 gold=4 slots=[] deck=52 stats={ \"games\": 3, \"wins\": 0, \"matches\": 0, \"misses\": 1, \"cambios\": 0, \"gold_earned\": 0, \"best_score\": 8, \"bosses\": 0, \"items_used\": 0, \"bought\": 0, \"spells\": 0, \"lives_lost\": 1 }",
	"SIM1: stage=3 won=false lives=0 gold=58 slots=[\"lead_weight\", \"hourglass\", \"loose_change\", \"sticky_fingers\", \"third_eye\"] deck=54 stats={ \"games\": 28, \"wins\": 12, \"matches\": 21, \"misses\": 0, \"cambios\": 17, \"gold_earned\": 128, \"best_score\": 0, \"bosses\": 2, \"items_used\": 0, \"bought\": 13, \"spells\": 4, \"lives_lost\": 1 }",
	"SIM2: stage=1 won=false lives=0 gold=7 slots=[\"second_wind\", \"loose_change\"] deck=52 stats={ \"games\": 9, \"wins\": 2, \"matches\": 8, \"misses\": 2, \"cambios\": 0, \"gold_earned\": 17, \"best_score\": 3, \"bosses\": 0, \"items_used\": 0, \"bought\": 2, \"spells\": 0, \"lives_lost\": 1 }",
	"SIM3: stage=1 won=false lives=0 gold=5 slots=[\"sticky_fingers\", \"piggy_bank\"] deck=52 stats={ \"games\": 5, \"wins\": 0, \"matches\": 2, \"misses\": 0, \"cambios\": 0, \"gold_earned\": 9, \"best_score\": 8, \"bosses\": 0, \"items_used\": 0, \"bought\": 2, \"spells\": 0, \"lives_lost\": 1 }",
	"SIM4: stage=4 won=false lives=0 gold=126 slots=[\"iron_gut\", \"hourglass\", \"sticky_fingers\", \"ledger\", \"coupon\"] deck=53 stats={ \"games\": 38, \"wins\": 19, \"matches\": 34, \"misses\": 3, \"cambios\": 21, \"gold_earned\": 199, \"best_score\": -1, \"bosses\": 3, \"items_used\": 0, \"bought\": 15, \"spells\": 7, \"lives_lost\": 1 }",
	"SIM5: stage=2 won=false lives=0 gold=1 slots=[\"third_eye\", \"coupon\", \"piggy_bank\"] deck=54 stats={ \"games\": 13, \"wins\": 4, \"matches\": 7, \"misses\": 0, \"cambios\": 2, \"gold_earned\": 24, \"best_score\": 6, \"bosses\": 1, \"items_used\": 0, \"bought\": 7, \"spells\": 2, \"lives_lost\": 1 }",
	"SIM6: stage=7 won=false lives=0 gold=231 slots=[\"third_eye\", \"iron_gut\", \"hourglass\", \"golden_touch\", \"sticky_fingers\"] deck=60 stats={ \"games\": 67, \"wins\": 31, \"matches\": 65, \"misses\": 2, \"cambios\": 44, \"gold_earned\": 383, \"best_score\": -1, \"bosses\": 6, \"items_used\": 0, \"bought\": 32, \"spells\": 17, \"lives_lost\": 1 }",
	"SIM7: stage=1 won=false lives=0 gold=7 slots=[\"informant\"] deck=52 stats={ \"games\": 4, \"wins\": 0, \"matches\": 3, \"misses\": 0, \"cambios\": 1, \"gold_earned\": 9, \"best_score\": 3, \"bosses\": 0, \"items_used\": 0, \"bought\": 1, \"spells\": 0, \"lives_lost\": 1 }",
]

var failures := 0


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	test_turn_limit()
	test_content_registry()
	test_solo_cambio()
	test_hand_size_and_peeks()
	test_spells()
	test_anchor()
	test_mods()
	test_heartbound()
	test_cheat_swap()
	test_custom_deck()
	test_charm_mods()
	test_stage_mods()
	test_phase_rewards_and_failure()
	test_synergies()
	test_spyglass()
	test_items()
	test_shop_rules()
	test_boss_cheat_mods()
	test_boss_cheats_in_game()
	test_ai_cheats()
	test_cheat_interactions()
	test_spell_golden()
	test_spell_purchase()
	test_card_value_matrix()
	test_ai_valuation()
	test_ai_games()
	test_snapshot_runs(args.has("snapshot"))
	simulate_runs(int(args.get("runs", "12")), args.has("verbose"))
	print("RESULT: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: " + what)


func _play(g: G) -> void:
	for seat in g.seat_count():
		while g.peeks_left[seat] > 0:
			g.peek_initial(seat, g._cards_of(seat)[0] if g.peeks_left[seat] > 1 or g._cards_of(seat).size() < 2 else g._cards_of(seat)[1])


func test_turn_limit() -> void:
	var g := G.new(["A", "B"], 11, [{"turn_limit": 2}, {"turn_limit": 3}])
	g.start()
	_play(g)
	check(g.phase == G.Phase.PLAY, "play begins")
	check(g.turns_left(0) == 2 and g.turns_left(1) == 3, "turn limits reported")
	var guard := 0
	while g.phase == G.Phase.PLAY and guard < 20:
		guard += 1
		g.draw_deck(g.current)
		g.discard_held(g.current)
		if g.turn_state != G.Turn.AWAIT_DRAW:
			g.skip_ability(g.current)
	check(g.phase == G.Phase.ENDED, "round ends when turns run out")
	check(g.turns_taken[0] == 2 and g.turns_taken[1] == 3, "each seat used exactly its turns (%s)" % str(g.turns_taken))
	check(g.end_reason.contains("out of turns"), "end reason mentions turns")
	var g2 := G.new(["A"], 3, [{"turn_limit": 1}])
	g2.start()
	_play(g2)
	g2.add_turns(0, 2)
	check(g2.turns_left(0) == 3, "add_turns extends the limit")


func test_content_registry() -> void:
	var counts := {"charm": 18, "item": 3, "instant": 1, "spell": 6, "cheat": 12, "boss": 9}
	for type in counts:
		check(Content.ids(type).size() == counts[type], "registry has %d %s entries" % [counts[type], type])
	check(Content.shop_ids().size() == 22 and Content.shop_ids()[0] == "hourglass" and Content.shop_ids()[21] == "heart", "shop ids keep declaration order")
	var seen := {}
	for type in counts:
		for id in Content.ids(type):
			var d: Dictionary = Content.def(id)
			check(not seen.has(id), "id %s is unique" % id)
			seen[id] = true
			check(d.id == id and d.type == type and d.tags is Array, "%s has id/type/tags" % id)
	check(Content.bosses().size() == 9 and Content.bosses()[8].cheats == ["heart_seal", "heartbreak"], "boss roster order")
	check("heartbreak" in Content.with_tag("hearts") and "hourglass" in Content.with_tag("tempo"), "with_tag finds content")
	check(RunData.card_name({"rank": 1, "suit": 0, "spell": "echo"}).ends_with("[Echo]"), "card_name uses spell name")


func test_solo_cambio() -> void:
	var g := G.new(["Solo"], 5, [{"turn_limit": 8}])
	g.start()
	_play(g)
	check(g.phase == G.Phase.PLAY and g.current == 0, "solo play begins")
	g.draw_deck(0)
	g.discard_held(0)
	if g.turn_state != G.Turn.AWAIT_DRAW:
		g.skip_ability(0)
	check(g.phase == G.Phase.PLAY and g.current == 0, "solo seat keeps playing")
	check(g.call_cambio(0) == "", "solo cambio allowed")
	check(g.phase == G.Phase.ENDED, "solo cambio ends the game immediately")
	check(g.scores[0] == g.hand_score(0), "solo score computed")


func test_hand_size_and_peeks() -> void:
	var g := G.new(["A", "B"], 9, [{"peeks": 0}, {"hand_size": 3, "peeks": 2}])
	g.start()
	check(g._cards_of(0).size() == 4 and g._cards_of(1).size() == 3, "per seat hand sizes")
	check(g.peeks_left[0] == 0, "zero peeks allowed")
	_play(g)
	check(g.phase == G.Phase.PLAY, "starts after the only peeker is done")
	var g2 := G.new(["A"], 9, [{"peeks": 99}])
	g2.start()
	check(g2.peeks_left[0] == 4, "peeks clamp to hand size")
	var g3 := G.new(["A"], 9, [{"peeks": 0}])
	g3.start()
	check(g3.phase == G.Phase.PLAY, "no peeks at all starts play immediately")


func _set_card(g: G, id: int, rank: int, suit: int, spell: String = "") -> void:
	g.cards[id] = {"rank": rank, "suit": suit, "spell": spell, "owner": g.cards[id].get("owner", -1)}


func test_spells() -> void:
	var g := G.new(["P", "AI"], 21)
	g.start([], false, 0)
	_play(g)
	var mine: Array = g._cards_of(0)
	var theirs: Array = g._cards_of(1)
	_set_card(g, mine[0], 13, 1, "hollow")
	_set_card(g, mine[1], 1, 0)
	_set_card(g, mine[2], 1, 1)
	_set_card(g, mine[3], 1, 2)
	check(g.hand_score(0) == 3, "hollow red king counts 0 (got %d)" % g.hand_score(0))
	_set_card(g, theirs[0], 2, 0, "thorn")
	_set_card(g, theirs[1], 1, 0)
	_set_card(g, theirs[2], 1, 1)
	_set_card(g, theirs[3], 1, 2)
	check(g.hand_score(1) == 2 + 5 + 3, "thorn costs the opponent +5")
	_set_card(g, mine[1], 2, 1, "thorn")
	check(g.card_value(mine[1], 0) == 2, "thorn is harmless to its owner")
	# Bounty: matching it lowers the matcher's score by 3.
	_set_card(g, mine[2], 5, 1, "bounty")
	var top := g._draw_from_deck()
	_set_card(g, top, 5, 0)
	g._put_on_discard(top)
	g.current = 1
	var before := g.hand_score(0)
	check(g.attempt_match(0, mine[2]) == "", "bounty match ok")
	check(g.hand_score(0) == before - 5 - 3, "bounty: card gone and -3 bonus")
	# Echo: discarding grants a peek like a 7.
	var g2 := G.new(["P", "AI"], 22)
	g2.start()
	_play(g2)
	g2.draw_deck(0)
	_set_card(g2, g2.held, 4, 0, "echo")
	g2.discard_held(0)
	check(g2.turn_state == G.Turn.PEEK_OWN, "echo discard grants an own peek")
	var faces: Array = g2.view_for(0).faces.values()
	check(faces.any(func(f): return f.size() == 3 and f[2] == "echo"), "faces include the spell")


func test_anchor() -> void:
	var g := G.new(["P", "AI"], 31)
	g.start([], false, 0)
	_play(g)
	var mine: Array = g._cards_of(0)
	var theirs: Array = g._cards_of(1)
	var top := g._draw_from_deck()
	_set_card(g, top, 6, 0)
	_set_card(g, theirs[0], 6, 1)
	_set_card(g, mine[0], 9, 2, "anchor")
	for i in range(1, 4):
		_set_card(g, mine[i], 10, 2)
	g._put_on_discard(top)
	g.current = 1
	check(g.attempt_match(0, theirs[0]) == "", "match an opponent card")
	check(g.pending_gives.has(0), "owes a card")
	check(g.give_card(0, mine[0]) == "", "give the anchor card")
	check(g.stuck.has(mine[0]) and g.find_owner(mine[0]) == 1, "anchor is stuck in the opponent's hand")
	check(g.view_for(1).stuck.has(mine[0]), "view lists stuck cards")
	g.current = 1
	g.turn_state = G.Turn.AWAIT_DRAW
	g.draw_deck(1)
	check(g.swap_held(1, mine[0]) != "", "can't swap an anchored card away")
	g.discard_held(1)
	if g.turn_state != G.Turn.AWAIT_DRAW:
		g.skip_ability(g.current)
	var t2: int = g.discard.back()
	_set_card(g, t2, 9, 0)
	g.match_open = true
	check(g.attempt_match(1, mine[0]) != "", "can't match an anchored card")
	# An AI's anchor card is just a normal card.
	var g2 := G.new(["P", "AI"], 32)
	g2.start([], 0)
	_play(g2)
	var t3 := g2._draw_from_deck()
	var a: Array = g2._cards_of(1)
	_set_card(g2, t3, 6, 0)
	_set_card(g2, g2._cards_of(0)[0], 6, 1)
	_set_card(g2, a[0], 3, 0, "anchor")
	g2._put_on_discard(t3)
	g2.current = 0
	g2.attempt_match(1, g2._cards_of(0)[0])
	g2.give_card(1, a[0])
	check(not g2.stuck.has(a[0]), "only the spell owner's anchors stick")


func test_mods() -> void:
	var g := G.new(["P", "AI"], 41, [{"no_penalty": true, "red_king": 10, "score_offset": -2}, {}], _stack(["double_agent"], ["midas"]))
	g.start()
	_play(g)
	var mine: Array = g._cards_of(0)
	var theirs: Array = g._cards_of(1)
	for i in 4:
		_set_card(g, mine[i], 13, 2 if i == 0 else 0)
		_set_card(g, theirs[i], 13, 1)
	check(g.hand_score(0) == 10 - 1 - 1 - 1 - 2, "red king value + offset (got %d)" % g.hand_score(0))
	check(g.hand_score(1) == -4, "midas makes every king -1")
	var top := g._draw_from_deck()
	_set_card(g, top, 5, 0)
	g._put_on_discard(top)
	g.current = 1
	var n_before: int = g._cards_of(0).size()
	g.attempt_match(0, mine[0])
	check(g._cards_of(0).size() == n_before, "no_penalty: wrong match costs nothing")
	g.match_open = true
	_set_card(g, theirs[0], 5, 3)
	check(g.attempt_match(0, theirs[0]) == "", "match opponent card")
	check(not g.pending_gives.has(0), "free_give: nothing owed")


func test_heartbound() -> void:
	var g := G.new(["P", "Heiress"], 43, [{}, {"score_offset": -1}], _stack([], ["heart_seal", "heartbreak"]))
	g.start()
	_play(g)
	var mine: Array = g._cards_of(0)
	var theirs: Array = g._cards_of(1)
	_set_card(g, mine[0], 3, 2)
	_set_card(g, mine[1], 5, 0)
	_set_card(g, mine[2], 13, 3)
	_set_card(g, mine[3], 12, 1)
	check(g.hand_score(0) == 3 + 10 - 2 + 20, "non-Heart cards count double (got %d)" % g.hand_score(0))
	for i in 4:
		_set_card(g, theirs[i], 1, 2)
	check(g.hand_score(1) == 4, "all-Hearts hand scores 4 (got %d)" % g.hand_score(1))
	_set_card(g, theirs[0], 1, 0)
	check(g.hand_score(1) == 4 - 1, "mixed hand scores normally (got %d)" % g.hand_score(1))


func test_cheat_swap() -> void:
	var g := G.new(["P", "Boss"], 51)
	g.start()
	_play(g)
	var a: int = g._cards_of(0)[0]
	var b: int = g._cards_of(1)[0]
	check(g.cheat_swap(1, b, a) == "", "cheat swap ok")
	check(g.find_owner(a) == 1 and g.find_owner(b) == 0, "cards traded places")


func test_custom_deck() -> void:
	var deck: Array = G.standard_deck()
	deck.append({"rank": 13, "suit": 0, "spell": "golden"})
	var g := G.new(["A", "B"], 61)
	g.start(deck)
	check(g.cards.size() == 53, "custom deck size used")
	var golden := 0
	for id in g.cards:
		if g.cards[id].spell == "golden":
			golden += 1
	check(golden == 1, "custom deck keeps spells")


# =========================================================================
# Safety net: pins the current behaviour of charms, items, boss cheats and
# spells before they move into modular effect definitions.
# =========================================================================

## A headless run in the given phase (0 qualifier, 1 tourney, 2 boss).
## Plays one match attempt by `seat` in a real game built with the run's stack and feeds the
## resulting events to the run, like the UI does.
func _track_match(run, seat: int, ok: bool) -> void:
	var g := G.new(["P", "AI"], 61 + seat, [{}, {}], run._build_stack(false))
	g.start([], false, 0)
	_play(g)
	var mine: Array = g._cards_of(seat)
	var top := g._draw_from_deck()
	_set_card(g, top, 5, 0)
	_set_card(g, mine[0], 5 if ok else 6, 1)
	g._put_on_discard(top)
	g.current = 1 - seat
	g.events.clear()
	g.attempt_match(seat, mine[0])
	for e: Dictionary in g.events:
		run._track(e)


func _mk_run(slots: Array = [], phase: int = 0, cheats: Array = []):
	var run = RUN_SCRIPT.new()
	run.headless = true
	root.add_child(run)
	run.new_run("SAFETYNET")
	run.s.slots = slots.duplicate()
	run.s.boss = {"name": "Test Boss", "cheats": cheats.duplicate(), "scene": ""}
	run.s.stage_mods = []
	run.s.phase = phase
	run.begin_phase()
	return run


func _player_mods_with(run, slots: Array) -> Dictionary:
	run.s.slots = slots
	return run._player_mods()


func _boss_mods_with(run, cheats: Array) -> Dictionary:
	run.s.boss.cheats = cheats
	return run._boss_mods()


func _with(base: Dictionary, extra: Dictionary) -> Dictionary:
	var m := base.duplicate()
	m.merge(extra, true)
	return m


## Every mod-changing charm sets exactly its own mods; the rest change nothing.
## Stage effects: seed-derived pick, effect on seat mods / run stats, old saves.
func test_stage_mods() -> void:
	for stage in range(1, 12):
		var a: Array = RUN_SCRIPT.pick_stage_mods("PICKME", stage)
		check(a.size() == 1 and Content.def(a[0]).type == "stage_mod", "stage %d picks one stage mod" % stage)
		check(a == RUN_SCRIPT.pick_stage_mods("PICKME", stage), "stage mod pick is deterministic")
		if stage > 1:
			check(a != RUN_SCRIPT.pick_stage_mods("PICKME", stage - 1), "no repeat on consecutive stages")
	var run = _mk_run()
	run.new_run("PICKME")
	check(run.s.stage_mods == RUN_SCRIPT.pick_stage_mods("PICKME", 1), "new_run stores s.stage_mods")
	run.s.slots = []
	run.s.stage_mods = ["open_book"]
	check(run._player_mods().peeks == 3, "open_book: player peeks 3")
	check(run._boss_mods().peeks == 3, "open_book: boss peeks 3")
	run.s.stage_mods = ["tight_clock"]
	check(run.turn_cap() == 7 and run._player_mods().turn_limit == 7, "tight_clock cuts the turn cap")
	run.s.stage_mods = ["strict_judges"]
	check(run.qualifier_limit() == 37, "strict_judges lowers the qualifier limit")
	run.s.stage_mods = ["clearance"]
	check(run.stat("shop_discount", 0) == 1, "clearance gives a shop discount")
	run.s.stage_mods = ["heavy_reds"]
	check(run._player_mods().red_king == 25, "heavy_reds raises red kings")
	run.s.stage_mods = ["long_game"]
	check(run.turn_cap() == 9 and run.qualifier_limit() == 38, "long_game trades turns for a lower limit")
	# Old saves without stage_mods load and just have no stage effects.
	run.s.erase("stage_mods")
	run.s.slots = ["hourglass"]
	check(run.turn_cap() == 8 and run._player_mods().turn_limit == 10 and run.qualifier_limit() == 40, "no stage_mods key: no stage effects")
	run.s.stage_mods = ["tight_clock"]
	run.save()
	run.s = {}
	check(run.load_run() and run.s.stage_mods == ["tight_clock"], "stage mods survive a save")
	var data: Dictionary = run.s.duplicate(true)
	data.erase("stage_mods")
	var f := FileAccess.open(RUN_SCRIPT.SAVE_PATH, FileAccess.WRITE)
	f.store_string(var_to_str(data))
	f.close()
	run.s = {}
	check(run.load_run() and run.turn_cap() == 8, "old save loads without stage effects")
	run.delete_save()
	run.queue_free()


func test_charm_mods() -> void:
	var run = _mk_run()
	var base: Dictionary = run._player_mods()
	check(base == {"turn_limit": 8, "peeks": 2}, "base player mods (got %s)" % str(base))
	for id in CHARM_MODS:
		var got: Dictionary = _player_mods_with(run, [id])
		check(got == _with(base, CHARM_MODS[id]), "charm %s mods (got %s)" % [id, str(got)])
	for id in NON_MOD_SLOTS:
		check(_player_mods_with(run, [id]) == base, "%s leaves the player mods alone" % id)
	var stacked: Dictionary = _player_mods_with(run, ["hourglass", "third_eye", "oracle", "iron_gut"])
	check(stacked == _with(base, {"turn_limit": 10, "peeks": 99, "no_penalty": true}), "charms stack; oracle beats third eye (got %s)" % str(stacked))
	run.s.slots = []
	run.s.stage = 5
	check(run.turn_cap() == 7 and run._player_mods().turn_limit == 7, "turn cap 7 from stage 5")
	run.s.stage = 9
	check(run.turn_cap() == 6 and run._player_mods().turn_limit == 6, "turn cap 6 in endless")
	run.queue_free()


## Charms that act on gold, prices and thresholds rather than on the game rules.
func test_charm_economy() -> void:
	var run = _mk_run()
	# Sticky Fingers: +$1 per own successful match, nothing else.
	var gold: int = run.s.gold
	_track_match(run, 0, true)
	check(run.s.gold == gold and run.s.stats.matches == 1, "no charm: a match pays nothing")
	run.s.slots = ["sticky_fingers"]
	_track_match(run, 0, true)
	check(run.s.gold == gold + 1 and run.s.stats.gold_earned == 1, "sticky fingers: +$1 per match")
	_track_match(run, 1, true)
	_track_match(run, 0, false)
	check(run.s.gold == gold + 1 and run.s.stats.misses == 1, "sticky fingers ignores opponents and misses")
	run._track({"type": "cambio", "seat": 0})
	check(run.s.stats.cambios == 1, "own cambio is counted")
	# Piggy Bank: interest cap.
	run.s.slots = []
	check(run.interest_cap() == 5, "interest cap 5")
	run.s.gold = 60
	run.open_shop()
	check(run.s.gold == 65 and run.s.shop.interest == 5, "interest capped at $5 (gold %d)" % run.s.gold)
	run.s.slots = ["piggy_bank"]
	check(run.interest_cap() == 10, "piggy bank: interest cap 10")
	run.s.gold = 60
	run.open_shop()
	check(run.s.gold == 70 and run.s.shop.interest == 10, "piggy bank: interest capped at $10 (gold %d)" % run.s.gold)
	run.s.gold = 12
	run.open_shop()
	check(run.s.shop.interest == 2, "interest is $1 per $5 below the cap")
	# Coupon: $1 off, never below $1.
	run.s.slots = []
	check(run.price({"price": 5}) == 5 and run.price({"price": 1}) == 1, "prices without coupon")
	run.s.slots = ["coupon"]
	check(run.price({"price": 5}) == 4 and run.price({"price": 1}) == 1, "coupon: $1 off, minimum $1")
	# Second Wind: qualifier threshold.
	run.s.slots = []
	check(run.qualifier_limit() == RunData.qualifier_threshold(1), "qualifier limit without charm")
	run.s.slots = ["second_wind"]
	check(run.qualifier_limit() == RunData.qualifier_threshold(1) + 6, "second wind: qualifier limit +6")
	run.queue_free()


## Phase rewards (incl. Golden Touch) and the life loss on failure (incl. Phoenix).
func test_phase_rewards_and_failure() -> void:
	var run = _mk_run()
	# Qualifier at stage 1 (limit 40): total 30 -> margin $2, no unused turns.
	run.s.progress.scores = [10, 10, 10]
	var gold: int = run.s.gold
	run._finish_phase(true)
	check(run.s.result.reward == 6 and run.s.gold == gold + 6, "qualifier reward 4 + margin 2 (got %d)" % run.s.result.reward)
	check(run.s.screen == "result" and run.s.result.passed, "cleared phase shows the result screen")
	run.s.slots = ["golden_touch"]
	gold = run.s.gold
	run._finish_phase(true)
	check(run.s.result.reward == 9 and run.s.gold == gold + 9, "golden touch: +$3 on top (got %d)" % run.s.result.reward)
	# Unused turns pay $1 per 2, capped at $3.
	run.s.slots = []
	run.s.progress = {"game": 3, "scores": [10, 10, 10], "unused": 20}
	gold = run.s.gold
	run._finish_phase(true)
	check(run.s.result.reward == 9, "qualifier reward caps unused turns at $3 (got %d)" % run.s.result.reward)
	# Tourney: $5 + lowest-score bonus.
	run.s.phase = 1
	run.begin_phase()
	run.s.progress.best = 2
	run._finish_phase(true)
	check(run.s.result.reward == 7, "tourney reward 5 + best (got %d)" % run.s.result.reward)
	# Boss: $8 + stage, counts as a defeated boss.
	run.s.phase = 2
	run.begin_phase()
	run._finish_phase(true)
	check(run.s.result.reward == 9 and run.s.stats.bosses == 1, "boss reward 8 + stage (got %d)" % run.s.result.reward)
	# Failure costs a life; the last life ends the run.
	run.s.lives = 2
	run._finish_phase(false)
	check(run.s.lives == 1 and not run.s.result.gameover and run.s.stats.lives_lost == 1, "failing costs a life")
	run._finish_phase(false)
	check(run.s.lives == 0 and run.s.result.gameover and run.s.dead, "failing the last life is game over")
	# Phoenix burns instead of a life.
	var run2 = _mk_run(["phoenix", "coupon"])
	run2._finish_phase(false)
	check(run2.s.lives == RunData.START_LIVES and not run2.s.result.gameover, "phoenix: no life lost")
	check(run2.s.slots == ["coupon"], "phoenix is consumed, other slots stay (got %s)" % str(run2.s.slots))
	check(run2.s.stats.lives_lost == 0, "phoenix: no lives_lost stat")
	run2._finish_phase(false)
	check(run2.s.result.gameover, "second failure without phoenix ends the run")
	run.queue_free()
	run2.queue_free()


## Opponent cards a spyglass reveals at the start of a game.
func _spied_cards(run) -> int:
	var n := 0
	for e in run.take_events():
		if e.type == "reveal" and run.game.find_owner(e.card) != 0:
			n += 1
	return n


## Synergy examples: Loose Change (shared gold_gain), Ledger (per tag), Informant (peek chain + tag_count).
func test_synergies() -> void:
	var run = _mk_run()
	var gold: int = run.s.gold
	run._earn(2)
	check(run.s.gold == gold + 2, "no gold_gain effect: earn is unchanged")
	run.s.slots = ["loose_change"]
	gold = run.s.gold
	run._earn(2)
	run._earn(0)
	check(run.s.gold == gold + 3 and run.s.stats.gold_earned == 5, "loose change: +$1 per gain, none for $0")
	run.s.slots = ["loose_change", "sticky_fingers"]
	gold = run.s.gold
	_track_match(run, 0, true)
	check(run.s.gold == gold + 2, "loose change boosts sticky fingers")
	run.s.slots = ["loose_change", "golden_touch"]
	run.s.progress.scores = [10, 10, 10]
	gold = run.s.gold
	run._finish_phase(true)
	check(run.s.result.reward == 9 and run.s.gold == gold + 10, "loose change boosts the phase reward (golden touch included)")
	run.s.slots = ["loose_change"]
	run.s.gold = 20
	run.open_shop()
	check(run.s.gold == 20 + run.s.shop.interest + 1, "loose change boosts interest")
	# Ledger: +$1 per economy charm on a phase clear.
	run.s.slots = ["ledger", "piggy_bank", "hourglass"]
	run.s.progress.scores = [10, 10, 10]
	gold = run.s.gold
	run._finish_phase(true)
	check(run.s.result.reward == 8 and run.s.gold == gold + 8, "ledger: 2 economy charms -> +$2 (reward %d)" % run.s.result.reward)
	check("Ledger: +$2" in run.s.result.lines, "ledger shows its scaled bonus")
	run.s.slots = ["ledger", "golden_touch", "coupon", "piggy_bank"]
	check(run.stat("phase_reward_bonus", 0) == 4 + 3, "ledger scales with every economy charm")
	# Informant: a card-ability peek pays $1, but only with 2+ vision charms.
	run.s.slots = ["informant"]
	gold = run.s.gold
	_track_peek(run)
	check(run.s.gold == gold, "informant alone does nothing")
	run.s.slots = ["informant", "third_eye"]
	_track_peek(run)
	check(run.s.gold == gold + 1, "informant: peek pays $1 with 2 vision charms")
	run.s.slots = ["informant", "third_eye", "loose_change"]
	gold = run.s.gold
	_track_peek(run)
	check(run.s.gold == gold + 2, "peek -> gain_gold chains into gold_gain")
	# gold_gained is fired once per gain and does not loop.
	check(not run._in_gold_event, "gold event flag is reset")
	run.queue_free()


func _track_peek(run) -> void:
	var g := G.new(["P", "AI"], 77, [{}, {}], run._build_stack(false))
	g.start([], false, 0)
	_play(g)
	var mine: Array = g._cards_of(0)
	g.current = 0
	g.turn_state = G.Turn.PEEK_OWN
	g.events.clear()
	g.ability_peek(0, mine[0])
	for e: Dictionary in g.events:
		run._track(e)


func test_spyglass() -> void:
	var plain = _mk_run([], 1)
	plain.start_game()
	check(plain.game.seat_count() == 4, "tourney game has 4 seats")
	check(_spied_cards(plain) == 0, "no spyglass: no opponent card revealed")
	var glass = _mk_run(["spyglass"], 1)
	glass.start_game()
	check(_spied_cards(glass) == 1, "spyglass reveals exactly one opponent card")
	var solo = _mk_run(["spyglass"], 0)
	solo.start_game()
	check(solo.game.seat_count() == 1 and _spied_cards(solo) == 0, "spyglass does nothing in solo games")
	plain.queue_free()
	glass.queue_free()
	solo.queue_free()


func test_items() -> void:
	var run = _mk_run(["peek_potion"])
	check(run.use_item(0) != "", "items only work during a game")
	run.start_game()
	check(run.use_item(7) == "No such item." and run.use_item(-1) == "No such item.", "bad slot index")
	check(run.use_item(0) == "", "peek potion is usable")
	check(run.game.free_peeks[0] == {"own": 1, "other": 0}, "peek potion grants an own peek")
	check(run.s.slots.is_empty() and run.s.stats.items_used == 1 and run._used_items == ["peek_potion"], "used items leave the slots")
	var own: int = run.game._cards_of(0)[0]
	check(run.game.free_peek(0, own) == "", "granted peek can be spent")
	check(run.game.free_peek(0, own) != "", "peek is spent only once")
	# Charms and the heart are not usable.
	run.s.slots = ["hourglass", "heart"]
	check(run.use_item(0) == "That isn't usable." and run.use_item(1) == "That isn't usable.", "charms and hearts can't be used")
	check(run.s.slots == ["hourglass", "heart"], "failed use keeps the slot")
	# Sand Timer: +3 turns.
	run.s.slots = ["sand_timer"]
	var limit: int = run.game.turn_limit(0)
	check(run.use_item(0) == "" and run.game.turn_limit(0) == limit + 3, "sand timer: +3 turns")
	# Opera Glass: needs an opponent.
	run.s.slots = ["opera_glass"]
	check(run.use_item(0) == "There's nobody to spy on." and run.s.slots == ["opera_glass"], "opera glass fails solo")
	run.queue_free()
	var duel = _mk_run(["opera_glass"], 2)
	duel.start_game()
	check(duel.use_item(0) == "", "opera glass usable against a boss")
	check(duel.game.free_peeks[0] == {"own": 0, "other": 1}, "opera glass grants an opponent peek")
	var theirs: int = duel.game._cards_of(1)[0]
	check(duel.game.free_peek(0, theirs) == "", "peek at the boss's card")
	duel.queue_free()


## Buying, selling and slot rules, including the instant Heart.
func test_shop_rules() -> void:
	var run = _mk_run()
	run.s.shop = {"kind": "shop", "rerolls": 0, "removals": 0, "interest": 0, "offers": [
		{"type": "item", "id": "heart", "price": 9, "sold": false},
		{"type": "item", "id": "hourglass", "price": 5, "sold": false},
		{"type": "item", "id": "peek_potion", "price": 3, "sold": false},
	]}
	run.s.gold = 8
	check(run.buy(0) == "Not enough gold.", "can't afford the heart")
	run.s.gold = 30
	check(run.buy(0) == "" and run.s.lives == RunData.START_LIVES + 1 and run.s.slots.is_empty(), "heart: +1 life, no slot")
	check(run.s.gold == 21 and run.s.shop.offers[0].sold, "heart is paid and sold")
	check(run.buy(0) == "Already sold.", "sold offers stay sold")
	check(run.buy(1) == "" and run.s.slots == ["hourglass"], "charm fills a slot")
	run.s.shop.offers[1].sold = false
	check(run.buy(1) == "You already have that charm.", "no duplicate charms")
	check(run.buy(2) == "" and run.s.slots == ["hourglass", "peek_potion"], "item fills a slot")
	run.s.shop.offers[2].sold = false
	check(run.buy(2) == "" and run.s.slots.size() == 3, "duplicate items are allowed")
	run.s.slots = ["a", "b", "c", "d", "e"]
	run.s.shop.offers[2].sold = false
	check(run.buy(2).begins_with("All 5 slots are full"), "slot cap")
	# Selling gives half the price, at least $1.
	run.s.slots = ["hourglass", "heart", "sand_timer"]
	check(run.sell_value(0) == 2 and run.sell_value(1) == 4 and run.sell_value(2) == 1, "sell values")
	var gold: int = run.s.gold
	check(run.sell(0) == "" and run.s.gold == gold + 2 and run.s.slots == ["heart", "sand_timer"], "selling pays and frees the slot")
	check(run.sell(5) != "", "can't sell an empty slot")
	run.queue_free()


func test_boss_cheat_mods() -> void:
	var run = _mk_run([], 2)
	check(_boss_mods_with(run, []) == {"turn_limit": 8}, "boss without cheats has the base mods")
	for id in BOSS_MODS:
		var got: Dictionary = _boss_mods_with(run, [id])
		check(got == _with({"turn_limit": 8}, BOSS_MODS[id]), "boss cheat %s mods (got %s)" % [id, str(got)])
	for id in PLAYER_VS_BOSS_MODS.keys() + NO_MOD_CHEATS:
		check(_boss_mods_with(run, [id]) == {"turn_limit": 8}, "boss cheat %s doesn't touch the boss mods" % id)
	check(_boss_mods_with(run, ["overtime", "short_hand"]) == {"turn_limit": 8, "hand_size": 3, "peeks": 1}, "overtime + short hand net 8 turns")
	check(_boss_mods_with(run, ["short_hand", "xray"]).peeks == 3, "x-ray overrides short hand's peeks (current order)")
	# Player-side effects only apply during the boss phase.
	var base: Dictionary = _player_mods_with(run, [])
	for id in PLAYER_VS_BOSS_MODS:
		run.s.boss.cheats = [id]
		run.s.phase = 2
		check(run._player_mods() == _with(base, PLAYER_VS_BOSS_MODS[id]), "boss cheat %s changes the player mods" % id)
		run.s.phase = 0
		check(run._player_mods() == base, "boss cheat %s is inert outside the boss phase" % id)
	for id in BOSS_MODS.keys() + NO_MOD_CHEATS:
		run.s.boss.cheats = [id]
		run.s.phase = 2
		check(run._player_mods() == base, "boss cheat %s leaves the player mods alone" % id)
	run.queue_free()


## Cheats end to end: start_game wires mods and AI cheats into the game.
func test_boss_cheats_in_game() -> void:
	var run = _mk_run([], 2, ["short_hand"])
	run.start_game()
	var g: G = run.game
	check(g._cards_of(1).size() == 3 and g.peeks_left[1] == 1 and g.turn_limit(1) == 6, "short hand in game")
	check(g._cards_of(0).size() == 4 and g.turn_limit(0) == 8, "short hand leaves the player alone")
	check(run.ais[1].cheats == ["short_hand"] and g.names[1] == "Test Boss", "boss AI receives its cheats")
	run.queue_free()
	run = _mk_run([], 2, ["xray", "overtime", "crooked", "slippery"])
	run.start_game()
	g = run.game
	check(g.peeks_left[1] == 3 and g.turn_limit(1) == 10 and g.turn_limit(0) == 8, "x-ray and overtime in game")
	check(g.mods[1].score_offset == -1 and g.mods[1].no_penalty, "crooked and slippery in game")
	run.queue_free()
	run = _mk_run([], 2, ["heart_seal"])
	run.start_game()
	g = run.game
	for id in g._cards_of(1):
		_set_card(g, id, 5, 2)
	check(g.hand_score(1) == 4, "heart seal: all Hearts scores 4")
	run.queue_free()
	run = _mk_run([], 2, ["heavy_crown", "blindfold", "heartbreak"])
	run.start_game()
	g = run.game
	check(g.peeks_left[0] == 1, "blindfold: one peek fewer")
	var ids: Array = g._cards_of(0)
	_set_card(g, ids[0], 13, 2)
	_set_card(g, ids[1], 13, 1)
	_set_card(g, ids[2], 5, 2)
	_set_card(g, ids[3], 5, 0)
	check(g.card_value(ids[0], 0) == 30 and g.card_value(ids[1], 0) == 60, "heavy crown + heartbreak: 30 on Hearts, doubled off suit")
	check(g.card_value(ids[2], 0) == 5 and g.card_value(ids[3], 0) == 10, "heartbreak doubles non-Hearts only")
	run.queue_free()
	# Qualifier games ignore leftover boss cheats and have no AI.
	run = _mk_run([], 0, ["heavy_crown"])
	run.start_game()
	check(run.ais.is_empty() and run.game.mods[0].red_king == 20, "boss cheats are inert in qualifiers")
	run.queue_free()


func _ai_table(rng_seed: int) -> G:
	var g := G.new(["P", "AI"], rng_seed)
	g.start()
	_play(g)
	g.current = 1
	g.turn_state = G.Turn.AWAIT_DRAW
	return g


func test_ai_cheats() -> void:
	# Quick Hands: the same reaction roll, scaled by 0.45.
	var slow := CambioAI.new(1, "shark", 0.5, [], 5).reaction_time()
	var fast := CambioAI.new(1, "shark", 0.5, ["quick_hands"], 5).reaction_time()
	check(is_equal_approx(fast, slow * 0.45), "quick hands: reactions x0.45 (%f vs %f)" % [fast, slow])
	# Marked Deck: the AI knows the deck top and declines a discard that isn't better.
	var g := _ai_table(71)
	var theirs: Array = g._cards_of(1)
	var top := g._draw_from_deck()
	_set_card(g, top, 3, 0)
	g._put_on_discard(top)
	_set_card(g, g.deck.back(), 1, 0)
	var plain := CambioAI.new(1, "shark", 1.0, [], 5)
	plain.memory[theirs[0]] = [10, 0]
	check(plain.decide(g) == ["take_discard", -1], "no cheat: takes the 3 over an unknown deck card")
	var marked := CambioAI.new(1, "shark", 1.0, ["marked_deck"], 5)
	marked.memory[theirs[0]] = [10, 0]
	check(marked.decide(g) == ["draw", -1], "marked deck: draws because the deck top (A) is better")
	_set_card(g, g.deck.back(), 9, 0)
	check(marked.decide(g) == ["take_discard", -1], "marked deck: still takes a discard that beats the deck top")
	# Pickpocket: once per game, only after the first turn, only with the cheat.
	var g2 := _ai_table(72)
	var honest := CambioAI.new(1, "shark", 1.0, [], 6)
	var thief := CambioAI.new(1, "shark", 1.0, ["pickpocket"], 6)
	g2.turns_taken[1] = 1
	check(honest.pickpocket_choice(g2, 0).is_empty(), "no cheat, no pickpocket")
	g2.turns_taken[1] = 0
	check(thief.pickpocket_choice(g2, 0).is_empty(), "no pickpocket before its first turn")
	g2.turns_taken[1] = 1
	var pick: Array = thief.pickpocket_choice(g2, 0)
	check(pick.size() == 2 and g2.find_owner(pick[0]) == 1 and g2.find_owner(pick[1]) == 0, "pickpocket picks an own and a victim card")
	check(thief.used_pickpocket and thief.pickpocket_choice(g2, 0).is_empty(), "pickpocket works once")
	check(g2.cheat_swap(1, pick[0], pick[1]) == "" and g2.find_owner(pick[1]) == 1, "the pickpocket swap goes through")


## Interactions between charms and cheats that the refactor must preserve.
func test_cheat_interactions() -> void:
	var run = _mk_run([], 2, ["heavy_crown"])
	check(run._player_mods().red_king == 30, "heavy crown alone: red kings 30")
	# Cold Hands is applied last in _player_mods, so it overrides Heavy Crown.
	run.s.slots = ["cold_hands"]
	check(run._player_mods().red_king == 10, "cold hands overrides heavy crown (10, not 30)")
	# Blindfold subtracts from whatever the peek charms set, never below 0.
	run.s.boss.cheats = ["blindfold"]
	run.s.slots = []
	check(run._player_mods().peeks == 1, "blindfold: 2 -> 1 peeks")
	run.s.slots = ["third_eye"]
	check(run._player_mods().peeks == 2, "blindfold + third eye: 3 -> 2 peeks")
	run.s.slots = ["oracle"]
	check(run._player_mods().peeks == 98, "blindfold + oracle: 99 -> 98 peeks")
	# Hourglass and Overtime both add turns, on different seats.
	run.s.boss.cheats = ["overtime"]
	run.s.slots = ["hourglass"]
	check(run._player_mods().turn_limit == 10 and run._boss_mods().turn_limit == 10, "hourglass and overtime are independent")
	# Heavy Crown + Heartbreak + Midas on one hand.
	run.s.boss.cheats = ["heavy_crown", "heartbreak"]
	run.s.slots = ["midas"]
	run.start_game()
	var g: G = run.game
	var ids: Array = g._cards_of(0)
	_set_card(g, ids[0], 13, 2)
	_set_card(g, ids[1], 13, 0)
	check(g.card_value(ids[0], 0) == -1 and g.card_value(ids[1], 0) == -2, "midas beats heavy crown; heartbreak doubles the -1 off suit")
	run.queue_free()


## Golden pays $2 per card in the player's hand when a game ends.
func test_spell_golden() -> void:
	var run = _mk_run()
	run.start_game()
	var g: G = run.game
	var mine: Array = g._cards_of(0)
	for i in mine.size():
		_set_card(g, mine[i], 1, 0, "golden" if i < 2 else "")
	var gold: int = run.s.gold
	g._end_round("test")
	run._flush()
	check(run.s.gold == gold + 4 and run.s.stats.gold_earned == 4, "two golden cards pay $4 (gold %d)" % run.s.gold)
	check(run.s.last_game.lines.has("Golden cards: +$4"), "golden payout is reported")
	run.queue_free()
	# Opponents' golden cards and a hand without golden pay nothing.
	var duel = _mk_run([], 1)
	duel.start_game()
	g = duel.game
	for id in g._cards_of(0):
		_set_card(g, id, 1, 0)
	for id in g._cards_of(1):
		_set_card(g, id, 1, 0, "golden")
	gold = duel.s.gold
	g._end_round("test")
	duel._flush()
	check(duel.s.gold == gold and duel.s.stats.gold_earned == 0, "golden only pays the player")
	duel.queue_free()


func test_spell_purchase() -> void:
	var run = _mk_run()
	run.s.shop = {"kind": "market", "rerolls": 0, "removals": 0, "interest": 0, "offers": [
		{"type": "spell", "id": "hollow", "price": 7, "sold": false},
		{"type": "spell", "id": "golden", "price": 5, "sold": false},
	]}
	run.s.gold = 30
	check(run.buy(0) == "Pick a card for the spell." and run.buy(0, 999) == "Pick a card for the spell.", "a spell needs a target card")
	check(run.s.gold == 30, "a failed purchase costs nothing")
	check(run.buy(0, 3) == "" and run.s.deck[3].spell == "hollow", "spell lands on the chosen card")
	check(run.s.gold == 23 and run.s.stats.spells == 1 and run.s.stats.bought == 1, "spell is paid and counted")
	check(run.buy(1, 3) == "That card already carries a spell.", "one spell per card")
	check(run.buy(1, 4) == "" and run.s.deck[4].spell == "golden", "second spell on another card")
	run.queue_free()


## An EffectStack with the effects of `player_ids` (seat 0) and `boss_ids` (seat 1).
func _stack(player_ids: Array, boss_ids: Array) -> EffectStack:
	var st := EffectStack.new()
	for id: String in player_ids:
		st.add_source(0, Content.def(id).get("effects", []), id)
	for id: String in boss_ids:
		st.add_source(1, Content.def(id).get("effects", []), id)
	return st


## card_value for every mod and spell combination, as it feeds hand_score.
func test_card_value_matrix() -> void:
	# Seat 0: red kings 10; seat 1: midas; a third party's heartbreak doubles off-suit cards in both hands.
	var st := EffectStack.new()
	st.add_source(1, Content.def("midas").effects, "midas")
	st.add_source(2, Content.def("heartbreak").effects, "heartbreak")
	var g := G.new(["A", "B"], 91, [{"red_king": 10}, {}], st)
	g.start([], false, 0)
	var ids: Array = g._cards_of(0)
	var cases := [
		[0, 13, 2, "", 10],        # red king of Hearts: reduced, not doubled
		[0, 13, 1, "", 20],        # red king of Diamonds: reduced to 10, doubled
		[0, 13, 0, "", -2],        # black king: -1, doubled
		[0, 13, 1, "hollow", 0],   # hollow wins over red king and doubling
		[0, 5, 2, "", 5],
		[0, 5, 0, "", 10],
		[0, 2, 0, "thorn", 4],     # thorn is harmless to its owner
		[1, 13, 2, "", -1],        # midas king of Hearts
		[1, 13, 0, "", -2],        # midas king, doubled off suit
		[1, 13, 1, "", -2],
		[1, 2, 0, "thorn", 9],     # 2 doubled + 5 for a non-owner
		[1, 12, 2, "", 10],
	]
	for c in cases:
		_set_card(g, ids[0], c[1], c[2], c[3])
		var got := g.card_value(ids[0], c[0])
		check(got == c[4], "card_value seat %d rank %d suit %d spell '%s' = %d (got %d)" % [c[0], c[1], c[2], c[3], c[4], got])


## The AI's remembered-card value uses the same scoring hooks as the rules.
func test_ai_valuation() -> void:
	var g := G.new(["P", "AI"], 81, [{}, {"red_king": 10}], _stack([], ["heartbreak"]))
	g.start([], false, 0)
	_play(g)
	var ai := CambioAI.new(1, "shark", 1.0, [], 3)
	var id: int = g._cards_of(1)[0]
	var cases := [
		[13, 1, "", 10.0],
		[13, 0, "", -1.0],
		[13, 1, "hollow", 0.0],
		[2, 0, "thorn", 7.0],
		[5, 0, "", 5.0],
	]
	for c in cases:
		_set_card(g, id, c[0], c[1], c[2])
		ai.memory[id] = [c[0], c[1]]
		check(is_equal_approx(ai._value(g, id), c[3]), "AI value rank %d suit %d spell '%s' = %.1f (got %.1f)" % [c[0], c[1], c[2], c[3], ai._value(g, id)])
	check(ai._value(g, g._cards_of(1)[1]) == CambioAI.UNKNOWN_VALUE, "unknown cards are valued at 6.5")
	g.cards[id].owner = 1
	_set_card(g, id, 2, 0, "thorn")
	ai.memory[id] = [2, 0]
	check(is_equal_approx(ai._value(g, id), 2.0), "thorn is harmless to its owner")
	var g2 := G.new(["P", "AI"], 82, [{}, {}], _stack([], ["midas"]))
	g2.start()
	var id2: int = g2._cards_of(1)[0]
	_set_card(g2, id2, 13, 1)
	ai.memory[id2] = [13, 1]
	check(ai._value(g2, id2) == -1.0, "AI counts kings as -1 under Midas")


## AI vs AI games always finish and leave a consistent card count.
func test_ai_games() -> void:
	var run = RUN_SCRIPT.new()
	run.headless = true
	root.add_child(run)
	for i in 40:
		var n := 2 + i % 3
		var names: Array = []
		var mods: Array = []
		for s in n:
			names.append("AI%d" % s)
			mods.append({"turn_limit": 8} if i % 2 == 0 else {})
		var g := G.new(names, 1000 + i, mods)
		run.game = g
		run.ais.clear()
		var kinds: Array = RunData.PERSONALITIES.keys()
		for s in n:
			run.ais[s] = CambioAI.new(s, kinds[(s + i) % kinds.size()], 0.3 + 0.07 * (i % 10), ["marked_deck", "xray", "pickpocket"] if s == 1 and i % 3 == 0 else [], 77 + i)
		run.new_run("AITEST")
		run._slams.clear()
		run._game_done = true
		g.start()
		run.play_out()
		check(g.phase == G.Phase.ENDED, "AI game %d finishes" % i)
		check(g.end_reason != "Stalled.", "AI game %d did not stall" % i)
		var total := g.deck.size() + g.discard.size()
		for s in n:
			total += g._cards_of(s).size()
		check(total == 52, "AI game %d card count (%d)" % [i, total])
	run.queue_free()


func test_snapshot_runs(print_only: bool) -> void:
	var lines := simulate_runs(SNAPSHOT_RUNS, false, false)
	if print_only:
		print("SNAPSHOT := [")
		for l in lines:
			print("\t%s," % JSON.stringify(l))
		print("]")
		return
	check(lines.size() == SNAPSHOT.size(), "snapshot has %d runs (got %d)" % [SNAPSHOT.size(), lines.size()])
	for i in mini(lines.size(), SNAPSHOT.size()):
		check(lines[i] == SNAPSHOT[i], "simulate_runs snapshot changed for run %d\n  expected %s\n  actual   %s" % [i, SNAPSHOT[i], lines[i]])


## Plays whole runs with an AI at the player seat and a simple shopping policy.
## Returns one summary line per run; `report` adds statistics and the save test.
func simulate_runs(count: int, verbose: bool, report: bool = true) -> Array:
	var run = RUN_SCRIPT.new()
	run.headless = true
	root.add_child(run)
	var summaries: Array = []
	var reached := {}
	var phase_tries := {}
	var phase_fails := {}
	var qual_scores: Array = []
	for r in count:
		run.autopilot = CambioAI.new(0, "shark", 0.75, [], 1)
		run.new_run("SIM%d" % r)
		check(run.s.screen == "intro" and run.s.stage == 1, "run starts at stage 1 intro")
		var guard := 0
		while guard < 400:
			guard += 1
			match run.s.screen:
				"intro", "game":
					run.start_game()
					run.play_out()
					var key := "%d:%s" % [run.s.stage, run.phase_name()]
					if run.phase_name() == "qualifier":
						qual_scores.append(run.game.scores[0])
					if run.s.screen == "result":
						phase_tries[key] = phase_tries.get(key, 0) + 1
						if not run.s.result.passed:
							phase_fails[key] = phase_fails.get(key, 0) + 1
					run.continue_after_game()
				"result":
					run.result_continue()
				"shop", "market":
					_auto_shop(run)
					run.leave_shop()
				"victory":
					run.end_run()
				"gameover":
					break
		check(run.s.screen == "gameover", "run %d reaches an end (screen %s)" % [r, run.s.screen])
		check(run.s.gold >= 0, "gold never negative")
		check(run.s.slots.size() <= RunData.MAX_SLOTS, "slot cap respected")
		reached[run.s.stage] = reached.get(run.s.stage, 0) + 1
		var summary := "SIM%d: stage=%d won=%s lives=%d gold=%d slots=%s deck=%d stats=%s" % [r, run.s.stage, run.s.won, run.s.lives, run.s.gold, str(run.s.slots), run.s.deck.size(), str(run.s.stats)]
		summaries.append(summary)
		if verbose:
			print(summary)
	if not report:
		run.queue_free()
		return summaries
	var avg := 0.0
	for x in qual_scores:
		avg += x
	if not qual_scores.is_empty():
		avg /= qual_scores.size()
	print("Stage reached: ", reached)
	print("Avg solo qualifier game score: %.1f over %d games" % [avg, qual_scores.size()])
	var keys: Array = phase_tries.keys()
	keys.sort()
	for k in keys:
		print("  %s  failed %d / %d" % [k, phase_fails.get(k, 0), phase_tries[k]])
	_test_save_roundtrip(run)
	run.queue_free()
	return summaries


func _auto_shop(run) -> void:
	for i in run.s.shop.offers.size():
		var o: Dictionary = run.s.shop.offers[i]
		if o.sold or run.price(o) > run.s.gold:
			continue
		if o.type == "item" and Content.def(o.id).kind == "charm":
			run.buy(i)
		elif o.type == "spell":
			for d in run.s.deck.size():
				if run.s.deck[d].spell == "" and run.s.deck[d].rank <= 3:
					run.buy(i, d)
					break
		elif o.type == "card" and CambioGame.point_value(o.card.rank, o.card.suit) <= 1:
			run.buy(i)
	# Removing high cards should work but respect the minimum.
	if run.s.gold >= run.removal_cost() + 6:
		for d in run.s.deck.size():
			if run.s.deck[d].rank == 13 and run.s.deck[d].suit in [1, 2]:
				check(run.remove_card(d) == "", "remove a red king")
				break


func _test_save_roundtrip(run) -> void:
	run.headless = true
	run.new_run("SAVEME")
	run.s.gold = 17
	run.s.slots = ["hourglass", "peek_potion"]
	run.s.deck[0].spell = "golden"
	run.save()
	var before: Dictionary = run.s.duplicate(true)
	run.s = {}
	check(run.load_run(), "save loads")
	check(run.s.gold == 17 and run.s.slots == ["hourglass", "peek_potion"], "save keeps gold and slots")
	check(typeof(run.s.stage) == TYPE_INT and typeof(run.s.deck[0].rank) == TYPE_INT, "save keeps int types")
	check(run.s.deck[0].spell == "golden" and run.s.deck.size() == before.deck.size(), "save keeps the deck")
	# Same seed gives the same shop.
	run.new_run("SEEDX")
	run.open_shop()
	var a: Array = run.s.shop.offers.duplicate(true)
	run.new_run("SEEDX")
	run.open_shop()
	check(str(a) == str(run.s.shop.offers), "seeded runs are deterministic")
	run.delete_save()
	check(not run.has_save(), "save deleted")
