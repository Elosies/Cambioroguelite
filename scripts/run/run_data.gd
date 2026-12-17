extends RefCounted
class_name RunData
## Static content for the singleplayer roguelite: charms, items, spells, bosses,
## AI personalities and the difficulty curve.

const FINAL_STAGE := 8
const MAX_SLOTS := 5
const START_GOLD := 4
const START_LIVES := 1
const MIN_DECK := 30
const QUALIFIER_GAMES := 3
const TOURNEY_ROUNDS := 2
const BOSS_WINS := 3          # best of 5
const BOSS_MAX_GAMES := 9     # ties don't count; stop runaway series
const PHASES := ["qualifier", "tourney", "boss"]
const PHASE_TITLES := {"qualifier": "QUALIFIER", "tourney": "TOURNEY", "boss": "BOSS"}

const RARITY_COLORS := {
	"common": Color(0.85, 0.82, 0.75),
	"rare": Color(0.35, 0.65, 1.0),
	"legendary": Color(1.0, 0.75, 0.2),
}

## kind: "charm" (passive, takes a slot), "item" (single use in a game, takes a slot),
## "instant" (applied on purchase).
const SHOP_ITEMS := {
	"hourglass": {"name": "Hourglass", "kind": "charm", "rarity": "common", "price": 5, "desc": "+2 turns in every game."},
	"third_eye": {"name": "Third Eye", "kind": "charm", "rarity": "common", "price": 5, "desc": "Peek at 1 extra card at the start of every game."},
	"iron_gut": {"name": "Iron Gut", "kind": "charm", "rarity": "common", "price": 4, "desc": "Wrong matches never give you a penalty card."},
	"sticky_fingers": {"name": "Sticky Fingers", "kind": "charm", "rarity": "common", "price": 4, "desc": "+$1 for every successful match you make."},
	"piggy_bank": {"name": "Piggy Bank", "kind": "charm", "rarity": "common", "price": 4, "desc": "Interest cap raised from $5 to $10."},
	"coupon": {"name": "Coupon", "kind": "charm", "rarity": "common", "price": 5, "desc": "Everything in the shops costs $1 less."},
	"cold_hands": {"name": "Cold Hands", "kind": "charm", "rarity": "rare", "price": 7, "desc": "Red Kings in your hand count 10 instead of 20."},
	"lead_weight": {"name": "Lead Weight", "kind": "charm", "rarity": "rare", "price": 8, "desc": "-2 to your score in every game."},
	"second_wind": {"name": "Second Wind", "kind": "charm", "rarity": "rare", "price": 7, "desc": "Qualifier threshold +6."},
	"golden_touch": {"name": "Golden Touch", "kind": "charm", "rarity": "rare", "price": 6, "desc": "+$3 whenever you clear a phase."},
	"spyglass": {"name": "Spyglass", "kind": "charm", "rarity": "rare", "price": 6, "desc": "In games with opponents, see one random opponent card at the start."},
	"phoenix": {"name": "Phoenix Feather", "kind": "charm", "rarity": "rare", "price": 8, "desc": "When you would lose a life, the feather burns instead."},
	"midas": {"name": "Midas", "kind": "charm", "rarity": "legendary", "price": 12, "desc": "Every King in your hand is worth -1."},
	"oracle": {"name": "Oracle", "kind": "charm", "rarity": "legendary", "price": 12, "desc": "Peek at all of your cards at the start of every game."},
	"double_agent": {"name": "Double Agent", "kind": "charm", "rarity": "legendary", "price": 11, "desc": "Matching an opponent's card never costs you a card."},
	"peek_potion": {"name": "Peek Potion", "kind": "item", "rarity": "common", "price": 3, "desc": "Use in a game: peek at one of your cards."},
	"opera_glass": {"name": "Opera Glass", "kind": "item", "rarity": "common", "price": 3, "desc": "Use in a game: peek at one opponent card."},
	"sand_timer": {"name": "Sand Timer", "kind": "item", "rarity": "common", "price": 3, "desc": "Use in a game: +3 turns for this game."},
	"heart": {"name": "Heart", "kind": "instant", "rarity": "rare", "price": 9, "desc": "+1 life."},
}

const SPELLS := {
	"anchor": {"name": "Anchor", "rarity": "rare", "price": 6, "color": Color(0.45, 0.6, 0.95), "desc": "If you give this card to an opponent, it's stuck: they can't swap it away or match it."},
	"bounty": {"name": "Bounty", "rarity": "common", "price": 5, "color": Color(0.95, 0.35, 0.3), "desc": "Whoever matches this card lowers their score by 3."},
	"hollow": {"name": "Hollow", "rarity": "rare", "price": 7, "color": Color(0.7, 0.7, 0.75), "desc": "This card is worth 0 points."},
	"golden": {"name": "Golden", "rarity": "common", "price": 5, "color": Color(1.0, 0.8, 0.25), "desc": "Earn $2 if it's in your hand when a game ends."},
	"echo": {"name": "Echo", "rarity": "common", "price": 4, "color": Color(0.4, 0.9, 0.8), "desc": "Discarding it after a draw lets you peek at one of your cards."},
	"thorn": {"name": "Thorn", "rarity": "rare", "price": 6, "color": Color(0.55, 0.9, 0.35), "desc": "If an opponent holds it when a game ends, it costs them +5."},
}

