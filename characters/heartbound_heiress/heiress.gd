extends Node3D
## The Heartbound Heiress boss model: loops her idle animation forever.


func _ready() -> void:
	var player: AnimationPlayer = find_child("AnimationPlayer", true, false)
	if player == null or player.get_animation_list().is_empty():
		return
	var anim_name: StringName = player.get_animation_list()[0]
	player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	player.play(anim_name)
