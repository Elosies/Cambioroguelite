extends SceneTree
## Singleplayer tests: new rule modifiers/spells plus headless roguelite run
## simulations (an AI plays the player seat).
##   godot --headless --path . --script res://tests/test_run.gd [-- --runs=20 --verbose]

const G := preload("res://scripts/core/cambio_game.gd")
const RUN_SCRIPT := preload("res://scripts/run/run.gd")

var failures := 0


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	test_turn_limit()
	test_solo_cambio()
	test_hand_size_and_peeks()
	test_spells()
	test_anchor()
	test_mods()
	test_heartbound()
	test_cheat_swap()
	test_custom_deck()
	test_ai_games()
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
	g.cards[id] = {"rank": rank, "suit": suit, "spell": spell}


func test_spells() -> void:
	var g := G.new(["P", "AI"], 21)
	g.spell_owner = 0
	g.start()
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
	g.spell_owner = 0
	g.start()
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
	g2.spell_owner = 0
	g2.start()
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
	var g := G.new(["P", "AI"], 41, [{"no_penalty": true, "red_king": 10, "score_offset": -2, "free_give": true}, {"midas": true}])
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
	var g := G.new(["P", "Heiress"], 43, [{"double_off_suit": true}, {"hearts_four": true, "score_offset": -1}])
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


## Plays whole runs with an AI at the player seat and a simple shopping policy.
func simulate_runs(count: int, verbose: bool) -> void:
	var run = RUN_SCRIPT.new()
	run.headless = true
	root.add_child(run)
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
		if verbose:
			print("run %d: stage %d won=%s gold=%d slots=%s deck=%d stats=%s" % [r, run.s.stage, run.s.won, run.s.gold, str(run.s.slots), run.s.deck.size(), str(run.s.stats)])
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


func _auto_shop(run) -> void:
	for i in run.s.shop.offers.size():
		var o: Dictionary = run.s.shop.offers[i]
		if o.sold or run.price(o) > run.s.gold:
			continue
		if o.type == "item" and RunData.SHOP_ITEMS[o.id].kind == "charm":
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
