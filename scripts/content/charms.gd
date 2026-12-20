extends RefCounted
class_name ContentCharms
## Passive charms: they take a slot and apply for the whole run.

const DATA := {
	"hourglass": {"name": "Hourglass", "kind": "charm", "rarity": "common", "price": 5, "tags": ["tempo"], "desc": "+2 turns in every game."},
	"third_eye": {"name": "Third Eye", "kind": "charm", "rarity": "common", "price": 5, "tags": ["vision"], "desc": "Peek at 1 extra card at the start of every game."},
	"iron_gut": {"name": "Iron Gut", "kind": "charm", "rarity": "common", "price": 4, "tags": ["defense", "match"], "desc": "Wrong matches never give you a penalty card."},
	"sticky_fingers": {"name": "Sticky Fingers", "kind": "charm", "rarity": "common", "price": 4, "tags": ["economy", "match"], "desc": "+$1 for every successful match you make."},
	"piggy_bank": {"name": "Piggy Bank", "kind": "charm", "rarity": "common", "price": 4, "tags": ["economy"], "desc": "Interest cap raised from $5 to $10."},
	"coupon": {"name": "Coupon", "kind": "charm", "rarity": "common", "price": 5, "tags": ["economy"], "desc": "Everything in the shops costs $1 less."},
	"cold_hands": {"name": "Cold Hands", "kind": "charm", "rarity": "rare", "price": 7, "tags": ["kings", "score"], "desc": "Red Kings in your hand count 10 instead of 20."},
	"lead_weight": {"name": "Lead Weight", "kind": "charm", "rarity": "rare", "price": 8, "tags": ["score"], "desc": "-2 to your score in every game."},
	"second_wind": {"name": "Second Wind", "kind": "charm", "rarity": "rare", "price": 7, "tags": ["score"], "desc": "Qualifier threshold +6."},
	"golden_touch": {"name": "Golden Touch", "kind": "charm", "rarity": "rare", "price": 6, "tags": ["economy"], "desc": "+$3 whenever you clear a phase."},
	"spyglass": {"name": "Spyglass", "kind": "charm", "rarity": "rare", "price": 6, "tags": ["vision"], "desc": "In games with opponents, see one random opponent card at the start."},
	"phoenix": {"name": "Phoenix Feather", "kind": "charm", "rarity": "rare", "price": 8, "tags": ["defense"], "desc": "When you would lose a life, the feather burns instead."},
	"midas": {"name": "Midas", "kind": "charm", "rarity": "legendary", "price": 12, "tags": ["kings", "score"], "desc": "Every King in your hand is worth -1."},
	"oracle": {"name": "Oracle", "kind": "charm", "rarity": "legendary", "price": 12, "tags": ["vision"], "desc": "Peek at all of your cards at the start of every game."},
	"double_agent": {"name": "Double Agent", "kind": "charm", "rarity": "legendary", "price": 11, "tags": ["match", "defense"], "desc": "Matching an opponent's card never costs you a card."},
}
