extends Control
## Main menu: start or continue a run, pick a character.

var camera: Camera3D
var _t := 0.0

var toast: Label
var _toast_tween: Tween
var mode := ""             # "" = choosing, "solo", "character"
var mode_panel: PanelContainer
var solo_panel: PanelContainer
var seed_edit: LineEdit
var continue_btn: Button
var solo_stats: Label
var char_panel: PanelContainer
var char_pivot: Node3D
var char_desc: Label
var char_slots: HBoxContainer
var hat_list: VBoxContainer


func _ready() -> void:
	theme = UiStyle.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var world := Node3D.new()
	add_child(world)
	world.add_child(TableRoom.new())
	camera = Camera3D.new()
	camera.fov = 55.0
	world.add_child(camera)
	_place_camera()
	_build_ui()
	Run.error_message.connect(show_toast)
	Sfx.ambience(true)
	_refresh()


func _process(delta: float) -> void:
	_t += delta
	_place_camera()
	if char_panel.visible:
		char_pivot.rotation.y = sin(_t * 0.5) * 0.6


func _place_camera() -> void:
	var a := _t * 0.06 + 0.6
	var pos := Vector3(sin(a) * 1.6, 1.25 + sin(_t * 0.3) * 0.05, cos(a) * 1.6)
	camera.look_at_from_position(pos, Vector3(0, 0.1, 0))


# =========================================================================
# UI construction
# =========================================================================

func _panel(parent: Control) -> VBoxContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(520, 0)
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	return v


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 60)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_bottom", 40)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 16)
	col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	margin.add_child(col)

	var title := UiStyle.label("CAMBIO", 84, UiStyle.ACCENT)
	col.add_child(title)
	col.add_child(UiStyle.label("lowest hand survives.", 18, UiStyle.DIM))

	# Mode select
	var v := _panel(col)
	mode_panel = v.get_parent()
	v.add_child(UiStyle.button("SINGLEPLAYER", func(): _set_mode("solo"), 26))
	v.add_child(UiStyle.label("A roguelite run: qualify, survive the tourney, beat the cheating boss. 8 stages.", 14, UiStyle.DIM))
	v.add_child(UiStyle.button("CHARACTER", func(): _set_mode("character"), 22))
	v.add_child(UiStyle.label("Pick who sits at the table and what's on their head.", 14, UiStyle.DIM))
	v.add_child(UiStyle.button("QUIT", func(): get_tree().quit(), 14))
	for l in v.get_children():
		if l is Label:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_build_character_panel(col)

	# Singleplayer
	v = _panel(col)
	solo_panel = v.get_parent()
	v.add_child(UiStyle.label("SINGLEPLAYER", 26))
	continue_btn = UiStyle.button("CONTINUE RUN", func(): Run.continue_run(), 22)
	v.add_child(continue_btn)
	v.add_child(UiStyle.label("SEED  (blank = random)", 14, UiStyle.DIM))
	seed_edit = LineEdit.new()
	seed_edit.max_length = 12
	seed_edit.placeholder_text = "random"
	seed_edit.text_submitted.connect(func(_t): _on_new_run())
	v.add_child(seed_edit)
	v.add_child(UiStyle.button("NEW RUN", _on_new_run, 22))
	solo_stats = UiStyle.label("", 15, UiStyle.DIM)
	solo_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(solo_stats)
	v.add_child(UiStyle.button("BACK", func(): _set_mode(""), 14))

	toast = UiStyle.label("", 20, Color(1, 0.4, 0.3))
	toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast.position = Vector2(-400, -60)
	toast.size = Vector2(800, 40)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(toast)


func _build_character_panel(col: Control) -> void:
	var v := _panel(col)
	char_panel = v.get_parent()
	v.add_child(UiStyle.label("CHARACTER", 26))

	# Live 3D preview in its own little world.
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2(0, 170)
	v.add_child(holder)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	holder.add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 35.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 0.55, -2.3), Vector3(0, 0.3, 0))
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 160, 0)
	key.light_energy = 1.2
	vp.add_child(key)
	var back := OmniLight3D.new()
	back.light_color = Color(0.85, 0.25, 0.2)
	back.light_energy = 1.5
	back.omni_range = 2.0
	back.position = Vector3(0, 0.9, 0.6)
	vp.add_child(back)
	char_pivot = Node3D.new()
	vp.add_child(char_pivot)

	char_desc = UiStyle.label("", 14, UiStyle.DIM)
	char_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	char_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(char_desc)

	v.add_child(UiStyle.label("WHO", 14, UiStyle.DIM))
	char_slots = HBoxContainer.new()
	char_slots.add_theme_constant_override("separation", 6)
	v.add_child(char_slots)

	v.add_child(UiStyle.label("HAT", 14, UiStyle.DIM))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 120)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	hat_list = VBoxContainer.new()
	hat_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(hat_list)

	v.add_child(UiStyle.button("BACK", func(): _set_mode(""), 14))
	Cosmetics.changed.connect(_fill_character)
	_fill_character()


