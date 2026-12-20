extends RefCounted
class_name RunData
## Static run data: constants, AI personalities and the difficulty curve.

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
		s += " [%s]" % Content.def(c.spell).name
	return s


static func short_card(c: Dictionary) -> String:
	const SUITS := ["♣", "♦", "♥", "♠"]
	return "%s%s" % [CambioGame.RANK_NAMES[c.rank], SUITS[c.suit]]
