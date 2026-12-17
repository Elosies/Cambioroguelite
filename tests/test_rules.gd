extends SceneTree
## Run: godot --headless --path . --script res://tests/test_rules.gd

var failures := 0


func _init() -> void:
	test_deal_and_peek()
	test_turn_and_abilities()
	test_queen_swap()
	test_discard_pile_must_swap()
	test_first_match_locks()
	test_failed_match_penalty()
	test_match_other_and_give()
	test_cambio_final_round()
	test_private_view()
	test_disconnect_current()
	test_random_games()
	print("RESULT: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)


func new_game(n: int, seed_: int = 42) -> CambioGame:
	var names: Array = []
	for i in n:
		names.append("P%d" % i)
	var g := CambioGame.new(names, seed_)
	g.start()
	return g


func finish_peeks(g: CambioGame) -> void:
	for s in g.seat_count():
		g.peek_initial(s, g.hands[s][0])
		g.peek_initial(s, g.hands[s][1])


## Force a specific rank at the given hand slot / deck top by swapping card data.
func set_rank(g: CambioGame, id: int, rank: int, suit: int = 0) -> void:
	g.cards[id] = {"rank": rank, "suit": suit}


func test_deal_and_peek() -> void:
	var g := new_game(4)
	check(g.deck.size() == 52 - 16, "deck after deal")
	for s in 4:
		check(g.hands[s].size() == 4, "4 cards each")
	check(g.draw_deck(0) != "", "no drawing during peek")
	check(g.peek_initial(0, g.hands[1][0]) != "", "cannot peek other's card at start")
	g.peek_initial(0, g.hands[0][0])
	g.peek_initial(0, g.hands[0][1])
	check(g.peek_initial(0, g.hands[0][2]) != "", "only two peeks")
	var ev := g.take_events()
	var reveals := ev.filter(func(e): return e.type == "reveal")
	check(reveals.size() == 2 and reveals.all(func(e): return e.to == 0), "peek reveals only to self")
	for s in range(1, 4):
		g.peek_initial(s, g.hands[s][0])
		g.peek_initial(s, g.hands[s][1])
	check(g.phase == CambioGame.Phase.PLAY and g.current == 0, "play starts with seat 0")


func test_turn_and_abilities() -> void:
	var g := new_game(3)
	finish_peeks(g)
	check(g.draw_deck(1) != "", "not your turn")
	set_rank(g, g.deck.back(), 7)
	check(g.draw_deck(0) == "", "draw")
	check(g.discard_held(0) == "", "discard 7")
	check(g.turn_state == CambioGame.Turn.PEEK_OWN, "7 grants own peek")
	check(g.ability_peek(0, g.hands[1][0]) != "", "7 can't peek others")
	g.take_events()
	check(g.ability_peek(0, g.hands[0][2]) == "", "7 own peek")
	check(g.current == 1, "turn advances after peek")
	set_rank(g, g.deck.back(), 8)
	g.draw_deck(1)
	g.discard_held(1)
	check(g.turn_state == CambioGame.Turn.PEEK_OTHER, "8 grants other peek")
	check(g.ability_peek(1, g.hands[1][0]) != "", "8 can't peek own")
	check(g.ability_peek(1, g.hands[2][3]) == "", "8 peeks other")
	check(g.current == 2, "advance after 8")
	set_rank(g, g.deck.back(), 5)
	g.draw_deck(2)
	var old: int = g.hands[2][1]
	var drawn: int = g.held
	check(g.swap_held(2, old) == "", "swap")
	check(g.hands[2][1] == drawn and g.discard.back() == old, "swap puts drawn in slot, old on pile")
	check(g.current == 0, "turn wraps")


func test_queen_swap() -> void:
	var g := new_game(3)
	finish_peeks(g)
	set_rank(g, g.deck.back(), 12)
	g.draw_deck(0)
	g.discard_held(0)
	check(g.turn_state == CambioGame.Turn.SWAP_OWN, "queen grants a swap")
	check(g.ability_swap(0, g.hands[1][0]) != "", "queen: pick your own card first")
	var a: int = g.hands[0][1]
	var b: int = g.hands[2][3]
	g.take_events()
	check(g.ability_swap(0, a) == "", "queen picks own card")
	check(g.turn_state == CambioGame.Turn.SWAP_OTHER and g.current == 0, "then picks another player's card")
	check(g.ability_swap(0, g.hands[0][2]) != "", "queen: second pick can't be your own")
	check(g.ability_swap(0, b) == "", "queen swaps")
	check(g.hands[0][1] == b and g.hands[2][3] == a, "cards trade slots")
	check(not g.take_events().any(func(e): return e.type == "reveal"), "queen swap is blind")
	check(g.current == 1, "turn advances after the swap")
	set_rank(g, g.deck.back(), 12)
	g.draw_deck(1)
	g.discard_held(1)
	g.stuck[g.hands[1][0]] = true
	check(g.ability_swap(1, g.hands[1][0]) != "", "anchored card can't be swapped away")
	check(g.skip_ability(1) == "", "queen swap can be skipped")
	check(g.current == 2, "advance after skipping")


func test_discard_pile_must_swap() -> void:
	var g := new_game(2)
	finish_peeks(g)
	check(g.take_discard(0) != "", "empty pile can't be taken")
	g.draw_deck(0)
	set_rank(g, g.held, 4)
	g.discard_held(0)
	check(g.take_discard(1) == "", "take from pile")
	check(not g.match_open, "taking the top closes matching")
	check(g.discard_held(1) != "", "pile card can't be discarded")
	check(g.swap_held(1, g.hands[1][0]) == "", "pile card swapped")


func test_first_match_locks() -> void:
	var g := new_game(3)
	finish_peeks(g)
	g.draw_deck(0)
	set_rank(g, g.held, 9)
	set_rank(g, g.hands[1][0], 9)
	set_rank(g, g.hands[2][0], 9)
	g.discard_held(0)
	set_rank(g, g.hands[1][1], 9)
	var a: int = g.hands[1][0]
	var a2: int = g.hands[1][1]
	var b: int = g.hands[2][0]
	check(g.attempt_match(1, a) == "", "first match")
	check(g.hands[1][0] == null and g.discard.back() == a, "matched card moved to pile")
	check(g.match_owner == 1, "first matcher owns the pile")
	check(g.attempt_match(2, b) != "", "second matcher is locked out")
	check(g.hands[2][0] == b, "locked-out card untouched")
	check(g.attempt_match(1, a2) == "", "first matcher can match again")
	check(g.hands[1][1] == null and g.discard.back() == a2, "second match moved to pile")
	check(g.attempt_match(2, b) != "", "others stay locked out after repeat match")
	g.draw_deck(1)
	set_rank(g, g.held, 9)
	g.discard_held(1)
	check(g.attempt_match(2, b) == "", "window reopens on next discard")


func test_failed_match_penalty() -> void:
	var g := new_game(2)
	finish_peeks(g)
	g.draw_deck(0)
	set_rank(g, g.held, 3)
	set_rank(g, g.hands[1][2], 10)
	g.discard_held(0)
	g.take_events()
	check(g.attempt_match(1, g.hands[1][2]) == "", "failed attempt is processed")
	check(g.hands[1].size() == 5, "penalty card added")
	var ev := g.take_events()
	check(ev.any(func(e): return e.type == "reveal" and e.to == -1), "failed card revealed to all")
	check(g.match_open, "failure doesn't lock the window")


func test_match_other_and_give() -> void:
	var g := new_game(2)
	finish_peeks(g)
	g.draw_deck(0)
	set_rank(g, g.held, 6)
	set_rank(g, g.hands[0][3], 6)
	g.discard_held(0)
	var target: int = g.hands[0][3]
	check(g.attempt_match(1, target) == "", "match opponent's card")
	check(g.pending_gives.has(1), "matcher owes a card")
	check(g.draw_deck(1) != "", "must give before drawing")
	check(g.give_card(1, g.hands[0][0]) != "", "must give own card")
	var given: int = g.hands[1][2]
	check(g.give_card(1, given) == "", "give")
	check(g.hands[0][3] == given and g.hands[1][2] == null, "given card fills the empty slot")
	check(g.draw_deck(1) == "", "can play after giving")


func test_cambio_final_round() -> void:
	var g := new_game(3)
	finish_peeks(g)
	check(g.call_cambio(0) == "", "call cambio")
	check(g.call_cambio(1) != "", "second cambio refused")
	for s in [1, 2]:
		g.draw_deck(s)
		set_rank(g, g.held, 2)
		g.discard_held(s)
	check(g.phase == CambioGame.Phase.ENDED, "round ends when turn returns to caller")
	var v := g.view_for(1)
	var all_known := true
	for seat in v.seats:
		for id in seat.hand:
			if id != null and not v.faces.has(id):
				all_known = false
	check(all_known, "all cards revealed at the end")
	check(g.winners().size() >= 1, "winner computed")


func test_private_view() -> void:
	var g := new_game(2)
	finish_peeks(g)
	g.draw_deck(0)
	check(g.view_for(0).faces.has(g.held), "drawer sees held card")
	check(not g.view_for(1).faces.has(g.held), "others don't see held card")
	for id in g.hands[0]:
		check(not g.view_for(1).faces.has(id), "hand cards hidden")


func test_disconnect_current() -> void:
	var g := new_game(3)
	finish_peeks(g)
	g.draw_deck(0)
	g.remove_seat(0)
	check(g.current == 1 and g.held == -1, "disconnect passes the turn")
	g.remove_seat(2)
	check(g.phase == CambioGame.Phase.ENDED, "one player left ends round")


## Random legal play must never error out or corrupt card counts.
func test_random_games() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for game_i in 300:
		var n := rng.randi_range(2, 4)
		var g := new_game(n, game_i + 1)
		finish_peeks(g)
		var steps := 0
		while g.phase != CambioGame.Phase.ENDED and steps < 2000:
			steps += 1
			g.take_events()
			var seat := rng.randi_range(0, n - 1)
			var roll := rng.randf()
			var hand_cards: Array = g.hands[seat].filter(func(x): return x != null)
			var any_owner := rng.randi_range(0, n - 1)
			var any_cards: Array = g.hands[any_owner].filter(func(x): return x != null)
			if roll < 0.1 and not any_cards.is_empty():
				g.attempt_match(seat, any_cards.pick_random())
			elif roll < 0.15 and not hand_cards.is_empty():
				g.give_card(seat, hand_cards.pick_random())
			elif roll < 0.17 and steps > 60:
				g.call_cambio(g.current)
			elif roll < 0.18 and steps > 100:
				g.remove_seat(seat)
			else:
				var c := g.current
				var own: Array = g.hands[c].filter(func(x): return x != null)
				match g.turn_state:
					CambioGame.Turn.AWAIT_DRAW:
						if g.pending_gives.has(c):
							g.give_card(c, own.pick_random())
						elif rng.randf() < 0.3:
							g.take_discard(c)
						else:
							g.draw_deck(c)
					CambioGame.Turn.HOLDING_DECK:
						if rng.randf() < 0.5 or own.is_empty():
							g.discard_held(c)
						else:
							g.swap_held(c, own.pick_random())
					CambioGame.Turn.HOLDING_DISCARD:
						g.swap_held(c, own.pick_random())
					CambioGame.Turn.PEEK_OWN, CambioGame.Turn.PEEK_OTHER:
						g.skip_ability(c)
					CambioGame.Turn.SWAP_OWN, CambioGame.Turn.SWAP_OTHER:
						var pool: Array = own if g.turn_state == CambioGame.Turn.SWAP_OWN else any_cards
						if rng.randf() < 0.3 or pool.is_empty():
							g.skip_ability(c)
						else:
							g.ability_swap(c, pool.pick_random())
			var total := g.deck.size() + g.discard.size() + (1 if g.held != -1 else 0)
			for s in n:
				total += g.hands[s].filter(func(x): return x != null).size()
			if total != 52:
				check(false, "card count %d in game %d" % [total, game_i])
				return
		check(g.phase == CambioGame.Phase.ENDED, "random game %d ends (steps %d)" % [game_i, steps])
