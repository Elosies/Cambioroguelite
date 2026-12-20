# Chapter 5 — Content as Data (`Content` + `RunData`)

Matches files: `scripts/content/*.gd` (what things *are* and *do*) and `scripts/run/run_data.gd` (constants and curves).

Roguelites have **a lot of content**: charms, items, spells, bosses, cheats, stage effects and a difficulty curve.
If that content is spread through the code, adding a charm means hunting through five files.
So all of it lives in **data files**, like a Python `constants.py` or a JSON config. Since the effect refactoring,
the data also says **what a thing does** (the `effects` list), so adding content needs no new code in most cases.
The full reference is in 5.7, the 5-line recipe in 5.8.

```gdscript
extends RefCounted
class_name RunData
## Static content for the singleplayer roguelite: constants, curves, personalities.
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

## 5.2 Shop content: one dict per thing, with its effects

Charms, items and instants live in `scripts/content/charms.gd` and `items.gd`:

```gdscript
const DATA := {
	"hourglass": {"name": "Hourglass", "kind": "charm", "rarity": "common", "price": 5, "tags": ["tempo"],
		"desc": "+2 turns in every game.",
		"effects": [{"stat": "turn_limit", "op": "add", "value": 2}]},
	"midas": {"name": "Midas", "kind": "charm", "rarity": "legendary", "price": 12, "tags": ["kings", "score"],
		"desc": "Every King in your hand is worth -1.",
		"effects": [{"on": "score_card", "if": "card_is_king", "do": "set_value", "value": -1, "priority": 100}]},
	"peek_potion": {"name": "Peek Potion", "kind": "item", "rarity": "common", "price": 3, "tags": ["vision"],
		"desc": "Use in a game: peek at one of your cards.",
		"effects": [{"on": "use", "do": "grant_peek", "mode": "own", "text": "You drink a Peek Potion. Click one of your cards to peek."}]},
	"heart": {"name": "Heart", "kind": "instant", "rarity": "rare", "price": 9, "tags": ["defense"],
		"desc": "+1 life.",
		"effects": [{"on": "purchase", "do": "gain_life", "value": 1}]},
}
```

The **key** (`"hourglass"`) is the id. It is what gets saved in `Run.s.slots`.
The display name can change freely without breaking old save files. Ids are unique across *all* content types.

| `kind` | What it is | Effects it may carry |
|---|---|---|
| `charm` | passive, takes a slot for the whole run | stat effects, hooks, triggers |
| `item` | consumable, takes a slot, used in a game | only `{"on": "use", ...}` triggers |
| `instant` | applied when bought, never takes a slot | only `{"on": "purchase", ...}` triggers |

**Data says *what* a thing is and does. The generic engines interpret it.**

| Kind of effect | Written as | Interpreted by | Example |
|---|---|---|---|
| Changes a rule or number | stat effect `{stat, op, value}` | `EffectStack` → `Run._seat_mods` / `Run.stat` | hourglass, iron_gut, coupon, piggy_bank |
| Changes a card's or hand's score | hook `{on: score_card/score_hand, do, ...}` | `ScoreRules` | midas, hollow, thorn |
| Reacts to an event | trigger `{on, who, if, do, ...}` | `Triggers` (engine or `Run` executes the action) | sticky_fingers, phoenix, spyglass |
| Consumable / purchase | trigger on `use` / `purchase` | `Run.use_item()` / `Run.buy()` | peek_potion, sand_timer, heart |

Code is only needed for a **new kind of action** (5.7.6) or a new **stat** that some code reads (5.7.1).

## 5.3 Spells, cheats, stage mods, bosses

Same format, in `spells.gd`, `cheats.gd`, `stage_mods.gd` and `bosses.gd`:

```gdscript
# spells.gd: attached to a single card; effects belong to the card's owner
"bounty": {"name": "Bounty", "rarity": "common", "price": 5, "color": Color(0.95, 0.35, 0.3), "tags": ["match", "score"],
	"desc": "Whoever matches this card lowers their score by 3.",
	"effects": [{"on": "match_success", "who": "any", "do": "add_score", "value": -3, "text": "Bounty! {actor}'s score drops by 3."}]},

