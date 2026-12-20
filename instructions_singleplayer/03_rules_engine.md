# Chapter 3 â€” The Rules Engine (with singleplayer hooks)

Matches file: `scripts/core/cambio_game.gd`

`CambioGame` is **one game of Cambio** as a plain object. It has no graphics, no timers, no networking and no AI.
You create it, call methods on it, and read its fields. In Python terms it is a class you could
drive entirely from a REPL or from pytest.

```python
g = CambioGame(["You", "Moss"], seed=42)
g.start()
assert g.draw_deck(0) == ""        # "" means OK, anything else is the error text
```

```gdscript
var g := CambioGame.new(["You", "Moss"], 42)
g.start()
assert(g.draw_deck(0) == "")
```

## 3.1 Build the base engine first

The base rules (deal, peek, draw, swap, 7/8 abilities, matching, Cambio, scoring) are the same as in multiplayer.
Follow the original chapter step by step:

> **[`../instructions/03_rules_engine.md`](../instructions/03_rules_engine.md)**, sections 3.1â€“3.9.

Things you can **ignore** there for singleplayer:
* "a malicious client could send anything". Validating every action is still good practice, because it also catches AI bugs.
* `remove_seat` (players disconnecting). Keep the function; nobody calls it in singleplayer.

Then come back here and add the **singleplayer hooks**. They are small, and each one is opt-in.
With default values the game behaves exactly like the multiplayer rules.

## 3.2 The design trick: per-seat "mods"