const CHEATS := {
	"marked_deck": {"name": "Marked Deck", "desc": "Knows the top card of the deck."},
	"xray": {"name": "X-Ray", "desc": "Peeks at 3 of its cards at the start of every game."},
	"short_hand": {"name": "Short Hand", "desc": "Starts with only 3 cards (and peeks at 1), but gets 2 fewer turns."},
	"slippery": {"name": "Slippery", "desc": "Never takes penalty cards."},
	"overtime": {"name": "Overtime", "desc": "Gets 2 more turns per game than you."},
	"crooked": {"name": "Crooked Scorer", "desc": "Scores 1 point less every game."},
	"blindfold": {"name": "Blindfold", "desc": "You peek at 1 card fewer at the start."},
	"pickpocket": {"name": "Pickpocket", "desc": "Once per game, swaps one of its cards with one of yours."},
	"heavy_crown": {"name": "Heavy Crown", "desc": "Red Kings in your hand count 30."},
	"quick_hands": {"name": "Quick Hands", "desc": "Slams matches lightning fast."},
	# Signature cheats are never handed out to other bosses.
	"heart_seal": {"name": "Heart Seal", "desc": "If her hand is only Hearts, her score is 4.", "signature": true},
	"heartbreak": {"name": "Heartbreak", "desc": "Every non-Heart card in your hand counts double.", "signature": true},
}

const BOSSES := [
	{"name": "The Dealer", "cheat": "marked_deck"},
	{"name": "Madame Vex", "cheat": "xray"},
	{"name": "The Rat King", "cheat": "pickpocket"},
	{"name": "Old Grin", "cheat": "slippery"},
	{"name": "The Accountant", "cheat": "crooked"},
	{"name": "Hollow Jack", "cheat": "short_hand"},
	{"name": "The Widow", "cheat": "blindfold"},
	{"name": "The House", "cheat": "overtime"},
	{"name": "The Heartbound Heiress", "cheats": ["heart_seal", "heartbreak"], "scene": "res://characters/heartbound_heiress/heiress.tscn"},
]

## cambio_at: call Cambio when the estimated hand is at or below this.
## swap_margin: how much better a card must be before swapping it in.
## steal: matches opponents' known cards. blind: chance per discard to slam a guess.
## take_max: highest discard value worth taking.
const PERSONALITIES := {
	"cautious": {"name": "Cautious", "cambio_at": 5, "swap_margin": 1.5, "steal": false, "blind": 0.0, "speed": 1.2, "take_max": 3},
	"reckless": {"name": "Reckless", "cambio_at": 10, "swap_margin": 0.0, "steal": false, "blind": 0.03, "speed": 0.8, "take_max": 5},
	"slammer": {"name": "Slammer", "cambio_at": 7, "swap_margin": 1.0, "steal": true, "blind": 0.05, "speed": 0.7, "take_max": 4},
	"shark": {"name": "Shark", "cambio_at": 6, "swap_margin": 0.5, "steal": true, "blind": 0.0, "speed": 1.0, "take_max": 4},
}

const AI_NAMES := ["Clara", "Moss", "Vinnie", "Hex", "Ruth", "Sable", "Dov", "Pike", "Nell", "Crow", "Ivo", "Bram", "Wren", "Otto", "Lux", "Marlo"]


## 0..1 AI strength for a stage; bosses play one notch higher.
static func skill(stage: int) -> float:
	return clampf(0.3 + 0.09 * (stage - 1), 0.3, 1.0)


static func turn_cap(stage: int) -> int:
	if stage <= 4:
		return 8
	if stage <= FINAL_STAGE:
		return 7
	return 6


## Maximum combined score of the three qualifier games.
static func qualifier_threshold(stage: int) -> int:
	var table := [40, 37, 34, 32, 31, 30, 29, 28]
	if stage <= FINAL_STAGE:
		return table[stage - 1]
	return maxi(18, 28 - 2 * (stage - FINAL_STAGE))


static func boss_cheat_count(stage: int) -> int:
	return clampi(1 + (stage - 1) / 4, 1, 4)


static func rarity_roll(rng: RandomNumberGenerator, stage: int) -> String:
	var r := rng.randf()
	var legendary := 0.04 + 0.01 * stage
	if r < legendary:
		return "legendary"
	if r < legendary + 0.26:
		return "rare"
	return "common"


static func card_name(c: Dictionary) -> String:
	var s := CambioGame.card_label(c.rank, c.suit)
	if str(c.get("spell", "")) != "":
		s += " [%s]" % SPELLS[c.spell].name
	return s


static func short_card(c: Dictionary) -> String:
	const SUITS := ["♣", "♦", "♥", "♠"]
	return "%s%s" % [CambioGame.RANK_NAMES[c.rank], SUITS[c.suit]]
