extends SceneTree
## Validates every content definition (typos in ops, events, actions, conditions, stats, tags ...).
##   godot --headless --path . --script res://tests/test_content.gd

var failures := 0


func _init() -> void:
	test_all_content()
	test_validator_catches_typos()
	print("RESULT: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func test_all_content() -> void:
	var errors := ContentValidator.validate_all()
	for msg: String in errors:
		print("  CONTENT ERROR: ", msg)
	check(errors.is_empty(), "all content is valid (%d errors)" % errors.size())


## The validator itself: each broken definition must produce a message naming the problem.
func test_validator_catches_typos() -> void:
	expect_error("charm", {"stat": "turn_limt", "op": "add", "value": 1}, "unknown stat 'turn_limt'")
	expect_error("charm", {"stat": "turn_limit", "op": "ad", "value": 1}, "unknown op 'ad'")
	expect_error("charm", {"stat": "turn_limit", "op": "add"}, "needs 'value'")
	expect_error("charm", {"stat": "turn_limit", "op": "add", "value": 1, "prio": 5}, "unknown key 'prio'")
	expect_error("charm", {"stat": "no_penalty", "op": "add", "value": 1}, "is a flag")
	expect_error("charm", {"stat": "peeks", "op": "add", "value": 1, "target": "everyone"}, "unknown target 'everyone'")
	expect_error("charm", {"stat": "peeks", "op": "add", "value": 1, "per": "tag:econmy"}, "unknown tag 'econmy'")
	expect_error("charm", {"stat": "peeks", "op": "add", "value": 1, "if": "tag_count(vision) => 2"}, "malformed condition")
	expect_error("charm", {"on": "match_succes", "do": "gain_gold", "value": 1}, "unknown event 'match_succes'")
	expect_error("charm", {"on": "match_success", "do": "gain_glod", "value": 1}, "unknown action 'gain_glod'")
	expect_error("charm", {"on": "match_success", "do": "gain_gold"}, "needs 'value'")
	expect_error("charm", {"on": "match_success", "who": "owne", "do": "waive_give"}, "unknown who 'owne'")
	expect_error("charm", {"on": "match_success", "if": "card_foriegn", "do": "waive_give"}, "unknown condition 'card_foriegn'")
	expect_error("charm", {"on": "game_start", "do": "waive_give"}, "unknown action 'waive_give' for event 'game_start'")
	expect_error("charm", {"on": "match_success", "do": "gain_gold", "value": 1, "text": "{sourc}"}, "unknown placeholder {sourc}")
	expect_error("charm", {"on": "score_card", "if": "hand_all_suit", "do": "set_value", "value": 1}, "unknown condition 'hand_all_suit'")
	expect_error("charm", {"on": "score_card", "if": "card_not_suit", "do": "set_value", "value": 1}, "needs an integer 'suit'")
	expect_error("charm", {"on": "use", "do": "add_turns", "value": 1}, "only for items/instants")
	expect_error("item", {"on": "game_start", "do": "add_turns", "value": 1}, "items only react to 'use'")
	expect_error("spell", {"on": "game_start", "do": "gain_gold", "value": 1}, "spells need a card")
	expect_error("stage_mod", {"stat": "turn_cap", "op": "add", "value": 1}, "must use \"target\": \"all\"")
	var bad := {"type": "charm", "name": "X", "desc": "d", "rarity": "epic", "price": 0, "tags": ["nope"], "effects": [{"stat": "peeks", "op": "add", "value": 1}]}
	var msgs := "\n".join(ContentValidator.validate_def("bad", bad))
	check(msgs.contains("unknown rarity 'epic'") and msgs.contains("positive integer 'price'") and msgs.contains("unknown tag 'nope'"), "validate_def reports rarity, price and tag problems")
	var boss_msgs := "\n".join(ContentValidator.validate_def("b", {"type": "boss", "name": "B", "cheat": "no_such_cheat"}))
	check(boss_msgs.contains("'no_such_cheat' is not a defined cheat"), "boss with an unknown cheat is reported")


func expect_error(type: String, effect: Dictionary, fragment: String) -> void:
	var msgs := "\n".join(ContentValidator.check_effect("test", type, effect))
	check(msgs.contains(fragment), "%s %s -> '%s' (got: %s)" % [type, str(effect), fragment, msgs])


func check(ok: bool, what: String) -> void:
	if ok:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)
