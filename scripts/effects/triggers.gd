class_name Triggers
extends RefCounted
## Interprets event triggers: effects that react to something happening in a game or run.
##
## A trigger effect is a Dictionary:
##   {"on": "match_success", "who": "owner", "if": "card_foreign", "do": "gain_gold", "value": 1}
## "on"      event name; fired by CambioGame (match_success, card_discarded, card_given)
##           or by the Run (game_start, game_end, life_lost, gold_gained, use, purchase).
##           "use" (consumable items) and "purchase" (instants) only fire for the item itself;
##           for "use" an "if" that fails aborts the use with the effect's "fail" message.
## "who"     "owner" (default): the acting seat is the source's owner; "enemy": it is not; "any".
##           The owner of a charm/cheat is its stack owner, of a spell the card's owner.
## "if"      optional condition: card_foreign, has_opponents, has_turn_limit.
## "do"      action name, interpreted by whoever fires the event; other keys ("value", "text",
##           "label", ...) are the action's parameters. "priority" orders the effects (default 0).
##
## Event ctx: {seat: acting seat, card?: card id, card_owner?, holder?, opponents?, depth?}.
## Effects come from the EffectStack (charms, cheats) and from the spell of ctx.card.
## Actions may fire further events with child(); the chain depth is capped.

const MAX_DEPTH := 8


## Effects of event `on` that fire for `ctx`: [{effect, owner, source}] in resolution order
## (ascending priority, stack sources before the card's spell on ties).
static func matching(on: String, ctx: Dictionary, stack: EffectStack, spell: String = "") -> Array:
	var entries: Array = stack.triggers(on) if stack != null else []
	if spell != "" and Content.has_id(spell):
		var owner: int = ctx.get("card_owner", -1)
		for e: Dictionary in Content.def(spell).get("effects", []):
			if e.get("on") == on and not e.has("stat"):
				entries.append({"effect": e, "owner": owner, "source": spell, "priority": int(e.get("priority", 0)), "order": (1 << 30) + entries.size()})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.order < b.order if a.priority == b.priority else a.priority < b.priority)
	return entries.filter(func(en: Dictionary) -> bool: return _fires(en, ctx))


## Runs `act(entry, ctx)` for every effect of event `on` that fires. `act` may call fire()
## again with child() to chain events.
static func fire(on: String, ctx: Dictionary, stack: EffectStack, act: Callable, spell: String = "") -> void:
	if int(ctx.get("depth", 0)) > MAX_DEPTH:
		push_error("Triggers: chain of '%s' is too deep, stopped" % on)
		return
	for entry: Dictionary in matching(on, ctx, stack, spell):
		act.call(entry, ctx)


## Context for an event caused by an action of the current one.
static func child(ctx: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var c := ctx.duplicate()
	c.merge(extra, true)
	c["depth"] = int(ctx.get("depth", 0)) + 1
	return c


static func _fires(entry: Dictionary, ctx: Dictionary) -> bool:
	var e: Dictionary = entry.effect
	var seat: int = ctx.get("seat", -1)
	match e.get("who", "owner"):
		"owner":
			if entry.owner == -1 or seat != entry.owner:
				return false
		"enemy":
			if entry.owner == -1 or seat == entry.owner:
				return false
		"any":
			pass
		_:
			push_error("Triggers: unknown who '%s'" % e.who)
			return false
	return holds(e.get("if", ""), ctx)


## Whether condition `cond` ("" = always) holds for `ctx`.
static func holds(cond: String, ctx: Dictionary) -> bool:
	match cond:
		"":
			return true
		"card_foreign":
			return ctx.get("holder", ctx.get("seat", -1)) != ctx.get("seat", -1)
		"has_opponents":
			return int(ctx.get("opponents", 0)) > 0
		"has_turn_limit":
			return int(ctx.get("turn_limit", 0)) > 0
	push_error("Triggers: unknown condition '%s'" % cond)
	return false