Charms (yours) and cheats (the boss's) all change rules **for one seat**:
"you get 2 more turns", "the boss never takes penalty cards", "your red kings count 10".

Writing `if has_charm("hourglass")` inside the rules would tie the rules engine to the shop.
Instead the engine only knows two generic things, and **neither mentions a charm**:

1. a small dictionary of **knobs** per seat (`mods`), and
2. an **`EffectStack`** (`scripts/effects/effect_stack.gd`) that holds the *effects* of every charm, item, spell,
   cheat and stage effect in play, and answers questions such as "what is this seat's `turn_limit`?".

```gdscript
## Per-seat rule modifiers (charms, boss cheats, stage effects). Multiplayer uses the defaults.
const DEFAULT_MODS := {
	"hand_size": HAND_SIZE,
	"peeks": INITIAL_PEEKS,
	"turn_limit": 0,        # turns this seat gets per round; 0 = unlimited
	"no_penalty": false,    # wrong matches cost no penalty card
	"red_king": 20,         # value of red kings in this seat's hand
	"score_offset": 0,      # added to this seat's final score
}
```

Those six keys are the whole list of game-rule stats. Everything else the old code had as a knob
(`midas`, `free_give`) is now a **trigger or hook effect** in the content data (Chapter 5.7): Midas is
`{"on": "score_card", "if": "card_is_king", "do": "set_value", "value": -1}`, Double Agent is
`{"on": "match_success", "if": "card_foreign", "do": "waive_give"}`.

`Run` builds the stack from the data and resolves the knobs through it (Chapter 8.3). The engine never hears the word "charm".

```mermaid
flowchart LR
    Data["Content data<br/>(charms, cheats, stage mods)"] --> ES[Run._build_stack: EffectStack]
    ES --> SM["Run._seat_mods: stat() per seat"]
    SM --> Mods["seat_mods = [{turn_limit: 10}, {no_penalty: true}]"]
    Mods --> CG["CambioGame.new(names, seed, seat_mods, stack)"]
    ES --> CG
```

The constructor merges each seat's overrides on top of the defaults and keeps the stack for hooks and triggers:

```gdscript
func _init(player_names: Array, rng_seed: int = 0, seat_mods: Array = [], effect_stack: EffectStack = null) -> void:
	names = player_names.duplicate()
	if effect_stack != null:
		effects = effect_stack
	if rng_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = rng_seed
	for i in names.size():
		var m := DEFAULT_MODS.duplicate()
		if i < seat_mods.size():
			m.merge(seat_mods[i], true)     # Python: m = {**DEFAULT_MODS, **seat_mods[i]}
		mods.append(m)
		active.append(true)
		hands.append([])
		peeks_left.append(clampi(m.peeks, 0, m.hand_size))
		scores.append(0)
		turns_taken.append(0)
		extra_turns.append(0)
		bonus.append(0)
		free_peeks.append({"own": 0, "other": 0})
```

Add these new state fields next to the original ones:

```gdscript
var mods: Array = []             # per seat: DEFAULT_MODS merged with overrides
var effects: EffectStack = EffectStack.new() # hook effects (scoring) and triggers of charms/cheats
var turns_taken: Array = []      # per seat
var extra_turns: Array = []      # per seat, granted mid-round (Sand Timer)
var bonus: Array = []            # per seat score adjustments from spells
var free_peeks: Array = []       # per seat {"own": n, "other": n} from items
var stuck := {}                  # card id -> true: anchored, can't leave its hand
```

Who a spell "belongs to" is stored on the card itself: `cards[id].owner` is the seat the card came from
(`start(deck, deck_owner)` stamps the deck's cards, a card moved to another hand keeps its owner; -1 = nobody). Spell effects use it as the effect's owner,
so Anchor and Thorn only work for the player's own deck cards. There is no global `spell_owner` any more.

`stuck` is a dict used as a **set**. GDScript has no `set` type, so `{id: true}` plus `.has(id)` is the usual replacement.

## 3.3 Custom decks and spells on cards

In multiplayer the deck is always 52 standard cards. In the roguelite **your deck is part of your progress**:
you can add cards, remove cards and enchant cards. So `start()` accepts a deck:

```gdscript
static func standard_deck() -> Array:
	var out: Array = []
	for suit in 4:
		for rank in range(1, 14):
			out.append({"rank": rank, "suit": suit, "spell": ""})
	return out


## `custom_deck` is an Array of {rank, suit, spell}; empty means a standard 52-card deck.
func start(custom_deck: Array = []) -> void:
	var fresh: Array = []
	for c in (standard_deck() if custom_deck.is_empty() else custom_deck):
		fresh.append({"rank": int(c.rank), "suit": int(c.suit), "spell": str(c.get("spell", ""))})
	_shuffle(fresh)
	for c in fresh:
		var id := _new_id()
		cards[id] = c
		deck.append(id)
	for seat in seat_count():
		for i in mods[seat].hand_size:          # hand size is now a mod
			if not deck.is_empty():
				hands[seat].append(deck.pop_back())
	phase = Phase.PEEK
	_log("Everyone peeks at their own cards.")
	if _all_peeked():                           # e.g. a seat with 0 peeks
		_begin_play()
```

A card is now `{rank, suit, spell}`. A small helper reads the spell:

```gdscript
func _spell(id: int) -> String:
	return cards[id].get("spell", "")
```

## 3.4 Turn limits

"You always have limited turns" is a mod: `turn_limit`. Two helpers:

```gdscript
func turn_limit(seat: int) -> int:
	var base: int = mods[seat].turn_limit
	return 0 if base <= 0 else base + extra_turns[seat]


## -1 when the seat has unlimited turns.
func turns_left(seat: int) -> int:
	var limit := turn_limit(seat)
	return -1 if limit <= 0 else maxi(0, limit - turns_taken[seat])


func _has_turns(seat: int) -> bool:
	return turns_left(seat) != 0          # -1 (unlimited) counts as "has turns"
```

Then `_finish_turn` counts turns and **skips seats that are out of turns**.
When nobody has turns left, the round ends:

```gdscript
func _finish_turn() -> void:
	if phase == Phase.ENDED:
		return
	turns_taken[current] += 1
	turn_state = Turn.AWAIT_DRAW
	held = -1
	for i in range(1, seat_count() + 1):
		var s := (current + i) % seat_count()
		if s == cambio_caller:
			_end_round("%s called Cambio." % names[cambio_caller])
			return
		if active[s] and _has_turns(s):
			current = s
			if cambio_caller != -1:
				_log("Last turn: %s." % names[current])
			elif turns_left(s) == 1:
				_log("%s is on their final turn." % names[current])
			return
	_end_round("Everyone is out of turns.")
```

**Solo games come for free.** In the qualifier there is only one seat.
`range(1, 2)` checks seat `(0 + 1) % 1 = 0`, which is yourself. So:
* If you called Cambio, the game ends immediately.
* Otherwise you just keep playing until your turns run out.

The Sand Timer item uses this:

```gdscript
func add_turns(seat: int, amount: int) -> void:
	if turn_limit(seat) > 0:
		extra_turns[seat] += amount
		_log("%s gains %d extra turns." % [names[seat], amount])
```

## 3.5 Scoring with mods and spells

The original `hand_score` adds up `point_value(rank, suit)`. Now each card's value can depend on
**who holds it** (Midas, Cold Hands, Thorn). The value goes through two steps: the `red_king` mod, then the
**`score_card` hooks** of the EffectStack (charms, cheats and the card's own spell):

```gdscript
func hand_score(seat: int) -> int:
	var held := _cards_of(seat)
	var total: int = mods[seat].score_offset + bonus[seat]
	for id in held:
		total += card_value(id, seat)
	var suits: Array = held.map(func(id): return cards[id].suit)
	return ScoreRules.apply_hand(total, {"suits": suits, "holder": seat}, effects.hooks(ScoreRules.ON_HAND, seat))


## What a card is worth while `holder` has it, including charms and spells.
func card_value(id: int, holder: int) -> int:
	var c: Dictionary = cards[id]
	return score_card(c.rank, c.suit, c.get("spell", ""), holder, c.get("owner", -1))


func score_card(rank: int, suit: int, spell: String, holder: int, owner: int = -1) -> int:
	var v := point_value(rank, suit)
	if rank == 13 and v == 20:
		v = mods[holder].red_king
	var ctx := {"rank": rank, "suit": suit, "holder": holder, "card_owner": owner}
	return ScoreRules.apply_card(v, ctx, ScoreRules.card_hooks(effects, holder, spell))
```

`ScoreRules` (`scripts/effects/score_rules.gd`) runs the hooks in ascending `priority` (ties: registration order,
stack before the card's spell). Hollow is `{"on": "score_card", "do": "set_value", "value": 0, "priority": 110}`,
Thorn is `{"on": "score_card", "if": "holder_is_enemy", "do": "add_value", "value": 5, "priority": 300}`.
The full list of hook actions and conditions is in Chapter 5.7.

## 3.6 Spells inside the actions

Spells (and charms) that react to something *happening* are **triggers**: the engine calls
`_fire(event, ctx, card_id)`, which hands the event to `Triggers.fire` together with the effects of the stack
and of the card's spell. The engine itself only implements four rule actions in `_act`:
`add_score`, `waive_give`, `peek_own`, `stick`. Any other action (e.g. `gain_gold`) goes out as an `"effect"` event
and the `Run` executes it.

| Spell | Event (where it is fired) | Effect |
|---|---|---|
| `echo` | `card_discarded` (`discard_held`) | `peek_own` â†’ the discarder may peek at one of their cards |
| `bounty` | `match_success` (`attempt_match`) | `add_score -3` for whoever matched |
| `anchor` | `card_given` (`give_card`) | `stick` â†’ `stuck[card_id] = true` |
| `hollow`, `thorn` | `score_card` hook | see 3.5 |
| `golden` | `game_end` (fired by `Run`, once per card still in a hand) | `gain_gold` |

Anchored cards are blocked everywhere a card could move:

```gdscript
# swap_held
if stuck.has(card_id):
	return "That card is anchored. It can't leave your hand."
# attempt_match
if stuck.has(card_id):
	return "That card is anchored. It can't be matched."
# give_card
if stuck.has(card_id):
	return "That card is anchored. Give another one."
```

Two more things live in `attempt_match`: the `no_penalty` mod (Iron Gut charm / Slippery cheat) and the
`waive_give` action of `match_success` (Double Agent charm: matching someone else's card is free):

```gdscript
_fire("match_success", ctx, card_id)
if owner == seat:
	...
elif ctx.get("waive_give", false):          # set by a "waive_give" effect
	_log("%s matches %s's %s and owes nothing." % [...])
...
if mods[seat].no_penalty:
	_log("%s misses the match but gets away with it." % names[seat])
	return ""
```

## 3.7 Item and cheat hooks

These are small public functions that `Run` calls. Players never call them directly.

```gdscript
## Grants a peek usable at any time during the round. `kind` is "own" or "other".
func grant_peek(seat: int, kind: String) -> void:
	free_peeks[seat][kind] += 1


func free_peek(seat: int, card_id: int) -> String:      # the click that spends it
	if phase == Phase.ENDED:
		return "The round is over."
	var owner := find_owner(card_id)
	if owner == -1:
		return "Pick a card in a hand."
	var kind := "own" if owner == seat else "other"
	if free_peeks[seat][kind] <= 0:
		return "You have no peek for that card."
	free_peeks[seat][kind] -= 1
	_reveal(card_id, [seat])
	return ""


## Boss cheat: silently trades one of `seat`'s cards with someone else's card.
func cheat_swap(seat: int, own_id: int, other_id: int) -> String:
	...  # validates ownership and anchors, swaps the two ids, logs it


func reveal_card(card_id: int, seat: int) -> void:      # Spyglass charm
	_reveal(card_id, [seat])
```

Add `"free_peek"` to the `apply()` router so the table can send it like any other action:

```gdscript
func apply(seat: int, action: String, card_id: int = -1) -> String:
	match action:
		"peek_initial": return peek_initial(seat, card_id)
		"draw": return draw_deck(seat)
		...
		"free_peek": return free_peek(seat, card_id)
	return "Unknown action."
```

## 3.8 The view: add the new fields

`view_for(seat)` (original 3.9) gets a few extra keys so the table can show them:

```gdscript
seats.append({
	"name": names[s],
	...
	"turns_left": turns_left(s),       # NEW
})
return {
	...
	"free_peeks": free_peeks[seat].duplicate(),   # NEW
	"stuck": stuck.keys(),                         # NEW
}
```

**Why keep `view_for` in singleplayer when nobody can cheat over the network?**
The table (`game.gd`) should only draw what you are allowed to know. If the screen code
could read `game.cards` directly, one bug would show you every face-down card.
The view is a **contract** between rules and screen. It is the same idea as returning a DTO from an API in Python.

## Check it works

Paste this into `tests/scratch.gd` and run it with `--headless --script`:

```gdscript
extends SceneTree
func _init() -> void:
	var g := CambioGame.new(["You"], 1, [{"turn_limit": 3, "peeks": 0}])
	g.start()
	print(g.phase == CambioGame.Phase.PLAY)   # true: 0 peeks -> play starts at once
	for i in 3:
		g.draw_deck(0)
		g.discard_held(0)
		if g.turn_state != CambioGame.Turn.AWAIT_DRAW:
			g.skip_ability(0)                  # drew a 7 or 8
	print(g.phase == CambioGame.Phase.ENDED, " ", g.end_reason)   # true Everyone is out of turns.
	quit()
```

Proper tests for all of this follow in Chapter 4.
