extends SceneTree
## Balance helper: pass rates of each phase per stage with an AI autopilot.
##   godot --headless --path . --script res://tests/calibrate_run.gd [-- --trials=40 --skill=0.75]
##
## On/off comparison of content (simulation with and without it, same seeds):
##   ... -- --compare=hourglass,midas      ids
##   ... -- --compare=charm                every content of a type (charm, spell, cheat, stage_mod)
##   ... -- --compare=all                  everything that can be simulated
## Defaults to stage 4 (override with --stages=2,6). The player owns charms (slot), spells sit on every
## 4th deck card, cheats go on the boss (boss phase only), stage mods replace the stage effect.
## Items and instants need a player decision (use / purchase) and are not simulated.
## Lower "solo avg" is better (it is the player's score in the solo qualifier).

const RUN_SCRIPT := preload("res://scripts/run/run.gd")
const COMPARE_TYPES := ["charm", "spell", "cheat", "stage_mod"]

var _run


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var trials := int(args.get("trials", "40"))
	var skill := float(args.get("skill", "0.75"))
	_run = RUN_SCRIPT.new()
	_run.headless = true
	root.add_child(_run)
	var stages: Array = [1, 2, 3, 4, 5, 6, 7, 8, 10]
	if args.has("compare"):
		stages = [4]
	if args.has("stages"):
		stages = Array(args.stages.split(",")).map(func(x): return int(x))
	var phases: Array = [0, 1, 2]
	if args.has("phase"):
		phases = [int(args.phase)]
	if args.has("compare"):
		_compare(args, stages, phases, trials, skill)
	else:
		for stage in stages:
			var r := _measure(stage, phases, trials, skill, args, Callable())
			var line := "stage %2d:" % stage
			for phase in phases:
				line += "  %s %3d%%" % [RunData.PHASES[phase], 100 * r.passed[phase] / trials]
			line += "   solo avg %.1f (limit %d)" % [r.solo_avg, RunData.qualifier_threshold(stage)]
			print(line)
	_run.queue_free()
	quit()


## Plays `trials` runs per phase of `stage`. `setup` (optional) is called with the run before the
## phase starts. Returns {passed: {phase: count}, solo_avg}.
func _measure(stage: int, phases: Array, trials: int, skill: float, args: Dictionary, setup: Callable) -> Dictionary:
	var solo: Array = []
	var passed_by_phase := {}
	for phase in phases:
		var passed := 0
		for t in trials:
			_run.autopilot = CambioAI.new(0, "shark", skill, [], 1)
			_run.new_run("CAL%d_%d_%d" % [stage, phase, t])
			_run.s.stage = stage
			_run.s.boss = _run._make_boss(stage)
			if args.has("nocheat"):
				_run.s.boss.cheats = []
			if args.has("cheat"):
				_run.s.boss.cheats = [args.cheat]
			_run.s.phase = phase
			if setup.is_valid():
				setup.call(_run)
			_run.begin_phase()
			var guard := 0
			while _run.s.screen in ["intro", "game"] and guard < 20:
				guard += 1
				_run.start_game()
				_run.play_out()
				if phase == 0:
					solo.append(_run.game.scores[0])
				_run.continue_after_game()
			if _run.s.result.passed:
				passed += 1
		passed_by_phase[phase] = passed
	var avg := 0.0
	for x in solo:
		avg += x
	return {"passed": passed_by_phase, "solo_avg": avg / maxi(1, solo.size())}


func _compare(args: Dictionary, stages: Array, phases: Array, trials: int, skill: float) -> void:
	var ids: Array = []
	for token: String in String(args.compare).split(","):
		if token == "all":
			for type in COMPARE_TYPES:
				ids.append_array(Content.ids(type))
		elif COMPARE_TYPES.has(token):
			ids.append_array(Content.ids(token))
		elif Content.has_id(token):
			ids.append(token)
		else:
			print("unknown content or type '%s'" % token)
			return
	print("On/off comparison, %d trials per phase, skill %.2f, same seeds on and off." % [trials, skill])
	for stage in stages:
		var base_cache := {}
		for id: String in ids:
			var d: Dictionary = Content.def(id)
			if d.type in ["item", "instant"]:
				print("%-16s [%s] not simulated (needs a use/purchase decision)" % [id, d.type])
				continue
			var ph: Array = [2] if d.type == "cheat" else phases
			var key: String = d.type + str(ph)
			if not base_cache.has(key):
				base_cache[key] = _measure(stage, ph, trials, skill, args, _setup.bind("", d.type))
			var on := _measure(stage, ph, trials, skill, args, _setup.bind(id, d.type))
			var off: Dictionary = base_cache[key]
			var line := "stage %2d %-16s [%-9s]" % [stage, id, d.type]
			for phase in ph:
				var a: int = 100 * int(off.passed[phase]) / trials
				var b: int = 100 * int(on.passed[phase]) / trials
				line += "  %s %3d%% -> %3d%% (%+d)" % [RunData.PHASES[phase], a, b, b - a]
			if ph.has(0):
				line += "  solo avg %.1f -> %.1f (%+.1f)" % [off.solo_avg, on.solo_avg, on.solo_avg - off.solo_avg]
			print(line)


## Gives the run `id` ("" = the neutral baseline for `type`).
func _setup(run, id: String, type: String) -> void:
	match type:
		"charm":
			run.s.slots = [id] if id != "" else []
		"spell":
			if id != "":
				for i in range(0, run.s.deck.size(), 4):
					run.s.deck[i].spell = id
		"cheat":
			run.s.boss.cheats = [id] if id != "" else []
		"stage_mod":
			run.s.stage_mods = [id] if id != "" else []
