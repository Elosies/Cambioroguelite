class_name ContentValidator
extends RefCounted
## Checks content definitions for typos and misuse. The lists of valid names live next to the
## code that interprets them (EffectStack, Triggers, ScoreRules, Content, RunData); this only reads them.
## Used by tests/test_content.gd. Every function returns a list of messages ("" prefix = content id).

const TYPES := ["charm", "item", "instant", "spell", "cheat", "stage_mod", "boss"]
## Events a spell's effects can react to (they need a card in the event).
const SPELL_EVENTS := ["match_success", "card_discarded", "card_given", "game_end", ScoreRules.ON_CARD]
const _PLACEHOLDER := "\\{(\\w+)\\}"


static func validate_all() -> Array:
	var errors: Array = []
	for type: String in TYPES:
		if Content.ids(type).is_empty():
			errors.append("no content of type '%s'" % type)
		for id: String in Content.ids(type):
			errors.append_array(validate_def(id, Content.def(id)))
	return errors


static func validate_def(id: String, d: Dictionary) -> Array:
	var errors: Array = []
	var type: String = d.get("type", "")
	var where := "%s (%s)" % [id, type]
	if not TYPES.has(type):
		return ["%s: unknown type '%s' (valid: %s)" % [id, type, ", ".join(TYPES)]]
	for key: String in d:
		if not Content.FIELDS.has(key):
			errors.append("%s: unknown field '%s' (valid: %s)" % [where, key, ", ".join(Content.FIELDS)])
	if not (d.get("name") is String) or d.name == "":
		errors.append("%s: needs a non-empty 'name'" % where)
	if type != "boss" and (not (d.get("desc") is String) or d.desc == ""):
		errors.append("%s: needs a non-empty 'desc'" % where)
	for tag in d.get("tags", []):
		if not Content.TAGS.has(tag):
			errors.append("%s: unknown tag '%s' (valid: %s)" % [where, tag, ", ".join(Content.TAGS)])
	if type in ["charm", "item", "instant", "spell"]:
		if not RunData.RARITY_COLORS.has(d.get("rarity", "")):
			errors.append("%s: unknown rarity '%s' (valid: %s)" % [where, d.get("rarity", ""), ", ".join(RunData.RARITY_COLORS.keys())])
		if not (d.get("price") is int) or d.price <= 0:
			errors.append("%s: needs a positive integer 'price'" % where)
	if type == "spell" and not (d.get("color") is Color):
		errors.append("%s: needs a 'color' (Color)" % where)
	if type == "boss":
		errors.append_array(_check_boss(where, d))
		return errors
	var effects = d.get("effects")
	if not (effects is Array) or effects.is_empty():
		errors.append("%s: needs a non-empty 'effects' array" % where)
		return errors
	for i in effects.size():
		if not (effects[i] is Dictionary):
			errors.append("%s: effect #%d is not a Dictionary" % [where, i])
			continue
		errors.append_array(check_effect("%s effect #%d" % [where, i], type, effects[i]))
	return errors


static func _check_boss(where: String, d: Dictionary) -> Array:
	var errors: Array = []
	var cheats: Array = d.get("cheats", [d.cheat] if d.has("cheat") else [])
	if cheats.is_empty():
		errors.append("%s: needs 'cheat' or 'cheats'" % where)
	for c in cheats:
		if not Content.has_id(c) or Content.def(c).type != "cheat":
			errors.append("%s: cheat '%s' is not a defined cheat" % [where, c])
	return errors


## Checks one effect of a content of type `type`. `where` prefixes the messages.
static func check_effect(where: String, type: String, e: Dictionary) -> Array:
	var errors: Array = []
	if e.has("stat") and e.has("on"):
		return ["%s: has both 'stat' and 'on' (a stat effect or a trigger/hook, not both)" % where]
	if e.has("stat"):
		return _check_stat(where, type, e)
	if not e.has("on"):
		return ["%s: needs 'stat' (stat effect) or 'on' (trigger/hook): %s" % [where, str(e)]]
	var on: String = e.on
	if on == ScoreRules.ON_CARD or on == ScoreRules.ON_HAND:
		errors.append_array(_check_hook(where, type, e))
	elif Triggers.ENGINE_EVENTS.has(on) or Triggers.RUN_EVENTS.has(on):
		errors.append_array(_check_trigger(where, type, e))
	else:
		errors.append("%s: unknown event '%s' (valid: %s)" % [where, on, ", ".join(_all_events())])
	return errors


