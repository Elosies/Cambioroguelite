extends RefCounted
class_name ContentStageMods
## Stage effects: one is rolled per stage and stays active for all of its phases. They use
## the normal `effects` format and always affect everyone ("target": "all"), either the
## seats' game rules or run stats (turn_cap, qualifier_threshold, shop_discount, ...).

const DATA := {
	"tight_clock": {"name": "Tight Clock", "tags": ["tempo"], "desc": "Everyone gets 1 turn fewer per game.", "effects": [{"stat": "turn_cap", "op": "add", "value": -1, "target": "all", "min": 3}]},
	"long_game": {"name": "Long Game", "tags": ["tempo"], "desc": "Everyone gets 1 more turn per game, but the qualifier limit is 2 lower.", "effects": [{"stat": "turn_cap", "op": "add", "value": 1, "target": "all"}, {"stat": "qualifier_threshold", "op": "add", "value": -2, "target": "all"}]},
	"open_book": {"name": "Open Book", "tags": ["vision"], "desc": "Everyone peeks at 1 more card at the start.", "effects": [{"stat": "peeks", "op": "add", "value": 1, "target": "all"}]},
	"strict_judges": {"name": "Strict Judges", "tags": ["score"], "desc": "The qualifier limit is 3 lower.", "effects": [{"stat": "qualifier_threshold", "op": "add", "value": -3, "target": "all"}]},
	"clearance": {"name": "Clearance Sale", "tags": ["economy"], "desc": "Everything in the shop costs $1 less.", "effects": [{"stat": "shop_discount", "op": "add", "value": 1, "target": "all"}]},
	"heavy_reds": {"name": "Heavy Reds", "tags": ["kings"], "desc": "Red Kings count 25 for everyone.", "effects": [{"stat": "red_king", "op": "add", "value": 5, "target": "all"}]},
}
