extends Control
## Main menu: start or continue a run, pick a character.

var camera: Camera3D
var _t := 0.0

var _toast_tween: Tween
var mode := ""             # "" = choosing, "solo", "character"

# Layout lives in scenes/menu.tscn; these are its %unique nodes.
@onready var toast: Label = %Toast
@onready var mode_panel: PanelContainer = %ModePanel
@onready var solo_panel: PanelContainer = %SoloPanel
@onready var seed_edit: LineEdit = %SeedEdit
@onready var continue_btn: Button = %ContinueBtn
@onready var solo_stats: Label = %SoloStats
@onready var char_panel: PanelContainer = %CharPanel
@onready var char_pivot: Node3D = %CharPivot
@onready var char_desc: Label = %CharDesc
@onready var char_slots: HBoxContainer = %CharSlots
@onready var hat_list: VBoxContainer = %HatList

var menu_style := UiStyle.MENU_STYLE_LEDGER


func _ready() -> void:
	var world := Node3D.new()
	add_child(world)
	move_child(world, 0)
	world.add_child(TableRoom.new())
	camera = Camera3D.new()
	camera.fov = 55.0
	world.add_child(camera)
	_place_camera()
	_build_ui()
	UiStyle.apply_menu_style(self, menu_style)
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

func _build_ui() -> void:
	UiStyle.wire(%SoloBtn, func(): _set_mode("solo"))
	UiStyle.wire(%TutorialBtn, func(): Run.start_tutorial())
	UiStyle.wire(%QuitBtn, func(): get_tree().quit())
	UiStyle.wire(%ContinueBtn, func(): Run.continue_run())
	UiStyle.wire(%NewRunBtn, _on_new_run)
	UiStyle.wire(%SoloBackBtn, func(): _set_mode(""))
	UiStyle.wire(%CharBackBtn, func(): _set_mode(""))
	seed_edit.text_submitted.connect(func(_t): _on_new_run())
	toast.text = ""
	%PreviewCam.look_at_from_position(Vector3(0, 0.55, -2.3), Vector3(0, 0.3, 0))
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
