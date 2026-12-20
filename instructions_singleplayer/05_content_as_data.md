# Chapter 5 — Content as Data (`RunData`)

Matches file: `scripts/run/run_data.gd`

> **Update:** charms, items, spells, cheats and bosses now live in `scripts/content/`
> (`charms.gd`, `items.gd`, `spells.gd`, `cheats.gd`, `bosses.gd`) and are read through the
> `Content` registry (`Content.def(id)`, `Content.ids(type)`, `Content.with_tag(tag)`); each
> entry has a `tags` list. `RunData` keeps only constants, curves, personalities and AI names.
> The snippets below show the older single-file layout.

Roguelites have **a lot of content**: charms, items, spells, bosses, cheats and a difficulty curve.
If that content is spread through the code, adding a charm means hunting through five files.
So all of it lives in **one file of constants**, exactly like a Python `constants.py` or a JSON config.

```gdscript
extends RefCounted
class_name RunData
## Static content for the singleplayer roguelite.
```

You never create a `RunData`. You just read `RunData.SOMETHING` or call `RunData.some_static_func()`.

## 5.1 Tuning constants

```gdscript
const FINAL_STAGE := 8
const MAX_SLOTS := 5            # charms + items you can hold
const START_GOLD := 4
const START_LIVES := 1
const MIN_DECK := 30            # you can't thin your deck below this
const QUALIFIER_GAMES := 3
const TOURNEY_ROUNDS := 2
const BOSS_WINS := 3            # best of 5
const BOSS_MAX_GAMES := 9       # ties don't count; stop runaway series
const PHASES := ["qualifier", "tourney", "boss"]
const PHASE_TITLES := {"qualifier": "QUALIFIER", "tourney": "TOURNEY", "boss": "BOSS"}
```

Want 2 lives or 4 qualifier games? Change one number here.

## 5.2 Shop items: one dict per thing

```gdscript
## kind: "charm" (passive, takes a slot), "item" (single use in a game, takes a slot),
## "instant" (applied on purchase).
const SHOP_ITEMS := {
	"hourglass": {"name": "Hourglass", "kind": "charm", "rarity": "common", "price": 5, "desc": "+2 turns in every game."},
	"iron_gut":  {"name": "Iron Gut",  "kind": "charm", "rarity": "common", "price": 4, "desc": "Wrong matches never give you a penalty card."},
	"phoenix":   {"name": "Phoenix Feather", "kind": "charm", "rarity": "rare", "price": 8, "desc": "When you would lose a life, the feather burns instead."},
	"midas":     {"name": "Midas", "kind": "charm", "rarity": "legendary", "price": 12, "desc": "Every King in your hand is worth -1."},
	"peek_potion": {"name": "Peek Potion", "kind": "item", "rarity": "common", "price": 3, "desc": "Use in a game: peek at one of your cards."},
	"heart":     {"name": "Heart", "kind": "instant", "rarity": "rare", "price": 9, "desc": "+1 life."},
	# ... 19 entries in total
}
```

The **key** (`"hourglass"`) is the id. It is what gets saved in `Run.s.slots`.
The display name can change freely without breaking old save files.

**Data says *what* a thing is. Code says *what it does*.**
The table above only holds the name, price and description. The effect is implemented where it applies:

| Kind of effect | Implemented in | Example |
|---|---|---|
| Changes rules during a game | `Run._player_mods()` → engine mods | hourglass, iron_gut, midas, third_eye |
| Changes money or lives | `Run` result and shop code | golden_touch, piggy_bank, coupon, phoenix |
| Consumable | `Run.use_item()` | peek_potion, opera_glass, sand_timer |
| Applied on purchase | `Run.buy()` | heart |

Python developers sometimes want to put a function in the dict (`"effect": lambda run: ...`).
GDScript can store Callables in a `var`, but **not in a `const`**. Lookups such as `has_charm("hourglass")`
are easier to read and debug anyway.

## 5.3 Spells, cheats, bosses

```gdscript
const SPELLS := {
	"anchor": {"name": "Anchor", "rarity": "rare", "price": 6, "color": Color(0.45, 0.6, 0.95), "desc": "If you give this card to an opponent, it's stuck..."},
	"bounty": {"name": "Bounty", "rarity": "common", "price": 5, "color": Color(0.95, 0.35, 0.3), "desc": "Whoever matches this card lowers their score by 3."},
	# hollow, golden, echo, thorn
}

const CHEATS := {
	"marked_deck": {"name": "Marked Deck", "desc": "Knows the top card of the deck."},
	"pickpocket":  {"name": "Pickpocket",  "desc": "Once per game, swaps one of its cards with one of yours."},
	# xray, short_hand, slippery, overtime, crooked, blindfold, heavy_crown, quick_hands
}

const BOSSES := [
	{"name": "The Dealer", "cheat": "marked_deck"},
	{"name": "Madame Vex", "cheat": "xray"},
	{"name": "The Rat King", "cheat": "pickpocket"},
	# ... 8 bosses, one signature cheat each
]
```

