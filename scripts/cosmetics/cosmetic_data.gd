class_name CosmeticData
## Registry of playable characters and hats. Content is added here later;
## everything else (menu, saving, the table) reads from it.
##
## ---------------------------------------------------------------------------
## Adding a CHARACTER: append an entry to CHARACTERS (max CHARACTER_SLOTS).
##   "id":    unique, stable string (saved to disk)
##   "name":  shown in the menu
##   "desc":  one line shown under the preview
##   "scene": res:// path to a .tscn whose root is a Node3D, about 1.2 m tall,
##            facing -Z, origin at the body's center (like the default capsule).
##            The scene may contain:
##              "Head"      Node3D  - bobs and turns while idle (optional)
##              "HatAnchor" Node3D  - hats attach here; put it on top of the head
##              meshes in group "eyes" - glow red on the character's turn (optional)
##   "hat_offset": Vector3 (optional) nudges every hat for this character
##   "hat_scale":  float   (optional) scales every hat for this character
##   Omit "scene" to use the default shadow figure (handy while prototyping).
##
## Adding a HAT: add an entry to HATS keyed by its id.
##   "name", "desc" as above
##   "scene":    res:// path to a .tscn (root Node3D, origin at the hat's base, facing -Z)
##   "offset":   Vector3 (optional) position relative to the HatAnchor
##   "rotation": Vector3 (optional) euler radians
##   "scale":    float   (optional)
##   "only_for": Array of character ids (optional); empty or missing = fits everyone
## ---------------------------------------------------------------------------

const CHARACTER_SLOTS := 4

## "" = the procedural shadow figure, used when nothing is chosen or an id is unknown.
const DEFAULT_CHARACTER := ""
const NO_HAT := ""

const CHARACTERS: Array[Dictionary] = [
	# Placeholder - replace with real characters.
	{"id": "robot", "name": "Robot", "desc": "Placeholder character. Beep boop, low scores only.", "scene": "res://characters/robot.tscn"},
]

const HATS := {
	# Placeholders - replace with real hats.
	"top_hat": {"name": "Top Hat", "desc": "Placeholder hat.", "scene": "res://hats/top_hat.tscn"},
	"party_hat": {"name": "Party Hat", "desc": "Placeholder hat.", "scene": "res://hats/party_hat.tscn", "rotation": Vector3(0, 0, 0.25), "offset": Vector3(0.03, 0, 0)},
}


static func character(id: String) -> Dictionary:
	for c in CHARACTERS:
		if c.id == id:
			return c
	return {}


static func hat(id: String) -> Dictionary:
	return HATS.get(id, {})


static func hat_fits(hat_id: String, character_id: String) -> bool:
	var h := hat(hat_id)
	if h.is_empty():
		return false
	var only: Array = h.get("only_for", [])
	return only.is_empty() or only.has(character_id)


## Shape-only cleanup: normalises anything into a {character, hat} dictionary of short strings.
static func clean(look: Variant) -> Dictionary:
	if not look is Dictionary:
		return {"character": DEFAULT_CHARACTER, "hat": NO_HAT}
	return {"character": str(look.get("character", "")).left(32), "hat": str(look.get("hat", "")).left(32)}


## Turns any (possibly stale or unknown) loadout into one this client can render.
static func sanitize(look: Variant) -> Dictionary:
	var l := clean(look)
	var out := {"character": DEFAULT_CHARACTER, "hat": NO_HAT}
	if not character(l.character).is_empty():
		out.character = l.character
	if hat_fits(l.hat, out.character):
		out.hat = l.hat
	return out