static func _all_events() -> Array:
	return Triggers.ENGINE_EVENTS + Triggers.RUN_EVENTS + [ScoreRules.ON_CARD, ScoreRules.ON_HAND]


static func _check_stat(where: String, type: String, e: Dictionary) -> Array:
	var errors: Array = _unknown_keys(where, e, EffectStack.STAT_KEYS)
	var stat: String = e.stat
	if not EffectStack.stat_names().has(stat):
		errors.append("%s: unknown stat '%s' (valid: %s)" % [where, stat, ", ".join(EffectStack.stat_names())])
	if not EffectStack.OPS.has(e.get("op", "")):
		errors.append("%s: unknown op '%s' (valid: %s)" % [where, e.get("op", ""), ", ".join(EffectStack.OPS)])
	if not e.has("value"):
		errors.append("%s: stat effect needs 'value'" % where)
	elif EffectStack.FLAG_STATS.has(stat):
		if e.get("op") != EffectStack.OP_SET or not (e.value is bool):
			errors.append("%s: '%s' is a flag, use op 'set' with true/false" % [where, stat])
	elif not (e.value is int or e.value is float):
		errors.append("%s: value of '%s' must be a number" % [where, stat])
	errors.append_array(_check_target(where, type, e))
	errors.append_array(_check_per_and_if(where, e, true))
	for key in ["priority", "min", "max"]:
		if e.has(key) and not (e[key] is int or e[key] is float):
			errors.append("%s: '%s' must be a number" % [where, key])
	if type in ["spell", "item", "instant"]:
		errors.append("%s: %ss can't carry stat effects (only triggers and hooks)" % [where, type])
	return errors


static func _check_hook(where: String, type: String, e: Dictionary) -> Array:
	var errors: Array = _unknown_keys(where, e, ScoreRules.KEYS)
	var is_card: bool = e.on == ScoreRules.ON_CARD
	var actions: Array = ScoreRules.CARD_ACTIONS if is_card else ScoreRules.HAND_ACTIONS
	var conds: Array = ScoreRules.CARD_CONDITIONS if is_card else ScoreRules.HAND_CONDITIONS
	if not actions.has(e.get("do", "")):
		errors.append("%s: unknown action '%s' for %s (valid: %s)" % [where, e.get("do", ""), e.on, ", ".join(actions)])
	if not (e.get("value") is int or e.get("value") is float):
		errors.append("%s: hook needs a numeric 'value'" % where)
	var cond: String = e.get("if", "")
	if cond != "":
		if not conds.has(cond):
			errors.append("%s: unknown condition '%s' for %s (valid: %s)" % [where, cond, e.on, ", ".join(conds)])
		elif ScoreRules.SUIT_CONDITIONS.has(cond) and not (e.get("suit") is int):
			errors.append("%s: condition '%s' needs an integer 'suit'" % [where, cond])
	errors.append_array(_check_target(where, type, e))
	if type == "item" or type == "instant":
		errors.append("%s: %ss can't carry scoring hooks" % [where, type])
	if type == "spell" and not is_card:
		errors.append("%s: spells only support score_card hooks" % where)
	return errors


