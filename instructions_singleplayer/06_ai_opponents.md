# Chapter 6 — AI Opponents (`CambioAI`)

Matches file: `scripts/run/cambio_ai.gd`

An AI player needs three things:
1. **Memory** of the cards it has seen.
2. **Decisions**: what to do on its turn.
3. **Reactions**: when to slam a match.

It must only use what its seat could know, unless a boss **cheat** says otherwise.
If it read every face-down card it would be unbeatable and no fun.

```gdscript
extends RefCounted
class_name CambioAI
## A computer opponent for local games. It only acts on what its seat could know
## (cards it peeked, public discards), plus whatever its boss cheats allow.

const UNKNOWN_VALUE := 6.5    # average card value: our guess for an unseen card

var seat := 0
var personality: Dictionary   # a row from RunData.PERSONALITIES
var skill := 0.5              # 0..1: memory reliability and decision quality
var cheats: Array = []        # boss cheats, e.g. ["marked_deck", "pickpocket"]
var memory := {}              # card id -> [rank, suit]
var swaps_used := 0

var _rng := RandomNumberGenerator.new()
```

> **Important design choice:** the AI is a plain `RefCounted`, **not** a `Node`. It has no timers
> and no `_process`. It only answers questions: "what would you do now?".
> **Timing** (thinking pauses, reaction speed) is handled by `Run` (Chapter 8).
> Because of this split, tests can run 1000 AI games in a second (Chapter 14).
>
> In Python you would write it as a pure strategy class:
> ```python
> class CambioAI:
>     def decide(self, game) -> tuple[str, int] | None: ...
>     def match_choice(self, game) -> int: ...
> ```

## 6.1 Memory

The AI learns card faces in two ways:
* **Private reveals.** Its own initial peeks and 7/8 peeks arrive as `reveal` events. `Run` routes each one to the AI it belongs to.
* **Public information.** The discard pile, and a card taken from the pile, are visible to everyone.

```gdscript
## Called for every reveal this seat is allowed to see.
func remember(card_id: int, rank: int, suit: int) -> void:
	# Weak players sometimes misremember what they saw.
	if _rng.randf() < (1.0 - skill) * 0.18:
		rank = clampi(rank + (1 if _rng.randf() < 0.5 else -1), 1, 13)
	memory[card_id] = [rank, suit]


## Public faces (discard pile, a held card taken from the pile) are always known.
func observe(game: CambioGame) -> void:
	for id in game.discard:
		memory[id] = [game.cards[id].rank, game.cards[id].suit]
	if game.held != -1 and (game.held_public or game.current == seat):
		memory[game.held] = [game.cards[game.held].rank, game.cards[game.held].suit]


## Forget a little at the start of each of our turns.
func decay() -> void:
	var chance := (1.0 - skill) * 0.06
	for id in memory.keys():
		if _rng.randf() < chance:
			memory.erase(id)
```

**Skill makes the AI human.** A skill-0.3 AI (stage 1) misremembers about 13% of reveals and slowly forgets.
A skill-0.9 AI almost never does. This one number scales difficulty across stages (see `RunData.skill`).

> `observe()` reads `game.cards[id]` directly. That is fine **only** for public cards.
> When you add AI features, ask: "could a human in this seat know this?"

## 6.2 Valuing cards

```gdscript
func _value(game: CambioGame, id: int) -> float:
	if not memory.has(id):
		return UNKNOWN_VALUE
	var m: Array = memory[id]
	var v := float(CambioGame.point_value(m[0], m[1]))
	...  # the real code asks game.score_card(...), so hooks (hollow, midas, thorn, ...) and red_king apply exactly as in the rules
	return v


func estimate_hand(game: CambioGame) -> float:
	var total := float(game.mods[seat].score_offset + game.bonus[seat])
	for id in game.hands[seat]:
		if id != null:
			total += _value(game, id)
	return total
```

`_worst_own(ids)` returns the card the AI *believes* is worth the most. That is the card to swap away or give away.

## 6.3 The decision function

One entry point is called whenever it might be this seat's move.
It returns `[action, card_id]`, or `[]` for "nothing to do":

