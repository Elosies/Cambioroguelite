extends Node
## Entry point. Opens the menu.
##   --screenshot=<file.png> [--shot_delay=4]   dev: capture the window once

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else ""
	if args.has("screenshot"):
		_schedule_screenshot(args.screenshot, float(args.get("shot_delay", "4")))
	get_tree().change_scene_to_file.call_deferred(Run.MENU_SCENE)


## Dev helper: saves a PNG of the window after `delay` seconds (paths are absolute or user://).
func _schedule_screenshot(path: String, delay: float) -> void:
	var shot := Shot.new()
	shot.path = path
	shot.delay = delay
	get_tree().root.add_child.call_deferred(shot)


class Shot extends Node:
	var path := ""
	var delay := 4.0
	var count := 0

	func _process(d: float) -> void:
		delay -= d
		if delay <= 0.0:
			var p := path if count == 0 else path.get_basename() + "_%d.png" % count
			get_viewport().get_texture().get_image().save_png(p)
			print("Saved screenshot to ", p)
			count += 1
			delay = 1.3
			if count >= 3:
				queue_free()
