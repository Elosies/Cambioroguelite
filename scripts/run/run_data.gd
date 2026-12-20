extends RefCounted
class_name RunData
## Static run data: constants, AI personalities and the difficulty curve.

const FINAL_STAGE := 3
const MAX_SLOTS := 5
const START_GOLD := 5
const START_LIVES := 1
const MIN_DECK := 30
const QUALIFIER_GAMES := 3
const TOURNEY_ROUNDS := 3
const BOSS_WINS := 3          # best of 5
const BOSS_MAX_GAMES := 9     # ties don't count; stop runaway series
const PHASES := ["qualifier", "tourney", "boss"]
const PHASE_TITLES := {"qualifier": "QUALIFIER", "tourney": "TOURNEY", "boss": "BOSS"}

const RARITY_COLORS := {
	"common": Color(0.85, 0.82, 0.75),
	"rare": Color(0.35, 0.65, 1.0),
	"legendary": Color(1.0, 0.75, 0.2),
}

## Charms, items, spells, cheats and bosses live in scripts/content/ (see Content).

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
	return clampf(0.35 + 0.25 * (stage - 1), 0.35, 1.0)


static func turn_cap(stage: int) -> int:
	if stage <= 4:
		return 7
	if stage <= FINAL_STAGE:
		return 6
	return 5


## Maximum combined score of the three qualifier games.
static func qualifier_threshold(stage: int) -> int:
	var table := [32, 30, 28, 32, 31, 30, 29, 28]
	if stage <= FINAL_STAGE:
		return table[stage - 1]
	return maxi(18, 28 - 2 * (stage - FINAL_STAGE))


static func boss_cheat_count(stage: int) -> int:
	return clampi(1 + (stage - 1) / 1, 2, 3)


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
		s += " [%s]" % Content.def(c.spell).name
	return s


static func short_card(c: Dictionary) -> String:
	const SUITS := ["♣", "♦", "♥", "♠"]
	return "%s%s" % [CambioGame.RANK_NAMES[c.rank], SUITS[c.suit]]


## Stacked deck for the tutorial: you (seat 0) vs. one "cautious" AI with skill 1.0.
## Cards are listed top first: your hand, the AI's hand, then the draws in order.
## The `step` notes describe the scripted lesson; tests/test_tutorial.gd checks it.
## Suits: 0 Clubs, 1 Diamonds, 2 Hearts, 3 Spades.
const TUTORIAL_SCRIPT := [
	# Your hand. You peek at slots 0 and 1.
	{"rank": 6, "suit": 0, "step": "your slot 0 (peeked): matched away in step 2"},
	{"rank": 9, "suit": 1, "step": "your slot 1 (peeked): swapped out in step 1"},
	{"rank": 13, "suit": 1, "step": "your slot 2: a red King (20!), found with the 7"},
	{"rank": 5, "suit": 2, "step": "your slot 3: unknown, replaced by the black King"},
	# AI hand. It peeks at its slots 0 and 1.
	{"rank": 2, "suit": 3, "step": "AI slot 0"},
	{"rank": 4, "suit": 0, "step": "AI slot 1: you Queen-swap your red King for it"},
	{"rank": 13, "suit": 3, "step": "AI slot 2: a black King (-1) that it throws away"},
	{"rank": 10, "suit": 3, "step": "AI slot 3: you spy on it with the 8, then match it"},
	# Draws.
	{"rank": 2, "suit": 2, "step": "1. you draw a 2 and swap it for your 9"},
	{"rank": 6, "suit": 3, "step": "2. AI discards a 6: match your own 6"},
	{"rank": 7, "suit": 2, "step": "3. you discard a 7: peek at your slot 2, a red King"},
	{"rank": 3, "suit": 1, "step": "4. AI swaps in a 3 and discards its black King"},
	{"rank": 11, "suit": 0, "step": "5. you take the black King for slot 3. 6. AI discards a Jack: no power"},
	{"rank": 12, "suit": 2, "step": "7. you discard a Queen: swap your red King for the AI's slot 1"},
	{"rank": 9, "suit": 0, "step": "8. AI discards a 9"},
	{"rank": 8, "suit": 1, "step": "9. you discard an 8: peek at the AI's slot 3"},
	{"rank": 10, "suit": 2, "step": "10. AI discards a 10: match its 10, give your unknown card"},
	{"rank": 9, "suit": 2, "step": "11. you call Cambio. 12. AI's last turn: it discards a 9"},
]


## The tutorial deck: the scripted cards on top, the rest of a standard deck below.
static func tutorial_deck() -> Array:
	var out: Array = []
	var used := {}
	for c in TUTORIAL_SCRIPT:
		out.append({"rank": c.rank, "suit": c.suit, "spell": ""})
		used["%d_%d" % [c.rank, c.suit]] = true
	for c in CambioGame.standard_deck():
		if not used.has("%d_%d" % [c.rank, c.suit]):
			out.append(c)
	return out
