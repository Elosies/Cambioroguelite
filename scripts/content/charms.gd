extends RefCounted
class_name ContentCharms
## Passive charms: they take a slot and apply for the whole run.

const DATA := {
	"hourglass": {"name": "Hourglass", "kind": "charm", "rarity": "common", "price": 5, "tags": ["tempo"], "desc": "+2 turns in every game.", "effects": [{"stat": "turn_limit", "op": "add", "value": 2}]},
	"third_eye": {"name": "Third Eye", "kind": "charm", "rarity": "common", "price": 5, "tags": ["vision"], "desc": "Peek at 1 extra card at the start of every game.", "effects": [{"stat": "peeks", "op": "add", "value": 1}]},
	"iron_gut": {"name": "Iron Gut", "kind": "charm", "rarity": "common", "price": 4, "tags": ["defense", "match"], "desc": "Wrong matches never give you a penalty card.", "effects": [{"stat": "no_penalty", "op": "set", "value": true}]},
	"sticky_fingers": {"name": "Sticky Fingers", "kind": "charm", "rarity": "common", "price": 4, "tags": ["economy", "match"], "desc": "+$1 for every successful match you make.", "effects": [{"on": "match_success", "who": "owner", "do": "gain_gold", "value": 1, "text": "{source}: +${value}."}]},
	"piggy_bank": {"name": "Piggy Bank", "kind": "charm", "rarity": "common", "price": 4, "tags": ["economy"], "desc": "Interest cap raised from $5 to $10.", "effects": [{"stat": "interest_cap", "op": "add", "value": 5}]},
	"coupon": {"name": "Coupon", "kind": "charm", "rarity": "common", "price": 5, "tags": ["economy"], "desc": "Everything in the shops costs $1 less.", "effects": [{"stat": "shop_discount", "op": "add", "value": 1}]},
	"cold_hands": {"name": "Cold Hands", "kind": "charm", "rarity": "rare", "price": 7, "tags": ["kings", "score"], "desc": "Red Kings in your hand count 10 instead of 20.", "effects": [{"stat": "red_king", "op": "set", "value": 10, "priority": 310}]},
	"lead_weight": {"name": "Lead Weight", "kind": "charm", "rarity": "rare", "price": 8, "tags": ["score"], "desc": "-2 to your score in every game.", "effects": [{"stat": "score_offset", "op": "add", "value": -2}]},
	"second_wind": {"name": "Second Wind", "kind": "charm", "rarity": "rare", "price": 7, "tags": ["score"], "desc": "Qualifier threshold +6.", "effects": [{"stat": "qualifier_threshold", "op": "add", "value": 6}]},
	"golden_touch": {"name": "Golden Touch", "kind": "charm", "rarity": "rare", "price": 6, "tags": ["economy"], "desc": "+$3 whenever you clear a phase.", "effects": [{"stat": "phase_reward_bonus", "op": "add", "value": 3}]},
	"spyglass": {"name": "Spyglass", "kind": "charm", "rarity": "rare", "price": 6, "tags": ["vision"], "desc": "In games with opponents, see one random opponent card at the start.", "effects": [{"on": "game_start", "who": "owner", "if": "has_opponents", "do": "reveal_random_opponent_card"}]},
	"phoenix": {"name": "Phoenix Feather", "kind": "charm", "rarity": "rare", "price": 8, "tags": ["defense"], "desc": "When you would lose a life, the feather burns instead.", "effects": [{"on": "life_lost", "who": "owner", "do": "prevent_life_loss", "consume": true, "text": "Your {source} burns away instead of a life."}]},
	"midas": {"name": "Midas", "kind": "charm", "rarity": "legendary", "price": 12, "tags": ["kings", "score"], "desc": "Every King in your hand is worth -1.", "effects": [{"on": "score_card", "if": "card_is_king", "do": "set_value", "value": -1, "priority": 100}]},
	"oracle": {"name": "Oracle", "kind": "charm", "rarity": "legendary", "price": 12, "tags": ["vision"], "desc": "Peek at all of your cards at the start of every game.", "effects": [{"stat": "peeks", "op": "set", "value": 99}]},
	"double_agent": {"name": "Double Agent", "kind": "charm", "rarity": "legendary", "price": 11, "tags": ["match", "defense"], "desc": "Matching an opponent's card never costs you a card.", "effects": [{"on": "match_success", "who": "owner", "if": "card_foreign", "do": "waive_give"}]},
	# Synergy examples: shared stat (gold_gain), per-tag scaling, event chain + tag_count condition.
	"loose_change": {"name": "Loose Change", "kind": "charm", "rarity": "rare", "price": 7, "tags": ["economy"], "desc": "+$1 on every gold gain (matches, interest, rewards, ...).", "effects": [{"stat": "gold_gain", "op": "add", "value": 1}]},
	"ledger": {"name": "Ledger", "kind": "charm", "rarity": "rare", "price": 6, "tags": ["economy"], "desc": "+$1 whenever you clear a phase, for every economy charm you own (including this one).", "effects": [{"stat": "phase_reward_bonus", "op": "add", "value": 1, "per": "tag:economy"}]},
	"informant": {"name": "Informant", "kind": "charm", "rarity": "rare", "price": 6, "tags": ["vision", "economy"], "desc": "+$1 whenever you peek with a card ability, while you own 2+ vision charms (including this one).", "effects": [{"on": "peek", "who": "owner", "if": "tag_count(vision) >= 2", "do": "gain_gold", "value": 1, "text": "{source}: +${value}."}]},
}
