extends RefCounted
class_name ContentCheats
## Boss cheats. Signature cheats are never handed out to other bosses.

const DATA := {
	"marked_deck": {"name": "Marked Deck", "tags": ["vision"], "desc": "Knows the top card of the deck.", "effects": [{"stat": "ai_sees_top_deck", "op": "set", "value": true}]},
	"xray": {"name": "X-Ray", "tags": ["vision"], "desc": "Peeks at 3 of its cards at the start of every game.", "effects": [{"stat": "peeks", "op": "set", "value": 3, "priority": 310}]},
	"short_hand": {"name": "Short Hand", "tags": ["tempo"], "desc": "Starts with only 3 cards (and peeks at 1), but gets 2 fewer turns.", "effects": [{"stat": "hand_size", "op": "set", "value": 3}, {"stat": "peeks", "op": "set", "value": 1}, {"stat": "turn_limit", "op": "add", "value": -2}]},
	"slippery": {"name": "Slippery", "tags": ["defense", "match"], "desc": "Never takes penalty cards.", "effects": [{"stat": "no_penalty", "op": "set", "value": true}]},
	"overtime": {"name": "Overtime", "tags": ["tempo"], "desc": "Gets 2 more turns per game than you.", "effects": [{"stat": "turn_limit", "op": "add", "value": 2}]},
	"crooked": {"name": "Crooked Scorer", "tags": ["score"], "desc": "Scores 1 point less every game.", "effects": [{"stat": "score_offset", "op": "add", "value": -1}]},
	"blindfold": {"name": "Blindfold", "tags": ["vision", "curse"], "desc": "You peek at 1 card fewer at the start.", "effects": [{"stat": "peeks", "op": "add", "value": -1, "target": "opponents", "min": 0, "priority": 400}]},
	"pickpocket": {"name": "Pickpocket", "tags": ["tempo"], "desc": "Once per game, swaps one of its cards with one of yours.", "effects": [{"stat": "ai_cheat_swaps", "op": "add", "value": 1}]},
	"heavy_crown": {"name": "Heavy Crown", "tags": ["kings", "curse"], "desc": "Red Kings in your hand count 30.", "effects": [{"stat": "red_king", "op": "set", "value": 30, "target": "opponents"}]},
	"quick_hands": {"name": "Quick Hands", "tags": ["match", "tempo"], "desc": "Slams matches lightning fast.", "effects": [{"stat": "ai_reaction_mul", "op": "mul", "value": 0.45}]},
	"heart_seal": {"name": "Heart Seal", "tags": ["hearts", "score"], "desc": "If her hand is only Hearts, her score is 4.", "signature": true, "effects": [{"on": "score_hand", "if": "hand_all_suit", "suit": 2, "do": "set_score", "value": 4}]},
	"heartbreak": {"name": "Heartbreak", "tags": ["hearts", "curse"], "desc": "Every non-Heart card in your hand counts double.", "signature": true, "effects": [{"on": "score_card", "if": "card_not_suit", "suit": 2, "do": "mul_value", "value": 2, "priority": 200, "target": "opponents"}]},
}
