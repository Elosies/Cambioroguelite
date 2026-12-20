extends Node

const OUT := "user://heiress_shot.png"


func _ready() -> void:
	if get_parent() != get_tree().root:
		var n := Node.new()
		n.set_script(get_script())
		get_tree().root.add_child.call_deferred(n)
		return
	await get_tree().process_frame
	Run.new_run("HEIRESS")
	Run.s.boss_order[0] = 8
	Run._setup_stage()
	Run.s.phase = 2
	Run.begin_phase()
	Run.start_game()
	for i in 240:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT)
	print("SAVED ", ProjectSettings.globalize_path(OUT))
	get_tree().quit()
