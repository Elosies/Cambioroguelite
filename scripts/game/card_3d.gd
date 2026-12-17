extends Node3D
class_name Card3D
## A physical playing card on the table. Front faces local +Y when face up.
## The card's top edge points to local -Z, so local +Z points at its owner.

signal clicked(card: Card3D)
signal hover_changed(card: Card3D, hovered: bool)

const W := 0.12
const H := 0.198
const BACK_PATH := "res://assets/cards/Card Back 3.png"
const SUIT_FILES := ["Clubs", "Diamonds", "Hearts", "Spades"]
const CARD_SHADER := preload("res://scripts/game/card.gdshader")
const HOVER_SCALE := 1.15
const THICKNESS := 0.0016
const SPELL_INFO := RunData.SPELLS

static var _tex_cache := {}

var card_id := -1
var face: Array = []
var hovered := false

var _visual: Node3D
var _front_mat: ShaderMaterial
var _back_mat: ShaderMaterial
var _display_scale := 1.0
var _hover_on := false
var _wiggle_lift := 0.0
var _lit := 0.0
var _lit_now := 0.0
var _scale_tween: Tween
var _lit_tween: Tween
var _goal := Transform3D()
var _has_goal := false
var _tween: Tween
var _wiggle: Tween
var _spell_label: Label3D
var _marker: Label3D


static func texture_for(rank: int, suit: int) -> Texture2D:
	return _tex("res://assets/cards/%s %d.png" % [SUIT_FILES[suit], rank])


static func _tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path)
	return _tex_cache[path]


