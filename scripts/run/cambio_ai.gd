extends RefCounted
class_name CambioAI
## A computer opponent for local games. It only acts on what its seat could know
## (cards it peeked, public discards), plus whatever its boss cheats allow.

const UNKNOWN_VALUE := 6.5

var seat := 0
var personality: Dictionary
var skill := 0.5               # 0..1: memory reliability and decision quality
var cheats: Array = []
var memory := {}               # card id -> [rank, suit]
var used_pickpocket := false

var _rng := RandomNumberGenerator.new()


func _init(p_seat: int, p_personality: String, p_skill: float, p_cheats: Array = [], rng_seed: int = 0) -> void:
	seat = p_seat
	personality = RunData.PERSONALITIES[p_personality]
	skill = p_skill
	cheats = p_cheats
	if rng_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = rng_seed


## Seconds to wait before acting, so the table feels human.
func think_time() -> float:
	return _rng.randf_range(0.55, 1.1) * personality.speed


## Seconds before slamming a match it has spotted.
func reaction_time() -> float:
	var base: float = lerpf(2.6, 0.9, skill) * float(personality.speed)
	if cheats.has("quick_hands"):
		base *= 0.45
	return base * _rng.randf_range(0.8, 1.25)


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


# --- Decisions -------------------------------------------------------------

## Returns [action, card_id] or [] when there is nothing to do.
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
		CambioGame.Turn.AWAIT_DRAW:
			return _decide_start(game)
		CambioGame.Turn.HOLDING_DECK:
			return _decide_held(game, false)
		CambioGame.Turn.HOLDING_DISCARD:
			return _decide_held(game, true)
		CambioGame.Turn.PEEK_OWN:
			var unknown := _unknown_own(game)
			return ["ability_peek", unknown[0]] if not unknown.is_empty() else ["skip", -1]
		CambioGame.Turn.PEEK_OTHER:
			var target := _peek_target(game)
			return ["ability_peek", target] if target != -1 else ["skip", -1]
		CambioGame.Turn.SWAP_OWN:
			var worst := _worst_own(game, game._givable(seat))
			return ["ability_swap", worst] if worst != -1 and _value(game, worst) > UNKNOWN_VALUE else ["skip", -1]
		CambioGame.Turn.SWAP_OTHER:
			return ["ability_swap", _swap_target(game)]
	return []


## Lowest remembered opponent card, or a random one when nothing is known.
func _swap_target(game: CambioGame) -> int:
	var best := -1
	var best_v := UNKNOWN_VALUE
	var pool: Array = []
	for s in game.seat_count():
		if s == seat or not game.active[s]:
			continue
		for id in game._givable(s):
			pool.append(id)
			if memory.has(id) and _value(game, id) < best_v:
				best = id
				best_v = _value(game, id)
	if best != -1:
		return best
	return -1 if pool.is_empty() else pool[_rng.randi_range(0, pool.size() - 1)]


## A card id to slam on the pile right now, or -1.
func match_choice(game: CambioGame) -> int:
	if game.phase != CambioGame.Phase.PLAY or not game.match_open or game.discard.is_empty():
		return -1
	if game.match_owner != -1 and game.match_owner != seat:
		return -1
	if game.pending_gives.has(seat):
		return -1
	if game.current == seat and game.turn_state != CambioGame.Turn.AWAIT_DRAW:
		return -1
	observe(game)
	var top_rank: int = game.cards[game.discard.back()].rank
	for id in game.hands[seat]:
		if id != null and not game.stuck.has(id) and memory.has(id) and memory[id][0] == top_rank:
			return id
	if personality.steal and not game._givable(seat).is_empty():
		for s in game.seat_count():
			if s == seat or not game.active[s]:
				continue
			for id in game.hands[s]:
				if id != null and not game.stuck.has(id) and memory.has(id) and memory[id][0] == top_rank:
					return id
	if personality.blind > 0.0 and _rng.randf() < personality.blind:
		var unknown := _unknown_own(game)
		if not unknown.is_empty():
			return unknown[_rng.randi_range(0, unknown.size() - 1)]
	return -1