func _mark(text: String, selected: bool) -> String:
	return "> %s <" % text if selected else text


## Rebuilds the preview, the character slots and the hat list from Cosmetics.look.
func _fill_character() -> void:
	var look: Dictionary = Cosmetics.look
	for c in char_pivot.get_children():
		c.queue_free()
	char_pivot.add_child(CharacterFigure.build(look).root)

	var def := CosmeticData.character(look.character)
	var hat_def := CosmeticData.hat(look.hat)
	var who: String = def.get("name", "The Shadow")
	char_desc.text = who + ("  +  " + str(hat_def.name) if not hat_def.is_empty() else "")
	if def.has("desc"):
		char_desc.text += "\n" + str(def.desc)

	for c in char_slots.get_children():
		c.queue_free()
	var default_btn := UiStyle.button(_mark("SHADOW", look.character == CosmeticData.DEFAULT_CHARACTER), func(): Cosmetics.set_character(CosmeticData.DEFAULT_CHARACTER), 14)
	default_btn.disabled = look.character == CosmeticData.DEFAULT_CHARACTER
	default_btn.tooltip_text = "The default figure."
	char_slots.add_child(default_btn)
	for i in CosmeticData.CHARACTER_SLOTS:
		var b: Button
		if i < CosmeticData.CHARACTERS.size():
			var cd: Dictionary = CosmeticData.CHARACTERS[i]
			var id: String = cd.id
			b = UiStyle.button(_mark(str(cd.name).to_upper(), look.character == id), func(): Cosmetics.set_character(id), 14)
			b.disabled = look.character == id
		else:
			b = UiStyle.button("???", func(): pass, 14)
			b.disabled = true
			b.tooltip_text = "Empty slot - coming soon."
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		char_slots.add_child(b)

	for c in hat_list.get_children():
		c.queue_free()
	var none := UiStyle.button(_mark("NO HAT", look.hat == CosmeticData.NO_HAT), func(): Cosmetics.set_hat(CosmeticData.NO_HAT), 14)
	none.disabled = look.hat == CosmeticData.NO_HAT
	hat_list.add_child(none)
	var any_hat := false
	for id in CosmeticData.HATS:
		if not CosmeticData.hat_fits(id, look.character):
			continue
		any_hat = true
		var hid: String = id
		var b := UiStyle.button(_mark(str(CosmeticData.HATS[id].name).to_upper(), look.hat == hid), func(): Cosmetics.set_hat(hid), 14)
		b.disabled = look.hat == hid
		hat_list.add_child(b)
	if not any_hat:
		hat_list.add_child(UiStyle.label("No hats yet.", 14, UiStyle.DIM))


# =========================================================================
# State
# =========================================================================

func _refresh() -> void:
	mode_panel.visible = mode == ""
	solo_panel.visible = mode == "solo"
	char_panel.visible = mode == "character"
	if mode == "solo":
		_fill_solo()


func _set_mode(m: String) -> void:
	mode = m
	_refresh()


func _fill_solo() -> void:
	continue_btn.visible = Run.has_save()
	var p := Run.profile()
	if p.runs == 0:
		solo_stats.text = "No runs yet. Good luck."
	else:
		solo_stats.text = "Runs %d   Victories %d   Best stage %d" % [p.runs, p.victories, p.best_stage]


func _on_new_run() -> void:
	if Run.has_save():
		Run.delete_save()
	Run.new_run(seed_edit.text)


func show_toast(text: String) -> void:
	toast.text = text
	if _toast_tween:
		_toast_tween.kill()
	toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.5)
	_toast_tween.tween_property(toast, "modulate:a", 0.0, 0.8)
