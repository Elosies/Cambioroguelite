extends RefCounted
class_name ContentItems
## kind: "item" (single use in a game, takes a slot) or "instant" (applied on purchase).
## Items carry "use" effects, instants "purchase" effects (see Triggers).

const DATA := {
	"peek_potion": {"name": "Peek Potion", "kind": "item", "rarity": "common", "price": 3, "tags": ["vision"], "desc": "Use in a game: peek at one of your cards.", "effects": [{"on": "use", "do": "grant_peek", "mode": "own", "text": "You drink a Peek Potion. Click one of your cards to peek."}]},
	"opera_glass": {"name": "Opera Glass", "kind": "item", "rarity": "common", "price": 3, "tags": ["vision"], "desc": "Use in a game: peek at one opponent card.", "effects": [{"on": "use", "if": "has_opponents", "fail": "There's nobody to spy on.", "do": "grant_peek", "mode": "other", "text": "Opera Glass ready. Click an opponent's card to peek."}]},
	"sand_timer": {"name": "Sand Timer", "kind": "item", "rarity": "common", "price": 3, "tags": ["tempo"], "desc": "Use in a game: +3 turns for this game.", "effects": [{"on": "use", "if": "has_turn_limit", "fail": "No turn limit to extend.", "do": "add_turns", "value": 3}]},
	"heart": {"name": "Heart", "kind": "instant", "rarity": "rare", "price": 9, "tags": ["defense"], "desc": "+1 life.", "effects": [{"on": "purchase", "do": "gain_life", "value": 1}]},
}
