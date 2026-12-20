extends RefCounted
class_name ContentCheats
## Boss cheats. Signature cheats are never handed out to other bosses.

const DATA := {
	"marked_deck": {"name": "Marked Deck", "tags": ["vision"], "desc": "Knows the top card of the deck."},
	"xray": {"name": "X-Ray", "tags": ["vision"], "desc": "Peeks at 3 of its cards at the start of every game."},
	"short_hand": {"name": "Short Hand", "tags": ["tempo"], "desc": "Starts with only 3 cards (and peeks at 1), but gets 2 fewer turns."},
	"slippery": {"name": "Slippery", "tags": ["defense", "match"], "desc": "Never takes penalty cards."},
	"overtime": {"name": "Overtime", "tags": ["tempo"], "desc": "Gets 2 more turns per game than you."},
	"crooked": {"name": "Crooked Scorer", "tags": ["score"], "desc": "Scores 1 point less every game."},
	"blindfold": {"name": "Blindfold", "tags": ["vision", "curse"], "desc": "You peek at 1 card fewer at the start."},
	"pickpocket": {"name": "Pickpocket", "tags": ["tempo"], "desc": "Once per game, swaps one of its cards with one of yours."},
	"heavy_crown": {"name": "Heavy Crown", "tags": ["kings", "curse"], "desc": "Red Kings in your hand count 30."},
	"quick_hands": {"name": "Quick Hands", "tags": ["match", "tempo"], "desc": "Slams matches lightning fast."},
	"heart_seal": {"name": "Heart Seal", "tags": ["hearts", "score"], "desc": "If her hand is only Hearts, her score is 4.", "signature": true},
	"heartbreak": {"name": "Heartbreak", "tags": ["hearts", "curse"], "desc": "Every non-Heart card in your hand counts double.", "signature": true},
}
