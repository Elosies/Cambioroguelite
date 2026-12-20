class_name ScoreRules
extends RefCounted
## Interprets the scoring hooks ("score_card", "score_hand") of an EffectStack.
##
## score_card ctx: {rank, suit, holder, card_owner}; actions set_value / mul_value / add_value.
## score_hand ctx: {suits: Array of suits in hand, holder}; action set_score.
## Conditions ("if"): holder_is_enemy, card_is_king, card_not_suit (+"suit"),
## hand_all_suit (+"suit", hand must not be empty). No "if" = always.

const ON_CARD := "score_card"
const ON_HAND := "score_hand"

## Valid names, the single source of truth for ContentValidator and the docs.
const CARD_ACTIONS := ["set_value", "mul_value", "add_value"]
const HAND_ACTIONS := ["set_score"]
const CARD_CONDITIONS := ["holder_is_enemy", "card_is_king", "card_not_suit"]
const HAND_CONDITIONS := ["hand_all_suit"]
## Conditions that read the effect's "suit".
const SUIT_CONDITIONS := ["card_not_suit", "hand_all_suit"]
## Keys allowed in a hook effect ("target" like stat effects, no "who").
const KEYS := ["on", "if", "do", "value", "priority", "target", "suit"]


## Hooks for one card: the holder's stack hooks plus the effects of the card's own spell.
static func card_hooks(stack: EffectStack, holder: int, spell: String) -> Array:
	var stacked: Array = stack.hooks(ON_CARD, holder) if stack != null else []
	if spell == "" or not Content.has_id(spell):
		return stacked
	var own: Array = Content.def(spell).get("effects", []).filter(func(e: Dictionary) -> bool: return e.get("on") == ON_CARD)
	if own.is_empty():
		return stacked
	var keyed: Array = []
	for e: Dictionary in stacked + own:
		keyed.append([int(e.get("priority", 0)), keyed.size(), e])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	return keyed.map(func(k: Array) -> Dictionary: return k[2])


static func apply_card(value: int, ctx: Dictionary, hooks: Array) -> int:
	for e: Dictionary in hooks:
		if not _holds(e, ctx):
			continue
		match e.get("do", ""):
			"set_value":
				value = int(e.value)
			"mul_value":
				value *= int(e.value)
			"add_value":
				value += int(e.value)
	return value


## Returns `score` unless a score_hand hook replaces it.
static func apply_hand(score: int, ctx: Dictionary, hooks: Array) -> int:
	for e: Dictionary in hooks:
		if _holds(e, ctx) and e.get("do", "") == "set_score":
			score = int(e.value)
	return score


static func _holds(e: Dictionary, ctx: Dictionary) -> bool:
	match e.get("if", ""):
		"":
			return true
		"holder_is_enemy":
			return ctx.card_owner != -1 and ctx.holder != ctx.card_owner
		"card_is_king":
			return ctx.rank == 13
		"card_not_suit":
			return ctx.suit != int(e.suit)
		"hand_all_suit":
			return not ctx.suits.is_empty() and ctx.suits.all(func(s: int) -> bool: return s == int(e.suit))
	push_error("ScoreRules: unknown condition '%s'" % e.get("if"))
	return false