static func make_card_material(tex: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CARD_SHADER
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("card_size", Vector2(W, H))
	return m


func _init(id: int = -1) -> void:
	card_id = id
	_visual = Node3D.new()
	add_child(_visual)

	var quad := QuadMesh.new()
	quad.size = Vector2(W, H)

	_front_mat = make_card_material(_tex(BACK_PATH))
	var front := MeshInstance3D.new()
	front.mesh = quad
	front.material_override = _front_mat
	front.rotation.x = -PI / 2
	front.position.y = THICKNESS / 2
	_visual.add_child(front)

	# Thin paper core so cards have visible thickness when tilted or stacked.
	var core := MeshInstance3D.new()
	var core_mesh := BoxMesh.new()
	core_mesh.size = Vector3(W - 0.003, THICKNESS * 0.95, H - 0.003)
	core.mesh = core_mesh
	core.material_override = _edge_material()
	_visual.add_child(core)

	_back_mat = make_card_material(_tex(BACK_PATH))
	var back := MeshInstance3D.new()
	back.mesh = quad
	back.material_override = _back_mat
	back.rotation.x = PI / 2
	back.position.y = -THICKNESS / 2
	_visual.add_child(back)

	var area := Area3D.new()
	area.input_ray_pickable = true
	area.collision_layer = 2
	area.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(W, 0.01, H)
	shape.shape = box
	area.add_child(shape)
	_visual.add_child(area)
	area.input_event.connect(_on_input_event)
	area.mouse_entered.connect(func(): _set_hover(true))
	area.mouse_exited.connect(func(): _set_hover(false))


func set_face(rank: int, suit: int, spell: String = "") -> void:
	if face.size() == 3 and face[0] == rank and face[1] == suit and face[2] == spell:
		return
	face = [rank, suit, spell]
	_front_mat.set_shader_parameter("tex", texture_for(rank, suit))
	if spell == "":
		if _spell_label:
			_spell_label.visible = false
		return
	if _spell_label == null:
		# Printed on the front face only, so it is hidden while the card lies face down.
		_spell_label = Label3D.new()
		_spell_label.font = UiStyle.font()
		_spell_label.font_size = 20
		_spell_label.pixel_size = 0.0011
		_spell_label.outline_size = 6
		_spell_label.outline_modulate = Color(0.05, 0.03, 0.03)
		_spell_label.double_sided = false
		_spell_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_spell_label.rotation.x = -PI / 2
		_spell_label.position = Vector3(0, THICKNESS / 2 + 0.0008, H * 0.33)
		_visual.add_child(_spell_label)
	var info: Dictionary = SPELL_INFO.get(spell, {"name": spell, "color": Color.WHITE})
	_spell_label.text = str(info.name).to_upper()
	_spell_label.modulate = info.color
	_spell_label.visible = true


## A floating tag above the card (e.g. "ANCHORED"). Empty text hides it.
func set_marker(text: String, color: Color = Color(0.5, 0.65, 1.0)) -> void:
	if text == "":
		if _marker:
			_marker.visible = false
		return
	if _marker == null:
		_marker = Label3D.new()
		_marker.font = UiStyle.font()
		_marker.font_size = 22
		_marker.pixel_size = 0.0012
		_marker.outline_size = 6
		_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_marker.no_depth_test = true
		_marker.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_marker.top_level = true
		add_child(_marker)
	_marker.text = text
	_marker.modulate = color
	_marker.visible = true


func _process(_delta: float) -> void:
	if _marker and _marker.visible and is_inside_tree():
		_marker.global_position = global_position + Vector3(0, 0.05, 0)


## Hover feedback: a coloured outline plus a slight lift and grow.
## Pass Color.BLACK to clear it.
func set_highlight(color: Color) -> void:
	var on := color != Color.BLACK
	var hl := Vector4(color.r, color.g, color.b, 1.0 if on else 0.0)
	_front_mat.set_shader_parameter("highlight", hl)
	_back_mat.set_shader_parameter("highlight", hl)
	if on == _hover_on:
		return
	_hover_on = on
	_update_lift()
	_apply_scale()


## Resting size multiplier (e.g. the top of the discard pile is shown larger).
func set_display_scale(s: float) -> void:
	if is_equal_approx(s, _display_scale):
		return
	_display_scale = s
	_apply_scale()


## 0..1: how much the card lights itself (for cards held up away from the lamp).
func set_lit(amount: float) -> void:
	if is_equal_approx(amount, _lit):
		return
	_lit = amount
	if _lit_tween:
		_lit_tween.kill()
	_lit_tween = create_tween()
	_lit_tween.tween_method(_set_lit_param, _lit_now, amount, 0.3)


func _set_lit_param(v: float) -> void:
	_lit_now = v
	_front_mat.set_shader_parameter("self_lit", v)
	_back_mat.set_shader_parameter("self_lit", v)


## Raises the visual straight up in table space. Face-down cards are flipped,
## so lifting along their own Y axis would push them under the table.
func _update_lift() -> void:
	var lift := (0.012 if _hover_on else 0.0) + _wiggle_lift
	_visual.position = transform.basis.inverse() * Vector3(0, lift, 0)


func _set_wiggle_lift(v: float) -> void:
	_wiggle_lift = v
	_update_lift()


func _apply_scale() -> void:
	var s := _display_scale * (HOVER_SCALE if _hover_on else 1.0)
	if _scale_tween:
		_scale_tween.kill()
	_scale_tween = create_tween()
	_scale_tween.tween_property(_visual, "scale", Vector3(s, 1.0, s), 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static var _edge_mat: StandardMaterial3D


static func _edge_material() -> StandardMaterial3D:
	if _edge_mat == null:
		_edge_mat = StandardMaterial3D.new()
		_edge_mat.albedo_color = Color(0.78, 0.75, 0.68)
		_edge_mat.roughness = 0.9
	return _edge_mat


## Animates to `t`. When `face_up` is false the card is flipped around its long axis.
func move_to(t: Transform3D, face_up: bool, duration: float = 0.4) -> void:
	var goal_basis := t.basis
	if not face_up:
		goal_basis = goal_basis * Basis(Vector3.BACK, PI)
	var goal := Transform3D(goal_basis, t.origin)
	if _has_goal and goal.is_equal_approx(_goal):
		return
	_goal = goal
	if not _has_goal or duration <= 0.0:
		_has_goal = true
		transform = goal
		_update_lift()
		return
	var from := transform
	var flipping := from.basis.y.dot(goal.basis.y) < 0.0
	var lift: float = clamp(from.origin.distance_to(goal.origin) * 0.35, 0.0, 0.25) + (0.07 if flipping else 0.0)
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_apply.bind(from, goal, lift), 0.0, 1.0, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func wiggle() -> void:
	if _wiggle:
		_wiggle.kill()
	_wiggle = create_tween()
	_wiggle.tween_method(_set_wiggle_lift, _wiggle_lift, 0.05, 0.25).set_trans(Tween.TRANS_SINE)
	_wiggle.tween_interval(1.2)
	_wiggle.tween_method(_set_wiggle_lift, 0.05, 0.0, 0.3).set_trans(Tween.TRANS_SINE)


func discard_to(t: Transform3D) -> void:
	move_to(t, false, 0.45)
	if _tween:
		_tween.finished.connect(queue_free)
	else:
		queue_free()


func _apply(k: float, from: Transform3D, goal: Transform3D, lift: float) -> void:
	var q := from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), k)
	var p := from.origin.lerp(goal.origin, k)
	p.y += sin(k * PI) * lift
	transform = Transform3D(Basis(q), p)
	_update_lift()


func _on_input_event(_cam: Node, event: InputEvent, _pos: Vector3, _normal: Vector3, _idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(self)


func _set_hover(on: bool) -> void:
	hovered = on
	hover_changed.emit(self, on)
