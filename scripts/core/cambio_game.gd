extends RefCounted
class_name CambioGame
## Authoritative, network-agnostic Cambio rules.
## Seats are 0..n-1. Cards carry random per-round ids so ids never leak identity.
## Every action returns "" on success or an error message. Side effects for
## clients (private reveals, log lines) are queued in `events`.

enum Phase { PEEK, PLAY, ENDED }
enum Turn { AWAIT_DRAW, HOLDING_DECK, HOLDING_DISCARD, PEEK_OWN, PEEK_OTHER, SWAP_OWN, SWAP_OTHER }

const HAND_SIZE := 4
const INITIAL_PEEKS := 2
const REVEAL_TIME := 3.5
const GIVE_TIMEOUT := 20.0
const SUIT_NAMES := ["Clubs", "Diamonds", "Hearts", "Spades"]
const RANK_NAMES := ["", "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
## Per-seat rule modifiers (charms, boss cheats).
const DEFAULT_MODS := {
	"hand_size": HAND_SIZE,
	"peeks": INITIAL_PEEKS,
	"turn_limit": 0,        # turns this seat gets per round; 0 = unlimited
	"no_penalty": false,    # wrong matches cost no penalty card
	"red_king": 20,         # value of red kings in this seat's hand
	"score_offset": 0,      # added to this seat's final score
}
## Scoring hooks (midas, hollow, thorn, heartbreak, heart_seal, ...) live in `effects`, and so do
## the event triggers (match_success, card_discarded, card_given); see Triggers.
## Spell names and colors live in the content registry (Content).

var names: Array = []
var active: Array = []           # bool per seat (false once disconnected)
var hands: Array = []            # per seat: Array of card ids or null (fixed slots)
var peeks_left: Array = []       # initial peeks remaining per seat
var mods: Array = []             # per seat: DEFAULT_MODS merged with overrides
var effects: EffectStack = EffectStack.new() # hook effects (scoring) of charms/cheats
var turns_taken: Array = []      # per seat
var extra_turns: Array = []      # per seat, granted mid-round
var bonus: Array = []            # per seat score adjustments from spells
var free_peeks: Array = []       # per seat {"own": n, "other": n} from items
var stuck := {}                  # card id -> true: anchored, can't leave its hand
var cards := {}                  # id -> {rank, suit, spell, owner}; owner = seat the card belongs to (-1 none)
var deck: Array = []             # card ids, draw from back
var discard: Array = []          # card ids, top is back
var phase: Phase = Phase.PEEK
var turn_state: Turn = Turn.AWAIT_DRAW
var current := 0
var held := -1                   # card id held by the current seat
var held_public := false         # true when taken from the discard pile
var match_open := false
var match_owner := -1            # seat that won the pile; only they may keep matching
var swap_pick := -1              # own card chosen for a queen swap
var pending_gives := {}          # matcher seat -> {target, time}
var cambio_caller := -1
var end_reason := ""
var scores: Array = []
var events: Array = []           # {to: seat or -1, type, ...}

var _rng := RandomNumberGenerator.new()
var _used_ids := {}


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
			m.merge(seat_mods[i], true)
		mods.append(m)
		active.append(true)
		hands.append([])
		peeks_left.append(clampi(m.peeks, 0, m.hand_size))
		scores.append(0)
		turns_taken.append(0)
		extra_turns.append(0)
		bonus.append(0)
		free_peeks.append({"own": 0, "other": 0})


static func point_value(rank: int, suit: int) -> int:
	if rank == 11 or rank == 12:
		return 10
	if rank == 13:
		return 20 if suit == 1 or suit == 2 else -1
	return rank


static func card_label(rank: int, suit: int) -> String:
	return "%s of %s" % [RANK_NAMES[rank], SUIT_NAMES[suit]]


func seat_count() -> int:
	return names.size()


static func standard_deck() -> Array:
	var out: Array = []
	for suit in 4:
		for rank in range(1, 14):
			out.append({"rank": rank, "suit": suit, "spell": ""})
	return out


## `custom_deck` is an Array of {rank, suit, spell}; empty means a standard 52-card deck.
## `deck_owner` is the seat the cards belong to (-1: nobody); owner-bound spells only work for it.
## `stacked` skips the shuffle: the first card is dealt first (seat 0's hand, then
## seat 1's, ...), and the rest are drawn in order. Used by the tutorial.
func start(custom_deck: Array = [], stacked: bool = false, deck_owner: int = -1) -> void:
	var fresh: Array = []
	for c in (standard_deck() if custom_deck.is_empty() else custom_deck):
		fresh.append({"rank": int(c.rank), "suit": int(c.suit), "spell": str(c.get("spell", "")), "owner": int(c.get("owner", deck_owner))})
	if stacked:
		fresh.reverse()
	else:
		_shuffle(fresh)
	for c in fresh:
		var id := _new_id()
		cards[id] = c
		deck.append(id)
	for seat in seat_count():
		for i in mods[seat].hand_size:
			if not deck.is_empty():
				hands[seat].append(deck.pop_back())
	phase = Phase.PEEK
	_log("Everyone peeks at their own cards.")
	if _all_peeked():
		_begin_play()


# --- Actions -------------------------------------------------------------

func peek_initial(seat: int, card_id: int) -> String:
	if phase != Phase.PEEK:
		return "Not the peeking phase."
	if peeks_left[seat] <= 0:
		return "You already peeked."
	if not hands[seat].has(card_id):
		return "Pick one of your own cards."
	peeks_left[seat] -= 1
	_reveal(card_id, [seat])
	if _all_peeked():
		_begin_play()
	return ""


func draw_deck(seat: int) -> String:
	var err := _check_turn(seat, Turn.AWAIT_DRAW)
	if err != "":
		return err
	if pending_gives.has(seat):
		return "Give a card first."
	var id := _draw_from_deck()
	if id == -1:
		_end_round("The deck ran out.")
		return ""
	held = id
	held_public = false
	turn_state = Turn.HOLDING_DECK
	_log("%s draws from the deck." % names[seat])
	return ""


func take_discard(seat: int) -> String:
	var err := _check_turn(seat, Turn.AWAIT_DRAW)
	if err != "":
		return err
	if pending_gives.has(seat):
		return "Give a card first."
	if discard.is_empty():
		return "The discard pile is empty."
	if _swappable(seat).is_empty():
		return "You have no card you could swap it with."
	held = discard.pop_back()
	held_public = true
	match_open = false
	match_owner = -1
	turn_state = Turn.HOLDING_DISCARD
	_log("%s takes the %s from the pile." % [names[seat], _label(held)])
	return ""


func discard_held(seat: int) -> String:
	if phase == Phase.PLAY and seat == current and turn_state == Turn.HOLDING_DISCARD:
		return "A card from the pile must be swapped into your hand."
	var err := _check_turn(seat, Turn.HOLDING_DECK)
	if err != "":
		return err
	var id := held
	held = -1
	_put_on_discard(id)
	_log("%s discards the %s." % [names[seat], _label(id)])
	var rank: int = cards[id].rank
	var ctx := {"seat": seat}
	_fire("card_discarded", ctx, id)
	if rank == 7 or ctx.get("peek_own", false):
		turn_state = Turn.PEEK_OWN
		_log("%s may peek at one of their own cards." % names[seat])
	elif rank == 8 and _has_other_cards(seat):
		turn_state = Turn.PEEK_OTHER
		_log("%s may peek at another player's card." % names[seat])
	elif rank == 12 and _has_other_cards(seat):
		turn_state = Turn.SWAP_OWN
		_log("%s may swap one of their cards with another player's." % names[seat])
	else:
		_finish_turn()
	return ""


func swap_held(seat: int, card_id: int) -> String:
	if phase != Phase.PLAY or seat != current:
		return "It's not your turn."
	if turn_state != Turn.HOLDING_DECK and turn_state != Turn.HOLDING_DISCARD:
		return "You aren't holding a card."
	var slot: int = hands[seat].find(card_id)
	if slot == -1:
		return "Pick one of your own cards."
	if stuck.has(card_id):
		return "That card is anchored. It can't leave your hand."
	hands[seat][slot] = held
	held = -1
	_put_on_discard(card_id)
	_log("%s swaps a card and discards the %s." % [names[seat], _label(card_id)])
	_finish_turn()
	return ""


func ability_peek(seat: int, card_id: int) -> String:
	if phase != Phase.PLAY or seat != current:
		return "It's not your turn."
	var owner := find_owner(card_id)
	if turn_state == Turn.PEEK_OWN:
		if owner != seat:
			return "Peek at one of your own cards."
	elif turn_state == Turn.PEEK_OTHER:
		if owner == -1 or owner == seat:
			return "Peek at another player's card."
	else:
		return "No peek available."
	_reveal(card_id, [seat])
	if owner != seat:
		events.append({"to": -1, "type": "spied", "seat": seat, "card": card_id})
	var ctx := {"seat": seat, "holder": owner}
	_fire("peek", ctx)
	_log_lines(ctx)
	_finish_turn()
	return ""


func skip_ability(seat: int) -> String:
	if phase != Phase.PLAY or seat != current:
		return "It's not your turn."
	if not turn_state in [Turn.PEEK_OWN, Turn.PEEK_OTHER, Turn.SWAP_OWN, Turn.SWAP_OTHER]:
		return "Nothing to skip."
	_finish_turn()
	return ""


## Queen: blind swap. First pick one of your cards, then another player's card.
func ability_swap(seat: int, card_id: int) -> String:
	if phase != Phase.PLAY or seat != current:
		return "It's not your turn."
	var owner := find_owner(card_id)
	if turn_state == Turn.SWAP_OWN:
		if owner != seat:
			return "Pick one of your own cards first."
		if stuck.has(card_id):
			return "That card is anchored. It can't leave your hand."
		swap_pick = card_id
		turn_state = Turn.SWAP_OTHER
		return ""
	if turn_state != Turn.SWAP_OTHER:
		return "No swap available."
	if owner == -1 or owner == seat:
		return "Pick another player's card."
	var err := _exchange(seat, swap_pick, card_id)
	if err != "":
		return err
	events.append({"to": -1, "type": "queen_swap", "seat": seat, "victim": owner})
	_log("%s swaps a card with %s." % [names[seat], names[owner]])
	_finish_turn()
	return ""


## Any player may try to match the top of the discard pile with any hand card.
## The first success claims the pile: until a new card is discarded, only that
## seat may keep matching (the top keeps the same rank).
func attempt_match(seat: int, card_id: int) -> String:
	if phase != Phase.PLAY:
		return "You can't match right now."
	if not active[seat]:
		return "You left the game."
	if seat == current and turn_state != Turn.AWAIT_DRAW:
		return "Finish your move first."
	if pending_gives.has(seat):
		return "Give a card first."
	if not match_open or discard.is_empty() or (match_owner != -1 and match_owner != seat):
		return "Too late, the pile is locked until the next discard."
	var owner := find_owner(card_id)
	if owner == -1:
		return "That card isn't in a hand."
	if stuck.has(card_id):
		return "That card is anchored. It can't be matched."
	var top: int = discard.back()
	if cards[card_id].rank == cards[top].rank:
		match_owner = seat
		hands[owner][hands[owner].find(card_id)] = null
		discard.append(card_id)
		events.append({"to": -1, "type": "match", "ok": true, "seat": seat, "card": card_id})
		var ctx := {"seat": seat, "holder": owner}
		_fire("match_success", ctx, card_id)
		if owner == seat:
			_log("%s matches the %s!" % [names[seat], _label(card_id)])
		elif ctx.get("waive_give", false):
			_log("%s matches %s's %s and owes nothing." % [names[seat], names[owner], _label(card_id)])
		else:
			_log("%s matches %s's %s and must give a card." % [names[seat], names[owner], _label(card_id)])
			if _givable(seat).is_empty():
				_log("%s has nothing left to give." % names[seat])
			else:
				pending_gives[seat] = {"target": owner, "time": 0.0}
		_log_lines(ctx)
		_check_empty_hands()
	else:
		_reveal(card_id, [])
		events.append({"to": -1, "type": "match", "ok": false, "seat": seat, "card": card_id})
		if mods[seat].no_penalty:
			_log("%s misses the match but gets away with it." % names[seat])
			return ""
		var penalty := _draw_from_deck()
		if penalty == -1:
			_log("%s misses the match. No penalty card left." % names[seat])
		else:
			_add_to_hand(seat, penalty)
			_log("%s misses the match and takes a penalty card." % names[seat])
	return ""


func give_card(seat: int, card_id: int) -> String:
	if not pending_gives.has(seat):
		return "You don't owe a card."
	if not hands[seat].has(card_id):
		return "Give one of your own cards."
	if stuck.has(card_id):
		return "That card is anchored. Give another one."
	var target: int = pending_gives[seat].target
	pending_gives.erase(seat)
	hands[seat][hands[seat].find(card_id)] = null
	_add_to_hand(target, card_id)
	_log("%s gives a card to %s." % [names[seat], names[target]])
	var ctx := {"seat": seat, "target": target, "holder": target}
	_fire("card_given", ctx, card_id)
	_log_lines(ctx)
	_check_empty_hands()
	return ""


func call_cambio(seat: int) -> String:
	var err := _check_turn(seat, Turn.AWAIT_DRAW)
	if err != "":
		return err
	if cambio_caller != -1:
		return "Cambio was already called."
	if pending_gives.has(seat):
		return "Give a card first."
	cambio_caller = seat
	events.append({"to": -1, "type": "cambio", "seat": seat})
	_log("%s calls CAMBIO! Everyone else gets one last turn." % names[seat])
	_finish_turn()
	return ""


func remove_seat(seat: int) -> void:
	if not active[seat]:
		return
	active[seat] = false
	pending_gives.erase(seat)
	for m in pending_gives.keys():
		if pending_gives[m].target == seat:
			pending_gives.erase(m)
	_log("%s left the table." % names[seat])
	if phase == Phase.ENDED:
		return
	if active_count() < 2:
		_end_round("Not enough players left.")
		return
	if phase == Phase.PEEK:
		peeks_left[seat] = 0
		if _all_peeked():
			_begin_play()
		return
	if seat == cambio_caller:
		cambio_caller = -1
	if seat == current:
		if held != -1:
			_put_on_discard(held)
			held = -1
		_finish_turn()


func tick(delta: float) -> void:
	if phase != Phase.PLAY:
		return
	for m in pending_gives.keys():
		pending_gives[m].time += delta
		if pending_gives[m].time >= GIVE_TIMEOUT:
			var own := _givable(m)
			give_card(m, own[_rng.randi_range(0, own.size() - 1)])
			if phase == Phase.ENDED:
				return


## Routes a named client action to the matching rule. Returns "" or an error.
func apply(seat: int, action: String, card_id: int = -1) -> String:
	match action:
		"peek_initial": return peek_initial(seat, card_id)
		"draw": return draw_deck(seat)
		"take_discard": return take_discard(seat)
		"discard": return discard_held(seat)
		"swap": return swap_held(seat, card_id)
		"ability_peek": return ability_peek(seat, card_id)
		"skip": return skip_ability(seat)
		"ability_swap": return ability_swap(seat, card_id)
		"match": return attempt_match(seat, card_id)
		"give": return give_card(seat, card_id)
		"cambio": return call_cambio(seat)
		"free_peek": return free_peek(seat, card_id)
	return "Unknown action."


# --- Singleplayer extras (items, cheats) -----------------------------------

## Grants a peek usable at any time during the round. `kind` is "own" or "other".
func grant_peek(seat: int, kind: String) -> void:
	free_peeks[seat][kind] += 1


func free_peek(seat: int, card_id: int) -> String:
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
	if owner != seat:
		events.append({"to": -1, "type": "spied", "seat": seat, "card": card_id})
	return ""


func add_turns(seat: int, amount: int) -> void:
	if turn_limit(seat) > 0:
		extra_turns[seat] += amount
		_log("%s gains %d extra turns." % [names[seat], amount])


## Boss cheat: silently trades one of `seat`'s cards with someone else's card.
func cheat_swap(seat: int, own_id: int, other_id: int) -> String:
	if phase != Phase.PLAY:
		return "Not now."
	var victim := find_owner(other_id)
	var err := _exchange(seat, own_id, other_id)
	if err != "":
		return err
	events.append({"to": -1, "type": "cheat_swap", "seat": seat, "victim": victim})
	_log("%s pulls a fast one and swaps a card with %s!" % [names[seat], names[victim]])
	return ""


## Trades `own_id` (in `seat`'s hand) with `other_id` (in another hand), keeping slots.
func _exchange(seat: int, own_id: int, other_id: int) -> String:
	var victim := find_owner(other_id)
	if find_owner(own_id) != seat or victim == -1 or victim == seat:
		return "Bad swap."
	if stuck.has(own_id) or stuck.has(other_id):
		return "Anchored cards can't move."
	hands[seat][hands[seat].find(own_id)] = other_id
	hands[victim][hands[victim].find(other_id)] = own_id
	return ""


func reveal_card(card_id: int, seat: int) -> void:
	_reveal(card_id, [seat])


func turn_limit(seat: int) -> int:
	var base: int = mods[seat].turn_limit
	return 0 if base <= 0 else base + extra_turns[seat]


## -1 when the seat has unlimited turns.
func turns_left(seat: int) -> int:
	var limit := turn_limit(seat)
	return -1 if limit <= 0 else maxi(0, limit - turns_taken[seat])


# --- Queries --------------------------------------------------------------

func find_owner(card_id: int) -> int:
	for s in seat_count():
		if hands[s].has(card_id):
			return s
	return -1


func active_count() -> int:
	return active.count(true)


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


## Value of a face (rank/suit/spell) in `holder`'s hand; also used by the AI for remembered cards.
## `owner` is the seat the card belongs to (-1: nobody).
func score_card(rank: int, suit: int, spell: String, holder: int, owner: int = -1) -> int:
	var v := point_value(rank, suit)
	if rank == 13 and v == 20:
		v = mods[holder].red_king
	var ctx := {"rank": rank, "suit": suit, "holder": holder, "card_owner": owner}
	return ScoreRules.apply_card(v, ctx, ScoreRules.card_hooks(effects, holder, spell))


func winners() -> Array:
	var best := 1 << 30
	for s in seat_count():
		if active[s]:
			best = min(best, scores[s])
	var result: Array = []
	for s in seat_count():
		if active[s] and scores[s] == best:
			result.append(s)
	return result


## Everything `seat` is allowed to know right now. Hidden hand cards are ids only.
func view_for(seat: int) -> Dictionary:
	var faces := {}
	for id in discard:
		faces[id] = _face(id)
	if held != -1 and (held_public or seat == current):
		faces[held] = _face(held)
	if phase == Phase.ENDED:
		for s in seat_count():
			for id in _cards_of(s):
				faces[id] = _face(id)
	var seats: Array = []
	for s in seat_count():
		seats.append({
			"name": names[s],
			"active": active[s],
			"hand": hands[s].duplicate(),
			"peeks_left": peeks_left[s],
			"turns_left": turns_left(s),
			"score": scores[s] if phase == Phase.ENDED else null,
		})
	var give_target := -1
	if pending_gives.has(seat):
		give_target = pending_gives[seat].target
	return {
		"phase": phase,
		"me": seat,
		"seats": seats,
		"current": current,
		"turn_state": turn_state,
		"deck_count": deck.size(),
		"discard": discard.slice(max(0, discard.size() - 10)),
		"discard_count": discard.size(),
		"held": held,
		"faces": faces,
		"match_open": match_open,
		"match_owner": match_owner,
		"swap_pick": swap_pick,
		"give_target": give_target,
		"givers": pending_gives.keys(),
		"cambio_caller": cambio_caller,
		"free_peeks": free_peeks[seat].duplicate(),
		"stuck": stuck.keys(),
		"end_reason": end_reason,
		"winners": winners() if phase == Phase.ENDED else [],
	}


func take_events() -> Array:
	var out := events
	events = []
	return out


# --- Internals ------------------------------------------------------------

func _check_turn(seat: int, needed: Turn) -> String:
	if phase != Phase.PLAY:
		return "The round isn't running."
	if seat != current:
		return "It's not your turn."
	if turn_state != needed:
		return "You can't do that now."
	return ""


func _begin_play() -> void:
	phase = Phase.PLAY
	current = _first_active_from(0)
	turn_state = Turn.AWAIT_DRAW
	_log("%s starts." % names[current])


func _has_turns(seat: int) -> bool:
	return turns_left(seat) != 0


func _finish_turn() -> void:
	if phase == Phase.ENDED:
		return
	turns_taken[current] += 1
	turn_state = Turn.AWAIT_DRAW
	held = -1
	swap_pick = -1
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


func _first_active_from(start_seat: int) -> int:
	for i in seat_count():
		var s := (start_seat + i) % seat_count()
		if active[s]:
			return s
	return 0


func _all_peeked() -> bool:
	for s in seat_count():
		if active[s] and peeks_left[s] > 0:
			return false
	return true


func _check_empty_hands() -> void:
	for s in seat_count():
		if active[s] and _cards_of(s).is_empty() and not _is_give_target(s):
			_end_round("%s has no cards left." % names[s])
			return


func _is_give_target(seat: int) -> bool:
	for m in pending_gives:
		if pending_gives[m].target == seat:
			return true
	return false


func _end_round(reason: String) -> void:
	if phase == Phase.ENDED:
		return
	for m in pending_gives.keys():
		var own := _givable(m)
		if not own.is_empty():
			hands[m][hands[m].find(own[0])] = null
			_add_to_hand(pending_gives[m].target, own[0])
	pending_gives.clear()
	if held != -1:
		discard.append(held)
		held = -1
	phase = Phase.ENDED
	match_open = false
	end_reason = reason
	for s in seat_count():
		scores[s] = hand_score(s)
	var won_names: Array = []
	for s in winners():
		won_names.append(names[s])
	events.append({"to": -1, "type": "round_over"})
	_log("Round over. %s Lowest score: %s" % [reason, ", ".join(won_names)])


func _put_on_discard(id: int) -> void:
	discard.append(id)
	match_open = true
	match_owner = -1


func _draw_from_deck() -> int:
	if deck.is_empty():
		_reshuffle()
	if deck.is_empty():
		return -1
	return deck.pop_back()


func _reshuffle() -> void:
	if discard.size() <= 1:
		return
	var top: int = discard.pop_back()
	var pile: Array = []
	for id in discard:
		pile.append(cards[id])
		cards.erase(id)
	discard = [top]
	_shuffle(pile)
	for c in pile:
		var id := _new_id()
		cards[id] = c
		deck.append(id)
	_log("The discard pile is shuffled back into the deck.")
	events.append({"to": -1, "type": "reshuffle"})


func _add_to_hand(seat: int, id: int) -> void:
	var slot: int = hands[seat].find(null)
	if slot == -1:
		hands[seat].append(id)
	else:
		hands[seat][slot] = id


func _cards_of(seat: int) -> Array:
	var out: Array = []
	for id in hands[seat]:
		if id != null:
			out.append(id)
	return out


## Cards that may leave the seat's hand (not anchored).
func _givable(seat: int) -> Array:
	return _cards_of(seat).filter(func(id): return not stuck.has(id))


func _swappable(seat: int) -> Array:
	return _givable(seat)


func _has_other_cards(seat: int) -> bool:
	for s in seat_count():
		if s != seat and active[s] and not _cards_of(s).is_empty():
			return true
	return false


## Empty `to_seats` reveals to everyone.
func _reveal(id: int, to_seats: Array) -> void:
	var ev := {"type": "reveal", "card": id, "rank": cards[id].rank, "suit": cards[id].suit, "spell": _spell(id), "duration": REVEAL_TIME}
	if to_seats.is_empty():
		ev["to"] = -1
		events.append(ev)
	else:
		for s in to_seats:
			var copy := ev.duplicate()
			copy["to"] = s
			events.append(copy)


func _face(id: int) -> Array:
	return [cards[id].rank, cards[id].suit, _spell(id)]


func _spell(id: int) -> String:
	return cards[id].get("spell", "")


## Hands every existing card to `seat` (for decks built outside start()).
func set_card_owner(seat: int) -> void:
	for id in cards:
		cards[id]["owner"] = seat


## Whether discarding card `id` after a draw gives `seat` a peek at an own card via a trigger
## (rank 7 is a rule of its own). Used by the AI.
func discard_grants_peek(seat: int, id: int) -> bool:
	var ctx := {"seat": seat, "card": id, "card_owner": cards[id].get("owner", -1)}
	for entry: Dictionary in Triggers.matching("card_discarded", ctx, effects, _spell(id)):
		if entry.effect.get("do") == "peek_own":
			return true
	return false


# --- Triggers ---------------------------------------------------------------

## Fires event `on`. Rule actions (add_score, waive_give, peek_own, stick) are handled here;
## actions for the run (gold, ...) go out as "effect" events. Log lines of effects are
## collected in ctx.lines; the caller writes them with _log_lines().
func _fire(on: String, ctx: Dictionary, card_id: int = -1) -> void:
	var spell := ""
	if card_id != -1:
		spell = _spell(card_id)
		ctx["card"] = card_id
		ctx["card_owner"] = cards[card_id].get("owner", -1)
	ctx["lines"] = []
	Triggers.fire(on, ctx, effects, _act, spell)


func _act(entry: Dictionary, ctx: Dictionary) -> void:
	var e: Dictionary = entry.effect
	match e.do:
		"add_score":
			bonus[ctx.seat] += int(e.value)
		"waive_give":
			ctx["waive_give"] = true
		"peek_own":
			ctx["peek_own"] = true
		"stick":
			stuck[ctx.card] = true
			events.append({"to": -1, "type": "anchored", "seat": ctx.target, "card": ctx.card})
		_:
			events.append({"to": -1, "type": "effect", "do": e.do, "value": e.get("value", 0), "seat": ctx.seat,
				"source": entry.source, "owner": entry.owner, "text": e.get("text", ""), "label": e.get("label", "")})
			return
	if e.has("text"):
		ctx.lines.append(e.text.replace("{actor}", names[ctx.seat]).replace("{target}", names[ctx.get("target", ctx.seat)]))


func _log_lines(ctx: Dictionary) -> void:
	for line: String in ctx.get("lines", []):
		_log(line)


func _label(id: int) -> String:
	return card_label(cards[id].rank, cards[id].suit)


func _log(text: String) -> void:
	events.append({"to": -1, "type": "log", "text": text})


func _new_id() -> int:
	var id := _rng.randi_range(1000, 999999)
	while _used_ids.has(id):
		id = _rng.randi_range(1000, 999999)
	_used_ids[id] = true
	return id


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