# cheats.gd: held by a boss; "signature": true cheats are never handed to other bosses
"overtime": {"name": "Overtime", "tags": ["tempo"], "desc": "Gets 2 more turns per game than you.",
	"effects": [{"stat": "turn_limit", "op": "add", "value": 2}]},

# stage_mods.gd: one is rolled per stage; always "target": "all"
"tight_clock": {"name": "Tight Clock", "tags": ["tempo"], "desc": "Everyone gets 1 turn fewer per game.",
	"effects": [{"stat": "turn_cap", "op": "add", "value": -1, "target": "all", "min": 3}]},

# bosses.gd: LIST entries; the ORDER matters (saves store the index)
{"id": "house", "name": "The House", "cheat": "overtime", "tags": ["tempo"]},
{"id": "heiress", "name": "The Heartbound Heiress", "cheats": ["heart_seal", "heartbreak"], "scene": "...", "tags": ["hearts", "curse"]},
```

Each boss has a **signature cheat** (`cheat`) or several (`cheats`). On later stages the boss also gets extra random cheats (5.5).
The registry is `Content` (`scripts/content/content.gd`): `Content.def(id)`, `Content.ids(type)` (types: `charm`, `item`,
`instant`, `spell`, `cheat`, `stage_mod`, `boss`), `Content.shop_ids()`, `Content.with_tag(tag)`, `Content.tags_text(id)`.
Iteration order is declaration order, and it drives the RNG rolls, so **append new content at the end** if you want existing seeds to stay stable.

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
		s += " [%s]" % Content.def(c.spell).name
	return s


static func short_card(c: Dictionary) -> String:     # "5♥" for the deck grid
	const SUITS := ["♣", "♦", "♥", "♠"]
	return "%s%s" % [CambioGame.RANK_NAMES[c.rank], SUITS[c.suit]]
```

## 5.7 Effect reference

Every `effects` list holds three kinds of entries. The **validator** (5.9) rejects anything not listed here.
The lists below are read from constants in the code (`EffectStack`, `Triggers`, `ScoreRules`, `Content`), so they cannot drift from the implementation.

### 5.7.1 Stat effects: `{stat, op, value, ...}`

| Key | Meaning |
|---|---|
| `stat` | which number to change (table below) |
| `op` | `add`, `mul` or `set` (`EffectStack.OPS`) |
| `value` | number (bool for flag stats) |
| `priority` | optional int; resolution order (below) |
| `target` | `self` (default), `opponents`, `all` (`EffectStack.TARGETS`) |
| `min` / `max` | optional; clamp the result after this effect |
| `per` | optional `"tag:<tag>"`: scale by the number of owned sources with that tag |
| `if` | optional `"tag_count(<tag>) <op> N"`; the effect only applies while it holds. `<op>` is `>= <= == != > <` |

**Stats** (`EffectStack.stat_names()`):

| Group | Stat | Default | Meaning |
|---|---|---|---|
| Game seat (`CambioGame.DEFAULT_MODS`) | `hand_size` | 4 | cards dealt |
| | `peeks` | 2 | initial peeks (clamped to the hand size) |
| | `turn_limit` | 0 | turns per game, 0 = unlimited. Charms add to it; the base comes from `turn_cap` |
| | `no_penalty` | false | flag: wrong matches cost nothing (use `op: set`, `value: true`) |
| | `red_king` | 20 | value of red kings in this seat's hand |
| | `score_offset` | 0 | added to the final score |
| Run (`EffectStack.RUN_STATS`, player only) | `qualifier_threshold` | `RunData.qualifier_threshold(stage)` | qualifier score limit |
| | `turn_cap` | `RunData.turn_cap(stage)` | base `turn_limit` of **all** seats |
| | `phase_reward_bonus` | 0 | extra gold for clearing a phase |
| | `interest_cap` | 5 | maximum interest gold |
| | `shop_discount` | 0 | price reduction (price never below 1) |
| | `gold_gain` | 0 | added to every positive gold gain |
| Boss AI (`EffectStack.AI_STATS`, boss cheats) | `ai_reaction_mul` | 1.0 | multiplies the AI's match reaction time (`mul` 0.45 = faster) |
| | `ai_cheat_swaps` | 0 | secret card swaps per game |
| | `ai_sees_top_deck` | false | flag: AI knows the top deck card |

