extends RefCounted
class_name ContentSpells
## Spells that can be attached to a single card.

const DATA := {
	"anchor": {"name": "Anchor", "rarity": "rare", "price": 6, "color": Color(0.45, 0.6, 0.95), "tags": ["curse"], "desc": "If you give this card to an opponent, it's stuck: they can't swap it away or match it.", "effects": [{"on": "card_given", "who": "owner", "do": "stick", "text": "The card is anchored in {target}'s hand!"}]},
	"bounty": {"name": "Bounty", "rarity": "common", "price": 5, "color": Color(0.95, 0.35, 0.3), "tags": ["match", "score"], "desc": "Whoever matches this card lowers their score by 3.", "effects": [{"on": "match_success", "who": "any", "do": "add_score", "value": -3, "text": "Bounty! {actor}'s score drops by 3."}]},
	"hollow": {"name": "Hollow", "rarity": "rare", "price": 7, "color": Color(0.7, 0.7, 0.75), "tags": ["score"], "desc": "This card is worth 0 points.", "effects": [{"on": "score_card", "do": "set_value", "value": 0, "priority": 110}]},
	"golden": {"name": "Golden", "rarity": "common", "price": 5, "color": Color(1.0, 0.8, 0.25), "tags": ["economy"], "desc": "Earn $2 if it's in your hand when a game ends.", "effects": [{"on": "game_end", "who": "owner", "do": "gain_gold", "value": 2, "label": "Golden cards"}]},
	"echo": {"name": "Echo", "rarity": "common", "price": 4, "color": Color(0.4, 0.9, 0.8), "tags": ["vision"], "desc": "Discarding it after a draw lets you peek at one of your cards.", "effects": [{"on": "card_discarded", "who": "any", "do": "peek_own"}]},
	"thorn": {"name": "Thorn", "rarity": "rare", "price": 6, "color": Color(0.55, 0.9, 0.35), "tags": ["curse", "score"], "desc": "If an opponent holds it when a game ends, it costs them +5.", "effects": [{"on": "score_card", "if": "holder_is_enemy", "do": "add_value", "value": 5, "priority": 300}]},
}
