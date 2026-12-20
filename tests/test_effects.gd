extends SceneTree
## Unit tests for EffectStack. Run:
##   godot --headless --path . --script res://tests/test_effects.gd

const ES := preload("res://scripts/effects/effect_stack.gd")

const PLAYER := 0
const BOSS := 1

var failures := 0


func _init() -> void:
	test_ops_and_order()
	test_priority()
	test_targets()
	test_clamp_and_flags()
	test_legacy_cases()
	test_triggers()
	test_synergies()
	print("RESULT: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func test_triggers() -> void:
	var st := ES.new()
	st.add_source(0, [
		{"on": "match_success", "who": "owner", "do": "a", "priority": 5},
		{"on": "match_success", "who": "owner", "if": "card_foreign", "do": "b"},
		{"on": "match_success", "who": "enemy", "do": "c"},
		{"on": "game_start", "who": "owner", "if": "has_opponents", "do": "d"},
	], "charm_a")
	st.add_source(1, [{"on": "match_success", "who": "any", "do": "e"}], "charm_b")
	var names := func(ctx: Dictionary, on := "match_success", spell := "") -> Array:
		return Triggers.matching(on, ctx, st, spell).map(func(en: Dictionary) -> String: return en.effect["do"])
	check(names.call({"seat": 0, "holder": 0}) == ["e", "a"], "who owner / any, ordered by priority")
	check(names.call({"seat": 0, "holder": 1}) == ["b", "e", "a"], "card_foreign condition")
	check(names.call({"seat": 1, "holder": 1}) == ["c", "e"], "enemy fires for the other seat only")
	check(names.call({"seat": 0, "opponents": 0}, "game_start") == [], "has_opponents blocks solo games")
	check(names.call({"seat": 0, "opponents": 2}, "game_start") == ["d"], "has_opponents passes")
	check(Triggers.holds("has_turn_limit", {"turn_limit": 0}) == false and Triggers.holds("has_turn_limit", {"turn_limit": 5}) and Triggers.holds("", {}), "holds: has_turn_limit and empty condition")
	# A spell's effects belong to the card's owner and run after the stack on ties.
	check(names.call({"seat": 0, "holder": 0, "card_owner": 0}, "card_given", "anchor") == ["stick"], "spell fires for its owner")
	check(names.call({"seat": 1, "holder": 1, "card_owner": 0}, "card_given", "anchor") == [], "spell ignores other seats")
	check(names.call({"seat": 0, "holder": 0, "card_owner": -1}, "card_given", "anchor") == [], "ownerless card has no effect")
	# Chains: an action fires a child event; depth is capped.
	var chain := ES.new()
	chain.add_source(0, [{"on": "match_success", "who": "owner", "do": "loop"}], "looper")
	var count := [0]
	Triggers.fire("match_success", {"seat": 0}, chain, func(entry: Dictionary, ctx: Dictionary) -> void: _chain(chain, count, entry, ctx))
	check(count[0] == Triggers.MAX_DEPTH + 1, "chain is cut off by the depth limit (%d calls)" % count[0])


func test_synergies() -> void:
	var st := ES.new()
	st.add_source(0, Content.def("ledger").effects, "ledger")
	check(st.tag_count(0, "economy") == 1 and st.tag_count(1, "economy") == 0, "tag_count counts owned sources per seat")
	check(st.stat(0, "phase_reward_bonus", 0) == 1, "per tag: ledger counts itself")
	st.add_source(0, Content.def("piggy_bank").effects, "piggy_bank")
	st.add_source(0, Content.def("sticky_fingers").effects, "sticky_fingers")
	st.add_source(0, Content.def("open_book").effects, "open_book")
	st.add_source(1, Content.def("coupon").effects, "coupon")
	check(st.tag_count(0, "economy") == 3 and st.tag_count(0, "vision") == 0, "tag_count ignores stage mods and other seats")
	check(st.stat(0, "phase_reward_bonus", 0) == 3, "per tag scales with the count")
	st.add_source(0, Content.def("golden_touch").effects, "golden_touch")
	check(st.stat(0, "phase_reward_bonus", 0) == 4 + 3, "per effect stacks with plain effects")
	st.add_source(0, Content.def("piggy_bank").effects, "piggy_bank")
	check(st.tag_count(0, "economy") == 5, "duplicates count each time")
	# mul: value^n, zero count leaves the value alone; set ignores per.
	var m := ES.new()
	m.add_source(0, [_fx("x", "mul", 2, {"per": "tag:vision"})], "oracle")
	check(m.stat(0, "x", 3) == 6, "per mul: 2^1")
	m.add_source(0, [_fx("y", "mul", 2, {"per": "tag:nothing"}), _fx("y", "set", 5, {"per": "tag:nothing"})], "oracle")
	check(m.stat(0, "y", 3) == 5, "per mul with count 0 is skipped, set ignores per")
	# if: count conditions on stat effects, all comparison ops.
	var c := ES.new()
	c.add_source(0, [_fx("z", "add", 1, {"if": "tag_count(economy) >= 2"}), _fx("w", "add", 1, {"if": "tag_count(economy) == 1"})], "sticky_fingers")
	check(c.stat(0, "z", 0) == 0 and c.stat(0, "w", 0) == 1, "if count: >= fails, == holds")
	c.add_source(0, [], "coupon")
	check(c.stat(0, "z", 0) == 1 and c.stat(0, "w", 0) == 0, "if count re-evaluates with the stack")
	for cond: String in ["tag_count(economy) > 1", "tag_count(economy) <= 2", "tag_count(economy) < 3", "tag_count(economy) != 1"]:
		check(c.holds(0, cond), cond)
	check(not c.holds(0, "tag_count(economy) > 2") and not c.holds(0, "tag_count(vision) >= 1"), "count conditions that fail")
	# Triggers: tag_count in "if" uses the effect owner's stack.
	var t := ES.new()
	t.add_source(0, Content.def("informant").effects, "informant")
	var fires := func(seat := 0) -> int:
		return Triggers.matching("peek", {"seat": seat, "holder": 1}, t).size()
	check(fires.call() == 0, "informant alone (1 vision charm) does not fire")
	t.add_source(0, Content.def("third_eye").effects, "third_eye")
	check(fires.call() == 1 and fires.call(1) == 0, "informant fires with 2 vision charms, only for its owner")
	check(Triggers.holds("tag_count(vision) >= 2", {}, t, 0) and not Triggers.holds("tag_count(vision) >= 2", {}, t, 1), "Triggers.holds takes stack and owner")


func _chain(st: ES, count: Array, _entry: Dictionary, ctx: Dictionary) -> void:
	count[0] += 1
	Triggers.fire("match_success", Triggers.child(ctx), st, func(e: Dictionary, c: Dictionary) -> void: _chain(st, count, e, c))


func check(cond: bool, what: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: " + what)


func _fx(stat: String, op: String, value: Variant, extra: Dictionary = {}) -> Dictionary:
	var e := {"stat": stat, "op": op, "value": value}
	e.merge(extra)
	return e


func test_ops_and_order() -> void:
	var s := ES.new()
	check(s.stat(PLAYER, "turn_limit", 6) == 6, "no effects: base unchanged")
	s.add_source(PLAYER, [_fx("turn_limit", "add", 2)], "hourglass")
	check(s.stat(PLAYER, "turn_limit", 6) == 8, "add")
	check(s.stat(PLAYER, "peeks", 2) == 2, "other stats untouched")
	s.add_source(PLAYER, [_fx("turn_limit", "mul", 2)], "doubler")
	check(s.stat(PLAYER, "turn_limit", 6) == 16, "add before mul: (6+2)*2")
	s.add_source(PLAYER, [_fx("turn_limit", "set", 5)], "fixer")
	check(s.stat(PLAYER, "turn_limit", 6) == 5, "set after add/mul")
	# Registration order must not matter between ops.
	var r := ES.new()
	r.add_source(PLAYER, [_fx("peeks", "set", 99)], "oracle")
	r.add_source(PLAYER, [_fx("peeks", "add", 1)], "third_eye")
	check(r.stat(PLAYER, "peeks", 2) == 99, "set beats add regardless of registration order")
	# Same op and priority: later registration wins for set.
	var t := ES.new()
	t.add_source(PLAYER, [_fx("x", "set", 1)], "a")
	t.add_source(PLAYER, [_fx("x", "set", 2)], "b")
	check(t.stat(PLAYER, "x", 0) == 2, "equal priority: later registration applied last")
	var f := ES.new()
	f.add_source(PLAYER, [_fx("x", "mul", 1.5)])
	check(is_equal_approx(f.stat(PLAYER, "x", 2), 3.0), "mul with float")
	var bad := ES.new()
	bad.add_source(PLAYER, [{"stat": "x", "op": "bogus", "value": 1}], "broken")
	check(bad.stat(PLAYER, "x", 4) == 4, "invalid effect is ignored")


func test_priority() -> void:
	var s := ES.new()
	s.add_source(PLAYER, [_fx("x", "set", 30)], "late_reg_low")
	s.add_source(PLAYER, [_fx("x", "set", 10, {"priority": 100})], "explicit_early")
	check(s.stat(PLAYER, "x", 0) == 30, "explicit low priority is applied before default set")
	s.add_source(PLAYER, [_fx("x", "add", 5, {"priority": 400})], "very_late")
	check(s.stat(PLAYER, "x", 0) == 35, "explicit high priority add runs after set")


func test_targets() -> void:
	var s := ES.new()
	s.add_source(BOSS, [
		_fx("a", "add", 1),
		_fx("b", "add", 1, {"target": "opponents"}),
		_fx("c", "add", 1, {"target": "all"}),
	], "boss")
	check(s.stat(BOSS, "a", 0) == 1 and s.stat(PLAYER, "a", 0) == 0, "self targets only the owner")
	check(s.stat(BOSS, "b", 0) == 0 and s.stat(PLAYER, "b", 0) == 1 and s.stat(2, "b", 0) == 1, "opponents excludes the owner")
	check(s.stat(BOSS, "c", 0) == 1 and s.stat(PLAYER, "c", 0) == 1 and s.stat(2, "c", 0) == 1, "all targets everyone")


func test_clamp_and_flags() -> void:
	var s := ES.new()
	s.add_source(PLAYER, [_fx("peeks", "add", -5, {"min": 0})])
	check(s.stat(PLAYER, "peeks", 2) == 0, "min clamps")
	s.add_source(PLAYER, [_fx("gold", "add", 50, {"max": 10})])
	check(s.stat(PLAYER, "gold", 0) == 10, "max clamps")
	check(not s.flag(PLAYER, "no_penalty"), "unset flag is false")
	s.add_source(PLAYER, [_fx("no_penalty", "set", true)], "iron_gut")
	check(s.flag(PLAYER, "no_penalty"), "flag set")
	check(not s.flag(BOSS, "no_penalty"), "flag is per seat")
	check(s.stat(PLAYER, "no_penalty", false) == true, "flag via stat()")
	s.clear()
	check(not s.flag(PLAYER, "no_penalty"), "clear drops all sources")


## Maps the old _player_mods/_boss_mods rules of run.gd onto the pipeline.
func test_legacy_cases() -> void:
	var s := ES.new()
	s.add_source(PLAYER, [_fx("turn_limit", "add", 2)], "hourglass")
	s.add_source(PLAYER, [_fx("peeks", "add", 1)], "third_eye")
	check(s.stat(PLAYER, "turn_limit", 6) == 8 and s.stat(PLAYER, "peeks", 2) == 3, "hourglass +2, third eye +1")

	var o := ES.new()
	o.add_source(PLAYER, [_fx("peeks", "set", 99)], "oracle")
	o.add_source(PLAYER, [_fx("peeks", "add", 1)], "third_eye")
	o.add_source(BOSS, [_fx("peeks", "add", -1, {"target": "opponents", "min": 0, "priority": 400})], "blindfold")
	check(o.stat(PLAYER, "peeks", 2) == 98, "blindfold after oracle: 99 - 1")
	check(o.stat(BOSS, "peeks", 2) == 2, "blindfold doesn't hit the boss")

	var b := ES.new()
	b.add_source(PLAYER, [_fx("peeks", "add", 1)], "third_eye")
	b.add_source(BOSS, [_fx("peeks", "add", -1, {"target": "opponents", "min": 0, "priority": 400})], "blindfold")
	check(b.stat(PLAYER, "peeks", 2) == 2, "blindfold + third eye: 3 - 1")
	var z := ES.new()
	z.add_source(BOSS, [_fx("peeks", "add", -1, {"target": "opponents", "min": 0, "priority": 400})], "blindfold")
	check(z.stat(PLAYER, "peeks", 0) == 0, "blindfold never goes below 0")

	var x := ES.new()
	x.add_source(BOSS, [_fx("red_king", "set", 30, {"target": "opponents"})], "heavy_crown")
	check(x.stat(PLAYER, "red_king", -2) == 30, "heavy crown: red kings 30")
	x.add_source(PLAYER, [_fx("red_king", "set", 10, {"priority": 310})], "cold_hands")
	check(x.stat(PLAYER, "red_king", -2) == 10, "cold hands overrides heavy crown")

	var h := ES.new()
	h.add_source(BOSS, [_fx("hand_size", "set", 3), _fx("peeks", "set", 1), _fx("turn_limit", "add", -2)], "short_hand")
	h.add_source(BOSS, [_fx("turn_limit", "add", 2)], "overtime")
	h.add_source(BOSS, [_fx("peeks", "set", 3)], "xray")
	check(h.stat(BOSS, "turn_limit", 8) == 8, "overtime + short hand net 8 turns")
	check(h.stat(BOSS, "hand_size", 4) == 3, "short hand: hand size 3")
	check(h.stat(BOSS, "peeks", 2) == 3, "x-ray after short hand: 3 peeks")
	var k := ES.new()
	k.add_source(PLAYER, [{"on": "score_card", "do": "add_value", "value": 1, "priority": 50}, {"stat": "x", "op": "add", "value": 1}], "a")
	k.add_source(BOSS, [{"on": "score_card", "do": "mul_value", "value": 2, "target": "opponents", "priority": 10}, {"on": "score_hand", "do": "set_score", "value": 4}], "b")
	check(k.hooks("score_card", PLAYER).map(func(e): return e.do) == ["mul_value", "add_value"], "hooks: filtered by target, sorted by priority")
	check(k.hooks("score_hand", BOSS).size() == 1 and k.hooks("score_hand", PLAYER).is_empty(), "hooks: self target and event filter")
	check(k.stat(PLAYER, "x", 0) == 1 and k.hooks("x", PLAYER).is_empty(), "hook effects don't leak into stat() and vice versa")