**Resolution** (`stat(owner, name, base)`): effects sorted by ascending `priority`, ties by registration order.
Default priorities: `add` 100, `mul` 200, `set` 300. So by default additions come first, a `set` wins over them,
and `priority: 310` makes a `set` beat another default `set` (Cold Hands vs. Heavy Crown style conflicts).
Registration order: stage mods, then your slots, then (in the boss phase) the boss's cheats.

**Targets**: a charm's effects belong to the player, a cheat's to the boss seat. `self` = the owner's seat,
`opponents` = every other seat, `all` = everyone. Stage mods must use `all`.
Run stats are only read for the player; `target` is irrelevant there except that stage mods use `all`.

**Synergies** (`per` and `tag_count`): the *tag count* of an owner is the number of its sources (charms in slots,
boss cheats) carrying that tag; stage mods are not counted; owning a source twice counts twice, and the source itself counts.
* `per: "tag:economy"` with `add` → `value × n`; with `mul` → `value ^ n`; with `set` it is ignored.
  The same key also scales the gold of a `gain_gold` trigger.
* `if: "tag_count(vision) >= 2"` → the effect is only active while the count holds.

### 5.7.2 Hooks: scoring (`ScoreRules`)

`{"on": "score_card" | "score_hand", "if"?, "do", "value", "priority"?, "target"?, "suit"?}`. Hooks use `target` (not `who`).
Default priority 0; they run in ascending priority, ties: stack before the card's spell. Spell hooks apply to the card they sit on.

| `on` | `do` (`value` required) | `if` (optional) |
|---|---|---|
| `score_card` | `set_value`, `mul_value`, `add_value` | `holder_is_enemy`, `card_is_king`, `card_not_suit` (needs `suit`) |
| `score_hand` | `set_score` | `hand_all_suit` (needs `suit`) |

`suit` is 0 clubs, 1 diamonds, 2 hearts, 3 spades. The card value starts as `point_value` (with `red_king` applied).
A spell supports only `score_card`. Priorities used so far: Midas 100 (set), Hollow 110, Heartbreak 200 (mul), Thorn 300 (add).

### 5.7.3 Triggers: events (`Triggers`)

`{"on", "who"?, "if"?, "do", "value"?, "priority"?, "per"?, "text"?, "label"?, "fail"?, "consume"?, "mode"?}`

**Events** (`on`):

| Fired by | Event | Context | Typical use |
|---|---|---|---|
| `CambioGame` | `match_success` | seat = matcher, holder = card's holder | gold per match, free give, bounty |
| | `card_discarded` | seat = discarder | echo (peek after discard) |
| | `card_given` | seat = giver, target = receiver | anchor |
| | `peek` | seat = peeker, holder = whose card | informant |
| `Run` | `game_start` | seat = player | spyglass |
| | `game_end` | seat; also once per card in hand for its spell | golden |
| | `life_lost` | seat | phoenix |
| | `gold_gained` | seat, amount (never fired for gains caused by a `gold_gained` effect, so no loops) | gold chains |
| | `use` | only the item being used | consumables |
| | `purchase` | only the instant being bought | heart |

**`who`** (`Triggers.WHO`): `owner` (default) — the acting seat is the source's owner; `enemy` — it is not; `any`.
The owner of a charm is the player, of a cheat the boss, of a spell the **card's owner** (the seat whose deck it came from).

**Conditions** (`if`, `Triggers.CONDITIONS`): `card_foreign` (the card belongs to someone else), `has_opponents`,
`has_turn_limit`, or `tag_count(<tag>) <op> N`. For `use` events a failing `if` aborts the use and shows `fail`.

**Actions** (`do`):