Each boss has a **signature cheat**. On later stages the boss also gets extra random cheats (5.5).

## 5.4 AI personalities

Tourney opponents differ in **style**, not only in strength:

```gdscript
## cambio_at: call Cambio when the estimated hand is at or below this.
## swap_margin: how much better a card must be before swapping it in.
## steal: matches opponents' known cards. blind: chance per discard to slam a guess.
## take_max: highest discard value worth taking.
const PERSONALITIES := {
	"cautious": {"name": "Cautious", "cambio_at": 5,  "swap_margin": 1.5, "steal": false, "blind": 0.0,  "speed": 1.2, "take_max": 3},
	"reckless": {"name": "Reckless", "cambio_at": 10, "swap_margin": 0.0, "steal": false, "blind": 0.03, "speed": 0.8, "take_max": 5},
	"slammer":  {"name": "Slammer",  "cambio_at": 7,  "swap_margin": 1.0, "steal": true,  "blind": 0.05, "speed": 0.7, "take_max": 4},
	"shark":    {"name": "Shark",    "cambio_at": 6,  "swap_margin": 0.5, "steal": true,  "blind": 0.0,  "speed": 1.0, "take_max": 4},
}
```

Chapter 6 shows how `CambioAI` reads these numbers.

## 5.5 The difficulty curve as functions

Difficulty comes from small **static functions of the stage number**. In Python these would be plain module-level functions:

```gdscript
## 0..1 AI strength for a stage.
static func skill(stage: int) -> float:
	return clampf(0.3 + 0.09 * (stage - 1), 0.3, 1.0)


static func turn_cap(stage: int) -> int:
	if stage <= 4:
		return 8
	if stage <= FINAL_STAGE:
		return 7
	return 6                      # endless


## Maximum combined score of the three qualifier games.
static func qualifier_threshold(stage: int) -> int:
	var table := [40, 37, 34, 32, 31, 30, 29, 28]
	if stage <= FINAL_STAGE:
		return table[stage - 1]
	return maxi(18, 28 - 2 * (stage - FINAL_STAGE))


static func boss_cheat_count(stage: int) -> int:
	return clampi(1 + (stage - 1) / 4, 1, 4)     # 1 cheat on stages 1-4, 2 on 5-8, ...


static func rarity_roll(rng: RandomNumberGenerator, stage: int) -> String:
	var r := rng.randf()
	var legendary := 0.04 + 0.01 * stage
	if r < legendary:
		return "legendary"
	if r < legendary + 0.26:
		return "rare"
	return "common"
```

Note that `rarity_roll` takes the RNG **as a parameter**. `RunData` has no state of its own,
so the run's seeded RNG has to be passed in. Chapter 7 explains why this keeps seeds reproducible.

The numbers in `qualifier_threshold` were not guessed. They came from simulations (Chapter 14).

## 5.6 Display helpers

```gdscript
static func card_name(c: Dictionary) -> String:      # "5 of Hearts [Bounty]"
	var s := CambioGame.card_label(c.rank, c.suit)
	if str(c.get("spell", "")) != "":
		s += " [%s]" % SPELLS[c.spell].name
	return s


static func short_card(c: Dictionary) -> String:     # "5♥" for the deck grid
	const SUITS := ["♣", "♦", "♥", "♠"]
	return "%s%s" % [CambioGame.RANK_NAMES[c.rank], SUITS[c.suit]]
```

## Check it works

```gdscript
extends SceneTree
func _init() -> void:
	for stage in [1, 4, 8, 10]:
		print("stage %d: skill %.2f, turns %d, qualifier <= %d, boss cheats %d" % [
			stage, RunData.skill(stage), RunData.turn_cap(stage),
			RunData.qualifier_threshold(stage), RunData.boss_cheat_count(stage)])
	print(RunData.card_name({"rank": 5, "suit": 2, "spell": "bounty"}))
	quit()
```

Expected first line: `stage 1: skill 0.30, turns 8, qualifier <= 40, boss cheats 1`. The last line should be `5 of Hearts [Bounty]`.
