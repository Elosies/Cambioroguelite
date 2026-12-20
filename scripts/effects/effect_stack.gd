class_name EffectStack
extends RefCounted
## Collects the stat effects of all content sources in a game and resolves them.
##
## An effect is a Dictionary:
##   {"stat": "turn_limit", "op": "add", "value": 2}
## Optional keys: "priority" (int), "target" ("self" | "opponents" | "all"),
## "min" / "max" (clamp the result of this effect).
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

var _entries: Array = []


## Registers the effects of one content source owned by `owner_seat`.
func add_source(owner_seat: int, effects: Array, source_id: String = "") -> void:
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


func clear() -> void:
	_entries.clear()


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
		match e.op:
			EffectStack.OP_ADD:
				v += e.get("value", 0)
			EffectStack.OP_MUL:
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
