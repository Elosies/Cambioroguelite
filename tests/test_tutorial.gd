extends SceneTree
## Run: godot --headless --path . --script res://tests/test_tutorial.gd
## Plays RunData.TUTORIAL_SCRIPT against the real AI and checks every scripted step.

const RUN_SCRIPT := preload("res://scripts/run/run.gd")
const YOU := 0
const AI := 1

var failures := 0
var g: CambioGame
var ai: CambioAI


func _init() -> void:
	# Card ids and the AI's rng depend on the seed; the script must not.
	for seed_ in range(1, 26):
		g = CambioGame.new(["You", "Teacher"], seed_ * 7919)
		g.start(RunData.tutorial_deck(), true, YOU)
		ai = CambioAI.new(AI, "cautious", 1.0, [], seed_)
		play()
	test_run_flow()
	print("RESULT: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)


func is_card(id, rank: int, suit: int) -> bool:
	return id != null and id != -1 and g.cards[id].rank == rank and g.cards[id].suit == suit


func slot(seat: int, i: int):
	return g.hands[seat][i]


func top() -> int:
	return g.discard.back()


func you(action: String, card_id: int = -1) -> void:
	var err := g.apply(YOU, action, card_id)
	check(err == "", "you %s: %s" % [action, err])
	no_ai_slam()


## Like Run._flush(): reveals reach the AI's memory, and the AI checks for a slam
## whenever the pile changes.
func no_ai_slam() -> void:
	for e in g.take_events():
		if e.type == "reveal" and (e.to == -1 or e.to == AI):
			ai.remember(e.card, e.rank, e.suit)
	check(ai.match_choice(g) == -1, "the AI should never slam in the tutorial")


func ai_turn() -> void:
	check(g.current == AI, "it should be the AI's turn")
	var guard := 0
	while g.phase == CambioGame.Phase.PLAY and g.current == AI and guard < 10:
		var d := ai.decide(g)
		check(not d.is_empty(), "AI has a move")
		check(g.apply(AI, d[0], d[1]) == "", "AI %s" % d[0])
		no_ai_slam()
		guard += 1


func play() -> void:
	check(is_card(slot(YOU, 2), 13, 1) and is_card(slot(AI, 3), 10, 3), "deal is stacked")
	# Peek.
	you("peek_initial", slot(YOU, 0))
	you("peek_initial", slot(YOU, 1))
	while g.phase == CambioGame.Phase.PEEK:
		var d := ai.decide(g)
		check(g.apply(AI, d[0], d[1]) == "", "AI peeks")
		no_ai_slam()
	check(g.current == YOU, "you start")

	# 1. Draw and swap.
	you("draw")
	check(is_card(g.held, 2, 2), "1: you draw the 2 of Hearts")
	you("swap", slot(YOU, 1))
	# 2. AI discards a 6: match your own.
	ai_turn()
	check(is_card(top(), 6, 3), "2: AI discards the 6 of Spades")
	you("match", slot(YOU, 0))
	check(slot(YOU, 0) == null, "2: your 6 is matched away")
	# 3. A 7 lets you peek at your own card.
	you("draw")
	check(is_card(g.held, 7, 2), "3: you draw a 7")
	you("discard")
	check(g.turn_state == CambioGame.Turn.PEEK_OWN, "3: 7 gives a peek")
	you("ability_peek", slot(YOU, 2))
	# 4. AI throws away its black King.
	ai_turn()
	check(is_card(top(), 13, 3), "4: AI discards the black King")
	# 5. Take it from the pile instead of your unknown card.
	you("take_discard")
	you("swap", slot(YOU, 3))
	check(is_card(slot(YOU, 3), 13, 3) and is_card(top(), 5, 2), "5: black King in, unknown 5 out")
	# 6. AI discards a Jack.
	ai_turn()
	check(is_card(top(), 11, 0), "6: AI discards a Jack")
	# 7. A Queen swaps your red King for an AI card, blind.
	you("draw")
	check(is_card(g.held, 12, 2), "7: you draw a Queen")
	you("discard")
	check(g.turn_state == CambioGame.Turn.SWAP_OWN, "7: Queen gives a swap")
	you("ability_swap", slot(YOU, 2))
	you("ability_swap", slot(AI, 1))
	check(is_card(slot(YOU, 2), 4, 0) and is_card(slot(AI, 1), 13, 1), "7: red King goes to the AI")
	# 8. AI discards a 9.
	ai_turn()
	check(is_card(top(), 9, 0), "8: AI discards a 9")
	# 9. An 8 lets you peek at an opponent's card.
	you("draw")
	check(is_card(g.held, 8, 1), "9: you draw an 8")
	you("discard")
	check(g.turn_state == CambioGame.Turn.PEEK_OTHER, "9: 8 gives a peek at the AI")
	you("ability_peek", slot(AI, 3))
	# 10. AI discards a 10: match its 10 and give it your unknown card.
	ai_turn()
	check(is_card(top(), 10, 2), "10: AI discards a 10")
	you("match", slot(AI, 3))
	check(g.pending_gives.has(YOU), "10: you owe the AI a card")
	you("give", slot(YOU, 2))
	check(is_card(slot(AI, 3), 4, 0), "10: AI now holds the 4 you got with the Queen")
	# 11. Call Cambio; the AI's last turn ends the round.
	you("cambio")
	ai_turn()
	check(is_card(top(), 9, 2), "12: AI discards a 9 on its last turn")
	check(g.phase == CambioGame.Phase.ENDED, "round over")
	check(g.scores[YOU] == 1 and g.scores[AI] == 29, "scores 1 vs 29, got %s" % [g.scores])
	check(g.winners() == [YOU], "you win")


## Plays Tutorial.STEPS through Run exactly like the game scene would.
func test_run_flow() -> void:
	var run = RUN_SCRIPT.new()
	run.headless = true
	root.add_child(run)
	var errors: Array = []
	run.error_message.connect(func(t): errors.append(t))
	run.start_tutorial()
	run.send_action("draw")
	check(errors.size() == 1 and run.game.phase == CambioGame.Phase.PEEK, "flow: off-script action refused")
	run.send_action("peek_initial", run.game.hands[YOU][3])
	check(errors.size() == 2 and run._tut.step == 0, "flow: wrong card refused")
	errors.clear()
	var guard := 0
	while not run._tut.done() and guard < 200:
		guard += 1
		var step: int = run._tut.step
		if run._tut.is_ai_step():
			check(run.view.tutorial.waiting, "flow %d: view says waiting" % step)
			run.send_action("draw")
			check(errors.size() == 1, "flow %d: you can't act on the Teacher's step" % step)
			errors.clear()
			run._ai_turn(AI, run.ais[AI])
			continue
		var st: Dictionary = run._tut.current()
		check(run.view.tutorial.action == st.action, "flow %d: view shows the step" % step)
		run.send_action(st.action, run._tut.target_card(run.game))
		check(errors.is_empty() and run._tut.step > step, "flow %d (%s): %s" % [step, st.action, errors])
		errors.clear()
	check(run._tut.done(), "flow: every step done (stopped at %d)" % run._tut.step)
	check(run.game.phase == CambioGame.Phase.ENDED and run.game.winners() == [YOU], "flow: you win")
	check(run.view.run.summary.passed, "flow: summary says complete")
	check(run.s.is_empty(), "flow: no run state created")
	run.continue_after_game()
	check(not run.tutorial and run.game == null, "flow: continue leaves the tutorial")
	run.queue_free()