```gdscript
func decide(game: CambioGame) -> Array:
	observe(game)
	if game.pending_gives.has(seat):
		return ["give", _worst_own(game, game._givable(seat))]
	if game.phase == CambioGame.Phase.PEEK:
		if game.peeks_left[seat] > 0:
			for id in game.hands[seat]:
				if id != null and not memory.has(id):
					return ["peek_initial", id]
			return ["peek_initial", game._cards_of(seat)[0]]
		return []
	if game.phase != CambioGame.Phase.PLAY or game.current != seat:
		return []
	match game.turn_state:
		CambioGame.Turn.AWAIT_DRAW:      return _decide_start(game)
		CambioGame.Turn.HOLDING_DECK:    return _decide_held(game, false)
		CambioGame.Turn.HOLDING_DISCARD: return _decide_held(game, true)
		CambioGame.Turn.PEEK_OWN:
			var unknown := _unknown_own(game)
			return ["ability_peek", unknown[0]] if not unknown.is_empty() else ["skip", -1]
		CambioGame.Turn.PEEK_OTHER:
			var target := _peek_target(game)
			return ["ability_peek", target] if target != -1 else ["skip", -1]
	return []
```

The returned action names are **the same strings the player's clicks send** (`"draw"`, `"swap"`, …).
So `Run` passes them to `game.apply(seat, action, card)` exactly like a human move.
The AI can't do anything a player couldn't do (except through cheats).

### Start of turn: Cambio, take the discard, or draw

```gdscript
func _decide_start(game: CambioGame) -> Array:
	decay()
	var est := estimate_hand(game)
	var unknown := _unknown_own(game).size()
	var left := game.turns_left(seat)
	var threshold: float = personality.cambio_at
	if game.cambio_caller == -1 and left != 1 and est <= threshold and unknown <= (2 if personality.name == "Reckless" else 1):
		if game.turns_taken[seat] >= 1 or est <= 2:
			return ["cambio", -1]
	# Take the discard if it beats our worst card by enough.
	if not game.discard.is_empty() and not game._swappable(seat).is_empty():
		var top: int = game.discard.back()
		var v := float(game.card_value(top, seat))
		var worst := _worst_own(game, game._swappable(seat))
		var deck_guess := UNKNOWN_VALUE
		if _effects.flag(seat, "ai_sees_top_deck") and not game.deck.is_empty():     # CHEAT: knows the deck top
			deck_guess = game.card_value(game.deck.back(), seat)
		if worst != -1 and v <= personality.take_max and _value(game, worst) - v > personality.swap_margin + 0.5 and v < deck_guess + 1.0:
			return ["take_discard", -1]
	return ["draw", -1]
```

The personality numbers from Chapter 5 show up here directly: `cambio_at`, `take_max`, `swap_margin`.
**Adding a new personality is a data change only.**

### Holding a card

```gdscript
func _decide_held(game: CambioGame, must_swap: bool) -> Array:
	var held := game.held
	var v := float(game.card_value(held, seat))
	var rank: int = game.cards[held].rank
	var spell: String = game._spell(held)
	var options: Array = game._swappable(seat)
	var worst := _worst_own(game, options)
	if must_swap:
		return ["swap", worst]
	var worst_v := _value(game, worst) if worst != -1 else -100.0
	if worst != -1 and worst_v - v > personality.swap_margin:
		# Smart players keep a 7/8 ability only if the swap gain is small.
		if (rank == 7 or rank == 8 or spell == "echo") and worst_v - v < 2.0 and skill > 0.5:
			return ["discard", -1]
		return ["swap", worst]
	return ["discard", -1]
```

## 6.4 Slamming matches

Matching is **not turn-based**. Anyone can slam while the pile is open.
So it gets its own question, which `Run` asks every frame:

