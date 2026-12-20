extends RefCounted
class_name ContentItems
## kind: "item" (single use in a game, takes a slot) or "instant" (applied on purchase).

const DATA := {
	"peek_potion": {"name": "Peek Potion", "kind": "item", "rarity": "common", "price": 3, "tags": ["vision"], "desc": "Use in a game: peek at one of your cards."},
	"opera_glass": {"name": "Opera Glass", "kind": "item", "rarity": "common", "price": 3, "tags": ["vision"], "desc": "Use in a game: peek at one opponent card."},
	"sand_timer": {"name": "Sand Timer", "kind": "item", "rarity": "common", "price": 3, "tags": ["tempo"], "desc": "Use in a game: +3 turns for this game."},
	"heart": {"name": "Heart", "kind": "instant", "rarity": "rare", "price": 9, "tags": ["defense"], "desc": "+1 life."},
}