static func _check_trigger(where: String, type: String, e: Dictionary) -> Array:
	var errors: Array = _unknown_keys(where, e, Triggers.KEYS)
	var on: String = e.on
	var is_engine: bool = Triggers.ENGINE_EVENTS.has(on)
	var actions: Array = Triggers.RUN_ACTIONS + Triggers.ENGINE_ACTIONS if is_engine else Triggers.RUN_ACTIONS
	var action: String = e.get("do", "")
	if not actions.has(action):
		errors.append("%s: unknown action '%s' for event '%s' (valid: %s)" % [where, action, on, ", ".join(actions)])
	for key: String in Triggers.ACTION_REQUIRES.get(action, []):
		if not e.has(key):
			errors.append("%s: action '%s' needs '%s'" % [where, action, key])
	if action == "grant_peek" and not Triggers.PEEK_MODES.has(e.get("mode", "")):
		errors.append("%s: grant_peek 'mode' must be one of %s" % [where, ", ".join(Triggers.PEEK_MODES)])
	if not Triggers.WHO.has(e.get("who", "owner")):
		errors.append("%s: unknown who '%s' (valid: %s)" % [where, e.who, ", ".join(Triggers.WHO)])
	var cond: String = e.get("if", "")
	if cond != "" and not Triggers.CONDITIONS.has(cond) and not EffectStack.is_count_condition(cond):
		errors.append("%s: unknown condition '%s' (valid: %s or tag_count(<tag>) >= N)" % [where, cond, ", ".join(Triggers.CONDITIONS)])
	errors.append_array(_check_per_and_if(where, e, false))
	if e.has("per") and action != "gain_gold":
		errors.append("%s: 'per' is only read by gain_gold triggers" % where)
	if e.has("priority") and not (e.priority is int or e.priority is float):
		errors.append("%s: 'priority' must be a number" % where)
	if e.has("text"):
		for m in RegEx.create_from_string(_PLACEHOLDER).search_all(str(e.text)):
			if not Triggers.TEXT_PLACEHOLDERS.has(m.get_string(1)):
				errors.append("%s: unknown placeholder {%s} in text (valid: %s)" % [where, m.get_string(1), ", ".join(Triggers.TEXT_PLACEHOLDERS)])
	# Which event may appear in which kind of content.
	if type == "item" and on != "use":
		errors.append("%s: items only react to 'use'" % where)
	elif type == "instant" and on != "purchase":
		errors.append("%s: instants only react to 'purchase'" % where)
	elif type in ["charm", "cheat", "spell", "stage_mod"] and (on == "use" or on == "purchase"):
		errors.append("%s: '%s' is only for items/instants" % [where, on])
	elif type == "spell" and not SPELL_EVENTS.has(on):
		errors.append("%s: spells need a card in the event; valid: %s" % [where, ", ".join(SPELL_EVENTS)])
	elif type == "stage_mod":
		errors.append("%s: stage mods can't carry triggers (only stat effects and hooks)" % where)
	return errors


static func _check_target(where: String, type: String, e: Dictionary) -> Array:
	var errors: Array = []
	if e.has("target") and not EffectStack.TARGETS.has(e.target):
		errors.append("%s: unknown target '%s' (valid: %s)" % [where, e.target, ", ".join(EffectStack.TARGETS)])
	if type == "stage_mod" and e.get("target") != EffectStack.TARGET_ALL:
		errors.append("%s: stage mods must use \"target\": \"all\"" % where)
	return errors


## Checks "per" ("tag:<tag>") and the count condition in "if" of stat effects.
static func _check_per_and_if(where: String, e: Dictionary, is_stat: bool) -> Array:
	var errors: Array = []
	if e.has("per"):
		var per: String = e.per
		if not per.begins_with("tag:"):
			errors.append("%s: unknown per '%s' (use \"tag:<tag>\")" % [where, per])
		elif not Content.TAGS.has(per.substr(4)):
			errors.append("%s: per refers to unknown tag '%s'" % [where, per.substr(4)])
	var cond: String = e.get("if", "")
	if EffectStack.is_count_condition(cond) or (is_stat and cond != ""):
		var m := RegEx.create_from_string("^" + EffectStack._COUNT_COND + "$").search(cond)
		if m == null:
			errors.append("%s: malformed condition '%s' (use tag_count(<tag>) >= N, ops: >= <= == != > <)" % [where, cond])
		elif not Content.TAGS.has(m.get_string(1)):
			errors.append("%s: condition refers to unknown tag '%s'" % [where, m.get_string(1)])
	return errors


static func _unknown_keys(where: String, e: Dictionary, allowed: Array) -> Array:
	var errors: Array = []
	for key: String in e:
		if not allowed.has(key):
			errors.append("%s: unknown key '%s' (valid: %s)" % [where, key, ", ".join(allowed)])
	return errors
