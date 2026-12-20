extends RefCounted
class_name Content
## Central registry for all run content (charms, items, spells, cheats, bosses).
## Every definition gets `id`, `type` and `tags` filled in. `type` is one of
## "charm", "item", "instant", "spell", "cheat", "stage_mod", "boss". Ids are globally unique and
## are what savegames store. Iteration order is declaration order (it drives RNG rolls).
## Note: GDScript can't have a static `get()` (clashes with Object.get), hence `def()`.

static var _defs := {}

## Valid tags (the "tags" of every content). Add new ones here; the validator rejects others.
const TAGS := ["tempo", "vision", "defense", "match", "economy", "kings", "score", "curse", "hearts"]
## Keys a content definition may have (`id` and `type` are filled in by the registry).
const FIELDS := ["id", "type", "name", "kind", "rarity", "price", "tags", "desc", "effects", "color", "signature", "cheat", "cheats", "scene", "tier"]
static var _ids_by_type := {}
static var _bosses: Array = []


static func def(id: String) -> Dictionary:
	_ensure()
	assert(_defs.has(id), "Unknown content id: %s" % id)
	return _defs[id]


static func has_id(id: String) -> bool:
	_ensure()
	return _defs.has(id)


## Ids of one type, in declaration order.
static func ids(type: String) -> Array:
	_ensure()
	return _ids_by_type.get(type, []).duplicate()


## Charms, items and instants: everything the shop sells as an "item" offer.
static func shop_ids() -> Array:
	return ids("charm") + ids("item") + ids("instant")


## Tags of one content as display text, e.g. "#economy #match" ("" if untagged).
static func tags_text(id: String) -> String:
	return " ".join(def(id).tags.map(func(t: String) -> String: return "#" + t))


static func with_tag(tag: String) -> Array:
	_ensure()
	var out: Array = []
	for id in _defs:
		if tag in _defs[id].tags:
			out.append(id)
	return out


## Boss definitions in roster order (runs refer to bosses by index).
static func bosses() -> Array:
	_ensure()
	return _bosses


static func _ensure() -> void:
	if not _defs.is_empty():
		return
	_register(ContentCharms.DATA, "")
	_register(ContentItems.DATA, "")
	_register(ContentSpells.DATA, "spell")
	_register(ContentCheats.DATA, "cheat")
	_register(ContentStageMods.DATA, "stage_mod")
	for b in ContentBosses.LIST:
		var d: Dictionary = b.duplicate()
		d.type = "boss"
		_add(d.id, d)
		_bosses.append(_defs[d.id])


## `type` is "" for definitions that carry their own `kind`.
static func _register(data: Dictionary, type: String) -> void:
	for id in data:
		var d: Dictionary = data[id].duplicate()
		d.type = type if type != "" else d.kind
		_add(id, d)


static func _add(id: String, d: Dictionary) -> void:
	assert(not _defs.has(id), "Duplicate content id: %s" % id)
	d.id = id
	if not d.has("tags"):
		d.tags = []
	_defs[id] = d
	if not _ids_by_type.has(d.type):
		_ids_by_type[d.type] = []
	_ids_by_type[d.type].append(id)
