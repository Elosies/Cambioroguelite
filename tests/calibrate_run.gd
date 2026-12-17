extends SceneTree
## Balance helper: pass rates of each phase per stage with an AI autopilot.
##   godot --headless --path . --script res://tests/calibrate_run.gd [-- --trials=40 --skill=0.75]

const RUN_SCRIPT := preload("res://scripts/run/run.gd")


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var trials := int(args.get("trials", "40"))
	var skill := float(args.get("skill", "0.75"))
	var run = RUN_SCRIPT.new()
	run.headless = true
	root.add_child(run)
	var stages: Array = [1, 2, 3, 4, 5, 6, 7, 8, 10]
	if args.has("stages"):
		stages = Array(args.stages.split(",")).map(func(x): return int(x))
	var phases: Array = [0, 1, 2]
	if args.has("phase"):
		phases = [int(args.phase)]
	for stage in stages:
		var line := "stage %2d:" % stage
		var solo: Array = []
		for phase in phases:
			var passed := 0
			for t in trials:
				run.autopilot = CambioAI.new(0, "shark", skill, [], 1)
				run.new_run("CAL%d_%d_%d" % [stage, phase, t])
				run.s.stage = stage
				run.s.boss = run._make_boss(stage)
				if args.has("nocheat"):
					run.s.boss.cheats = []
				if args.has("cheat"):
					run.s.boss.cheats = [args.cheat]
				run.s.phase = phase
				run.begin_phase()
				var guard := 0
				while run.s.screen in ["intro", "game"] and guard < 20:
					guard += 1
					run.start_game()
					run.play_out()
					if phase == 0:
						solo.append(run.game.scores[0])
					run.continue_after_game()
				if run.s.result.passed:
					passed += 1
			line += "  %s %3d%%" % [RunData.PHASES[phase], 100 * passed / trials]
		var avg := 0.0
		for x in solo:
			avg += x
		line += "   solo avg %.1f (limit %d)" % [avg / maxi(1, solo.size()), RunData.qualifier_threshold(stage)]
		print(line)
	run.queue_free()
	quit()
