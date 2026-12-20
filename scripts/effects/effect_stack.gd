class_name EffectStack
extends RefCounted
## Collects the stat effects of all content sources in a game and resolves them.
##
## An effect is a Dictionary:
##   {"stat": "turn_limit", "op": "add", "value": 2}
## Optional keys: "priority" (int), "target" ("self" | "opponents" | "all"),
## "min" / "max" (clamp the result of this effect), "per" and "if" (synergies, see below).
##
## Synergies: "per": "tag:economy" scales an add/mul effect by the number of owned sources
## with that tag (add: value * n, mul: value^n; "set" ignores it; gain_gold triggers read
## it via per_count()). "if": "tag_count(economy) >= 3" applies the effect only while the
## count holds (ops >= > <= < == !=). Counted are the sources registered for the effect's
## owner, except stage mods; owning a source twice counts twice.
##
## Resolution order: ascending priority, ties by registration order.
## Default priorities: add 100, mul 200, set 300.
##
## Hook effects have no "stat" but an "on" key instead (e.g. "score_card");
## they are read with hooks() and interpreted by ScoreRules:
##   {"on": "score_card", "if": "holder_is_enemy", "do": "add_value", "value": 5, "priority": 300}

const OP_ADD := "add"
const OP_MUL := "mul"
const OP_SET := "set"

const TARGET_SELF := "self"
const TARGET_OPPONENTS := "opponents"
const TARGET_ALL := "all"

const DEFAULT_PRIORITY := {OP_ADD: 100, OP_MUL: 200, OP_SET: 300}

## Valid names, the single source of truth for ContentValidator and the docs.
const OPS := [OP_ADD, OP_MUL, OP_SET]
const TARGETS := [TARGET_SELF, TARGET_OPPONENTS, TARGET_ALL]
## Run-level stats, read by Run.stat() for the player (never by a game seat).
const RUN_STATS := ["qualifier_threshold", "turn_cap", "phase_reward_bonus", "interest_cap", "shop_discount", "gold_gain"]
## Boss AI stats, read by CambioAI.
const AI_STATS := ["ai_reaction_mul", "ai_cheat_swaps", "ai_sees_top_deck"]
## Stats that hold a bool (only valid with op "set").
const FLAG_STATS := ["no_penalty", "ai_sees_top_deck"]
## Keys allowed in a stat effect.
const STAT_KEYS := ["stat", "op", "value", "priority", "target", "min", "max", "per", "if"]

const _COUNT_COND := "tag_count\\(([\\w-]+)\\)\\s*(>=|<=|==|!=|>|<)\\s*(-?\\d+)"

var _entries: Array = []
var _sources: Array = []  # [owner, content id] per registered source


## Registers the effects of one content source owned by `owner_seat`.
func add_source(owner_seat: int, effects: Array, source_id: String = "") -> void:
	if source_id != "":
		_sources.append([owner_seat, source_id])
	for e: Dictionary in effects:
		var op: String = e.get("op", "")
		var is_hook: bool = e.has("on") and not e.has("stat")
		if not is_hook and (not DEFAULT_PRIORITY.has(op) or not e.has("stat")):
			push_error("EffectStack: invalid effect from '%s': %s" % [source_id, str(e)])
			continue
		_entries.append({
			"owner": owner_seat,
			"source": source_id,
			"effect": e,
			"priority": int(e.get("priority", 0 if is_hook else DEFAULT_PRIORITY[op])),
			"order": _entries.size(),
		})


## Every stat name an effect may use: game-seat rules (CambioGame.DEFAULT_MODS), run stats, AI stats.
static func stat_names() -> Array:
	return CambioGame.DEFAULT_MODS.keys() + RUN_STATS + AI_STATS


func clear() -> void:
	_entries.clear()
	_sources.clear()


## Number of sources owned by `seat` that carry `tag` (stage mods excluded).
func tag_count(seat: int, tag: String) -> int:
	var n := 0
	for src: Array in _sources:
		if src[0] == seat and Content.has_id(src[1]):
			var d: Dictionary = Content.def(src[1])
			if d.type != "stage_mod" and tag in d.tags:
				n += 1
	return n