```gdscript
## A card id to slam on the pile right now, or -1.
func match_choice(game: CambioGame) -> int:
	if game.phase != CambioGame.Phase.PLAY or not game.match_open or game.discard.is_empty():
		return -1
	...
	var top_rank: int = game.cards[game.discard.back()].rank
	for id in game.hands[seat]:                                   # 1) own known card
		if id != null and not game.stuck.has(id) and memory.has(id) and memory[id][0] == top_rank:
			return id
	if personality.steal and not game._givable(seat).is_empty():  # 2) someone else's known card
		...
	if personality.blind > 0.0 and _rng.randf() < personality.blind:   # 3) reckless guess
		...
	return -1
```

How *fast* it slams is a separate function, so `Run` can turn it into a timer:

```gdscript
func reaction_time() -> float:
	var base: float = lerpf(2.6, 0.9, skill) * float(personality.speed)
	base *= float(_effects.stat(seat, "ai_reaction_mul", 1.0))     # CHEAT: quick_hands has mul 0.45
	return base * _rng.randf_range(0.8, 1.25)


func think_time() -> float:                # pause before normal moves, so the table feels human
	return _rng.randf_range(0.55, 1.1) * personality.speed
```

## 6.5 Boss cheats inside the AI

Cheats are data (Chapter 5): a list of `effects`. Game-rule stats (`turn_limit`, `peeks`, `no_penalty`, `score_offset`, ...) and
scoring hooks are applied by `Run`/`CambioGame` through the EffectStack. Cheats that change *AI behaviour* use the `ai_*` stats, and the AI
registers its cheats in its own `EffectStack` (`_effects`) and reads them:

| Cheat | Where |
|---|---|
| `marked_deck` | `ai_sees_top_deck` (flag): the AI considers `game.deck.back()` |
| `quick_hands` | `ai_reaction_mul` (`mul` 0.45): `reaction_time` is multiplied |
| `pickpocket` | `ai_cheat_swaps` (`add` 1): `pickpocket_choice()` allows that many swaps per game, after its first turn, if it holds a bad card |

```gdscript
## Boss cheat: returns [own_id, victim_card_id] to steal-swap, or [].
func pickpocket_choice(game: CambioGame, victim: int) -> Array:
	if swaps_used >= int(_effects.stat(seat, "ai_cheat_swaps", 0)):
		return []
	...
	swaps_used += 1
	return [own, theirs[_rng.randi_range(0, theirs.size() - 1)]]
```

`Run` then calls `game.cheat_swap(seat, own, theirs)` (Chapter 3.7).

## 6.6 Each AI gets its own seeded RNG

```gdscript
func _init(p_seat: int, p_personality: String, p_skill: float, p_cheats: Array = [], rng_seed: int = 0) -> void:
	seat = p_seat
	personality = RunData.PERSONALITIES[p_personality]
	skill = p_skill
	cheats = p_cheats
	for id in cheats:
		_effects.add_source(seat, Content.def(id).get("effects", []), id)
	if rng_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = rng_seed
```

`Run` passes `seed_val + seat * 7919` (any prime works). The same run seed then produces the same AI behaviour,
which makes bug reports reproducible: "seed K7PX2M, stage 3, boss loses every game".

## Check it works

`tests/test_run.gd` → `test_ai_games()` lets AIs play hundreds of complete games against each other
with `Run.play_out()` and checks that none of them stall. Run the tests:

```powershell
& $g --headless --path . --script res://tests/test_run.gd
```

For a quick manual check, make one AI play a solo game:

```gdscript
extends SceneTree
func _init() -> void:
	var g := CambioGame.new(["Bot"], 7, [{"turn_limit": 8}])
	var ai := CambioAI.new(0, "shark", 0.8, [], 7)
	g.start()
	var guard := 0
	while g.phase != CambioGame.Phase.ENDED and guard < 200:
		guard += 1
		for e in g.take_events():
			if e.type == "reveal" and (e.to == -1 or e.to == 0):
				ai.remember(e.card, e.rank, e.suit)
		var d := ai.decide(g)
		if d.is_empty():
			g.tick(CambioGame.GIVE_TIMEOUT)   # nothing to do: let timed states expire
			continue
		g.apply(0, d[0], d[1])
	print("score: ", g.scores[0], "  (", g.end_reason, ")")
	quit()
```

A shark at skill 0.8 usually ends a solo game with a score between 5 and 20.