| Executed by | Action | Parameters |
|---|---|---|
| `CambioGame` | `add_score` | `value` (negative = better) |
| | `waive_give` | – (matching someone else's card costs no card) |
| | `peek_own` | – (allow an own-card peek after the discard) |
| | `stick` | – (anchors the given card) |
| `Run` | `gain_gold` | `value`, optional `per`, `label` (reward line), `text` |
| | `gain_life` | `value` |
| | `grant_peek` | `mode` (`own` / `other`) and `text` required |
| | `add_turns` | `value` |
| | `reveal_random_opponent_card` | – |
| | `prevent_life_loss` | optional `consume: true` (remove the source), `text` |

**`text`** is a log line with placeholders `{source}` (name of the content), `{value}`, `{actor}`, `{target}`.
Chains are capped at `Triggers.MAX_DEPTH` (8). Event order: ascending `priority`, ties: stack before spell.

### 5.7.4 Tags

Tags group content for synergies and display. Valid tags: `Content.TAGS` = tempo, vision, defense, match, economy, kings, score, curse, hearts.
`Content.with_tag(tag)` lists the ids. **A new tag**: add the name to `Content.TAGS`, then use it. Nothing else is needed.

### 5.7.5 Content fields (`Content.FIELDS`)

`name`, `desc` (required), `tags`, `kind` (charm/item/instant), `rarity` (keys of `RunData.RARITY_COLORS`), `price`, `color` (spells), `signature` (cheats), `effects`;
bosses: `id`, `cheat` or `cheats`, `scene`.

### 5.7.6 A new kind of action or stat

Only here is real code required, and it is small:
* **New stat**: add the name to `EffectStack.RUN_STATS` / `AI_STATS` (or a key to `CambioGame.DEFAULT_MODS`), and read it with `Run.stat("name", base)` (run), `_seat_mods` (seat) or `_effects.stat(seat, "name", base)` (AI).
* **New engine action**: add it to `Triggers.ENGINE_ACTIONS` and handle it in `CambioGame._act`.
* **New run action**: add it to `Triggers.RUN_ACTIONS` (and `ACTION_REQUIRES` for mandatory parameters) and handle it in `Run._run_action`.
* **New event**: add it to `ENGINE_EVENTS` / `RUN_EVENTS` and call `_fire(...)` (engine) or the run's fire helper at the right place.
The validator and this reference follow automatically because they read the constants.

## 5.8 New item in 5 lines

A charm that gives +$2 whenever you match, and one more turn per game:

```gdscript
# scripts/content/charms.gd, inside DATA
"lucky_coin": {"name": "Lucky Coin", "kind": "charm", "rarity": "common", "price": 5, "tags": ["economy", "tempo"],
	"desc": "+$2 per match and +1 turn in every game.",
	"effects": [{"on": "match_success", "do": "gain_gold", "value": 2, "text": "{source}: +${value}."},
				{"stat": "turn_limit", "op": "add", "value": 1}]},
```

Then run `test_content.gd` (typos), `test_run.gd` (nothing broke) and the strength check
`calibrate_run.gd -- --compare=lucky_coin` (5.9). No other file changes; shop, save, tooltips and the AI pick it up automatically.
More recipes: Chapter 16.

## 5.9 Validate and measure new content

```powershell
& $g --headless --path . --script res://tests/test_content.gd
& $g --headless --path . --script res://tests/calibrate_run.gd -- --trials=30 --compare=lucky_coin
```

* `test_content.gd` runs `ContentValidator.validate_all()` over every content definition. It checks fields, tags, rarity,
  price, stats/ops/targets, `per`/`if` syntax, hook and trigger events/actions/conditions/`who`, required parameters,
  `text` placeholders, and which kinds of effects each content type may carry. A typo fails the test with a message like
  `lucky_coin: effects[0]: unknown action 'gain_gld' for event 'match_success' (valid: ...)`. The test also contains negative cases proving that typos are caught.
* `calibrate_run.gd --compare=<ids | charm | spell | cheat | stage_mod | all>` simulates AI runs **with and without** the content
  (same seeds) and prints the change of qualifier / tourney / boss win rates and the solo average. `--stages=4` and `--trials=N` change
  the setup. Charms go in a slot, spells on every 4th deck card, cheats on the boss, stage mods replace the stage's mod.
  Items and instants are reported as "not simulated". Example:

```
stage  4 hourglass [charm    ]  qualifier  90% -> 100% (+10)  tourney  40% ->  50% (+10)  boss  60% ->  60% (+0)  solo avg 7.1 -> 6.5 (-0.6)
```

A big positive boss/tourney delta means the content is strong; compare it with similar-priced content before you pick a price.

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