## Multiplier of a "per" spec ("" = 1, "tag:<tag>" = tag_count).
func per_count(seat: int, per: String) -> int:
	if per == "":
		return 1
	if per.begins_with("tag:"):
		return tag_count(seat, per.substr(4))
	push_error("EffectStack: unknown per '%s'" % per)
	return 0


static func is_count_condition(cond: String) -> bool:
	return cond.begins_with("tag_count(")


## Whether a count condition like "tag_count(economy) >= 3" holds for `seat` ("" = yes).
func holds(seat: int, cond: String) -> bool:
	if cond == "":
		return true
	var re := RegEx.create_from_string(_COUNT_COND)
	var m := re.search(cond)
	if m == null:
		push_error("EffectStack: unknown condition '%s'" % cond)
		return false
	var n := tag_count(seat, m.get_string(1))
	var rhs := int(m.get_string(3))
	match m.get_string(2):
		">=":
			return n >= rhs
		">":
			return n > rhs
		"<=":
			return n <= rhs
		"<":
			return n < rhs
		"==":
			return n == rhs
	return n != rhs


## Value of effect `e` owned by `seat` after "per" / "if" (0 if its condition fails).
func effect_value(seat: int, e: Dictionary) -> int:
	if not holds(seat, e.get("if", "")):
		return 0
	return int(e.get("value", 0)) * per_count(seat, e.get("per", ""))


## Resolves stat `name` for `seat`, starting from `base`.
func stat(seat: int, name: String, base: Variant = 0) -> Variant:
	var hits: Array = []
	for en: Dictionary in _entries:
		if en.effect.get("stat") == name and _applies(en, seat):
			hits.append(en)
	hits.sort_custom(_before)
	var v: Variant = base
	for en: Dictionary in hits:
		var e: Dictionary = en.effect
		if not holds(en.owner, e.get("if", "")):
			continue
		var n := per_count(en.owner, e.get("per", ""))
		match e.op:
			EffectStack.OP_ADD:
				v += e.get("value", 0) * n
			EffectStack.OP_MUL:
				for i in n:
					v *= e.get("value", 1)
			EffectStack.OP_SET:
				v = e.get("value")
		if e.has("min") and v < e.min:
			v = e.min
		if e.has("max") and v > e.max:
			v = e.max
	return v


func flag(seat: int, name: String) -> bool:
	return bool(stat(seat, name, false))


## Hook effects for event `on` that apply to `seat`, in resolution order.
func hooks(on: String, seat: int) -> Array:
	var hits: Array = []
	for en: Dictionary in _entries:
		if en.effect.get("on") == on and not en.effect.has("stat") and _applies(en, seat):
			hits.append(en)
	hits.sort_custom(_before)
	return hits.map(func(en: Dictionary) -> Dictionary: return en.effect)


## Trigger effects for event `on` of all owners, in resolution order. Unlike hooks()
## they are not filtered by seat: Triggers applies the effect's "who" instead.
func triggers(on: String) -> Array:
	var hits: Array = []
	for en: Dictionary in _entries:
		if en.effect.get("on") == on and not en.effect.has("stat"):
			hits.append(en)
	hits.sort_custom(_before)
	return hits.map(func(en: Dictionary) -> Dictionary:
		return {"effect": en.effect, "owner": en.owner, "source": en.source, "priority": en.priority, "order": en.order})


static func _before(a: Dictionary, b: Dictionary) -> bool:
	if a.priority != b.priority:
		return a.priority < b.priority
	return a.order < b.order


func _applies(en: Dictionary, seat: int) -> bool:
	match String(en.effect.get("target", TARGET_SELF)):
		TARGET_SELF:
			return seat == en.owner
		TARGET_OPPONENTS:
			return seat != en.owner
		TARGET_ALL:
			return true
	return false