## Boss cheat: returns [own_id, victim_card_id] to steal-swap, or [].
func pickpocket_choice(game: CambioGame, victim: int) -> Array:
	if not cheats.has("pickpocket") or used_pickpocket:
		return []
	if game.phase != CambioGame.Phase.PLAY or game.current != seat or game.turn_state != CambioGame.Turn.AWAIT_DRAW:
		return []
	if game.turns_taken[seat] < 1:
		return []
	var own := _worst_own(game, game._givable(seat))
	var theirs: Array = game._givable(victim)
	if own == -1 or theirs.is_empty():
		return []
	if _value(game, own) < UNKNOWN_VALUE:
		return []
	used_pickpocket = true
	return [own, theirs[_rng.randi_range(0, theirs.size() - 1)]]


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
		if cheats.has("marked_deck") and not game.deck.is_empty():
			deck_guess = game.card_value(game.deck.back(), seat)
		if worst != -1 and v <= personality.take_max and _value(game, worst) - v > personality.swap_margin + 0.5 and v < deck_guess + 1.0:
			return ["take_discard", -1]
	return ["draw", -1]


func _decide_held(game: CambioGame, must_swap: bool) -> Array:
	var held := game.held
	var v := float(game.card_value(held, seat))
	var rank: int = game.cards[held].rank
	var spell: String = game._spell(held)
	var options: Array = game._swappable(seat)
	var worst := _worst_own(game, options)
	if must_swap:
		return ["swap", worst]
	# Keep a held card that pairs with a known card: discard it and slam the pair later.
	var worst_v := _value(game, worst) if worst != -1 else -100.0
	if worst != -1 and worst_v - v > personality.swap_margin:
		# Smart players keep a 7/8 ability only if the swap gain is small.
		if (rank == 7 or rank == 8 or spell == "echo") and worst_v - v < 2.0 and skill > 0.5:
			return ["discard", -1]
		return ["swap", worst]
	return ["discard", -1]


func estimate_hand(game: CambioGame) -> float:
	var total := float(game.mods[seat].score_offset + game.bonus[seat])
	for id in game.hands[seat]:
		if id != null:
			total += _value(game, id)
	return total


func _value(game: CambioGame, id: int) -> float:
	if not memory.has(id):
		return UNKNOWN_VALUE
	var m: Array = memory[id]
	# Value of the remembered face as it would count in our hand.
	var fake := {"rank": m[0], "suit": m[1], "spell": game._spell(id) if game.cards.has(id) else ""}
	var v := float(CambioGame.point_value(fake.rank, fake.suit))
	if fake.spell == "hollow":
		return 0.0
	if fake.rank == 13:
		if game.mods[seat].midas:
			v = -1
		elif v == 20:
			v = game.mods[seat].red_king
	if fake.spell == "thorn" and game.spell_owner != -1 and seat != game.spell_owner:
		v += 5
	return v


func _worst_own(game: CambioGame, ids: Array) -> int:
	var best := -1
	var best_v := -1e9
	for id in ids:
		var v := _value(game, id)
		# Prefer swapping out an unknown card over a known one of equal value.
		if not memory.has(id):
			v += 0.01
		if v > best_v:
			best_v = v
			best = id
	return best


func _unknown_own(game: CambioGame) -> Array:
	var out: Array = []
	for id in game.hands[seat]:
		if id != null and not memory.has(id):
			out.append(id)
	return out


func _peek_target(game: CambioGame) -> int:
	var options: Array = []
	for s in game.seat_count():
		if s == seat or not game.active[s]:
			continue
		for id in game.hands[s]:
			if id != null and not memory.has(id):
				options.append(id)
	if options.is_empty():
		return -1
	return options[_rng.randi_range(0, options.size() - 1)]
