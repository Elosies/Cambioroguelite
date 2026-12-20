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
		if not DEFAULT_PRIORITY.has(op) or not e.has("stat"):
			push_error("EffectStack: invalid effect from '%s': %s" % [source_id, str(e)])
			continue
		_entries.append({
			"owner": owner_seat,
			"source": source_id,
			"effect": e,
			"priority": int(e.get("priority", DEFAULT_PRIORITY[op])),
			"order": _entries.size(),
		})


func clear() -> void:
	_entries.clear()


## Resolves stat `name` for `seat`, starting from `base`.
func stat(seat: int, name: String, base: Variant = 0) -> Variant:
	var hits: Array = []
	for en: Dictionary in _entries:
		if en.effect.stat == name and _applies(en, seat):
			hits.append(en)
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.priority != b.priority:
			return a.priority < b.priority
		return a.order < b.order)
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


func _applies(en: Dictionary, seat: int) -> bool:
	match String(en.effect.get("target", TARGET_SELF)):
		TARGET_SELF:
			return seat == en.owner
		TARGET_OPPONENTS:
			return seat != en.owner
		TARGET_ALL:
			return true
	return false
