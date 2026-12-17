extends Control
## 3D table. Renders whatever the Run's view says and turns clicks into action
## requests. It never decides rules itself.

const G := preload("res://scripts/core/cambio_game.gd")
const HAND_DIST := 0.6
const DECK_POS := Vector3(-0.17, 0.0, -0.02)
const PILE_POS := Vector3(0.17, 0.0, -0.02)
const PILE_TOP_SCALE := 1.3
const BELL_POS := Vector3(0.52, 0.0, 0.8)
const FIGURE_DIST := 1.1
## Bosses with their own (full-size) model stand this much further from the table.
const BOSS_MODEL_PUSHBACK := 0.6
## Hold right mouse and drag to look around; limits in radians.
const LOOK_SENS := 0.005
const LOOK_YAW_MAX := 0.9
const LOOK_PITCH_MIN := -0.35
const LOOK_PITCH_MAX := 0.6
const CAM_POS := Vector3(0.0, 0.95, 1.25)
const CAM_LOOK := Vector3(0.0, 0.0, 0.0)

const HOVER_COLORS := {
	"match": Color(0.9, 0.12, 0.08),
	"swap": Color(0.9, 0.6, 0.1),
	"give": Color(0.9, 0.6, 0.1),
	"peek_initial": Color(0.2, 0.6, 0.9),
	"ability_peek": Color(0.2, 0.6, 0.9),
	"ability_swap": Color(0.75, 0.3, 0.95),
	"pile": Color(0.8, 0.8, 0.7),
	"free_peek": Color(0.4, 0.9, 0.8),
}

var world: Node3D
var room: TableRoom
var camera: Camera3D
var cam_rest: Transform3D
var look_yaw := 0.0
var look_pitch := 0.0
var free_look := false
var cards := {}            # id -> Card3D
var homes := {}            # id -> "hand" | "discard" | "held"
var reveals := {}          # id -> seconds left
var revealed_faces := {}   # id -> [rank, suit, spell]
var figures := {}          # seat -> {root, eye_mat, label, head}
var view := {}
var n := 0
var me := 0
var hovered: Card3D

var deck_mesh: MeshInstance3D
var deck_top: MeshInstance3D
var deck_area: Area3D
var pile_base: MeshInstance3D
var pile_area: Area3D
var bell_root: Node3D
var bell_mat: StandardMaterial3D
var my_label: Label3D

# HUD
var banner: Label
var hint: Label
var pile_status: Label
var log_box: VBoxContainer
var players_box: VBoxContainer
var toast: Label
var cambio_btn: Button
var skip_btn: Button
var end_panel: PanelContainer
var end_rows: VBoxContainer
var end_title: Label
var end_buttons: HBoxContainer
var run_panel: PanelContainer
var run_rows: VBoxContainer
var leave_btn: Button
var _toast_tween: Tween
var _end_delay := -1.0
var _t := 0.0
var _last_current := -1
var _last_phase := -1


func _ready() -> void:
	theme = UiStyle.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Let clicks that miss the HUD fall through to 3D object picking.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	world = Node3D.new()
	add_child(world)
	room = TableRoom.new()
	world.add_child(room)
	camera = Camera3D.new()
	camera.fov = 62.0
	world.add_child(camera)
	camera.look_at_from_position(CAM_POS, CAM_LOOK)
	cam_rest = camera.transform
	_build_table_objects()
	_build_hud()
	Run.game_updated.connect(_on_update)
	Run.error_message.connect(show_toast)
	Sfx.ambience(true)
	if not Run.view.is_empty():
		_on_update()


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT:
		free_look = e.pressed
	elif e is InputEventMouseMotion and free_look:
		look_yaw = clampf(look_yaw - e.relative.x * LOOK_SENS, -LOOK_YAW_MAX, LOOK_YAW_MAX)
		look_pitch = clampf(look_pitch - e.relative.y * LOOK_SENS, LOOK_PITCH_MIN, LOOK_PITCH_MAX)


func _process(delta: float) -> void:
	_t += delta
	var changed := false
	for id in reveals.keys():
		reveals[id] -= delta
		if reveals[id] <= 0.0:
			reveals.erase(id)
			changed = true
	if changed:
		_sync_cards()
	# Subtle breathing and mouse parallax, plus right-drag free look.
	var vp := get_viewport()
	var m := vp.get_mouse_position() / vp.get_visible_rect().size - Vector2(0.5, 0.5)
	if not free_look:
		var ease := clampf(delta * 3.0, 0.0, 1.0)
		look_yaw = lerpf(look_yaw, 0.0, ease)
		look_pitch = lerpf(look_pitch, 0.0, ease)
	var target := cam_rest
	target = target.rotated_local(Vector3.UP, look_yaw - m.x * 0.08)
	target = target.rotated_local(Vector3.RIGHT, look_pitch - m.y * 0.05)
	target.origin += Vector3(0, sin(_t * 0.9) * 0.006, 0)
	camera.transform = camera.transform.interpolate_with(target, clamp(delta * 4.0, 0.0, 1.0))
	for seat in figures:
		var f: Dictionary = figures[seat]
		if f.head == f.root:
			continue
		f.head.position.y = f.head_rest.y + sin(_t * 1.3 + seat) * 0.01
		f.head.rotation.y = sin(_t * 0.4 + seat * 2.0) * 0.12
	bell_root.rotation.y = sin(_t * 0.5) * 0.05
	if _end_delay > 0.0:
		_end_delay -= delta
		if _end_delay <= 0.0:
			end_panel.visible = true


# =========================================================================
# Run updates
# =========================================================================

func _on_update() -> void:
	view = Run.view
	if view.is_empty():
		return
	me = view.me
	if n != view.seats.size():
		n = view.seats.size()
		_build_figures()
	for ev in Run.take_events():
		_handle_event(ev)
	_sync_cards()
	_update_figures()
	_update_hud()
	if view.phase == G.Phase.PLAY and view.current != _last_current:
		_last_current = view.current
		if view.current == me:
			Sfx.play("turn", -4.0, 0.0)
	if view.phase != _last_phase:
		_last_phase = view.phase
		if view.phase == G.Phase.ENDED:
			_end_delay = 2.2
			Sfx.play("thud")
		else:
			end_panel.visible = false
			_end_delay = -1.0


func _handle_event(ev: Dictionary) -> void:
	match ev.type:
		"log":
			add_log(ev.text)
		"reveal":
			reveals[ev.card] = ev.duration
			revealed_faces[ev.card] = [ev.rank, ev.suit, ev.get("spell", "")]
			Sfx.play("flip")
		"spied":
			if ev.seat != me and cards.has(ev.card):
				cards[ev.card].wiggle()
		"cheat_swap":
			Sfx.play("buzz", -4.0)
			if ev.victim == me:
				_flash_banner("%s SWAPPED ONE OF YOUR CARDS!" % view.seats[ev.seat].name.to_upper())
			if figures.has(ev.seat):
				_flash_eyes(ev.seat, Color(0.7, 0.2, 1.0))
		"queen_swap":
			Sfx.play("card")
			if ev.victim == me:
				_flash_banner("%s SWAPPED A CARD WITH YOU" % view.seats[ev.seat].name.to_upper())
		"anchored":
			Sfx.play("thud", -6.0)
			_flash_banner("ANCHORED IN %s'S HAND" % view.seats[ev.seat].name.to_upper())
		"match":
			Sfx.play("slap" if ev.ok else "buzz", 0.0 if ev.ok else -6.0)
			if ev.ok and figures.has(ev.seat):
				_flash_eyes(ev.seat, Color(1, 0.9, 0.3))
		"cambio":
			Sfx.play("bell")
			_ring_bell()
			_flash_banner("%s CALLS CAMBIO" % view.seats[ev.seat].name.to_upper())
		"reshuffle":
			Sfx.play("card")
		"round_over":
			pass


# =========================================================================
# Layout
# =========================================================================

func _seat_angle(seat: int) -> float:
	var rel := (seat - me + n) % n
	match n:
		1: return 0.0
		2: return [0.0, PI][rel]
		3: return [0.0, -PI / 2, PI / 2][rel]
		_: return [0.0, -PI / 2, PI, PI / 2][rel]


func _seat_basis(seat: int) -> Basis:
	return Basis(Vector3.UP, _seat_angle(seat))


func _seat_dir(seat: int) -> Vector3:
	var a := _seat_angle(seat)
	return Vector3(sin(a), 0.0, cos(a))


func _slot_xform(seat: int, slot: int, slots: int) -> Transform3D:
	var cols := maxi(2, ceili(slots / 2.0))
	var col := slot / 2
	var row := slot % 2
	var local := Vector3((col - (cols - 1) / 2.0) * 0.15, 0.002, (row - 0.5) * 0.23)
	var b := _seat_basis(seat)
	return Transform3D(b, _seat_dir(seat) * HAND_DIST + b * local)


func _reveal_xform(base: Transform3D) -> Transform3D:
	# Lift and tilt toward the camera so peeked cards are readable from any seat.
	var b := Basis(Vector3.RIGHT, 0.75)
	return Transform3D(b, base.origin + Vector3(0, 0.07, 0))


func _pile_xform(id: int, index: int) -> Transform3D:
	var h := hash(id)
	var yaw := float(h % 1000) / 1000.0 * 0.5 - 0.25
	var off := Vector3(float((h >> 10) % 100) / 100.0 * 0.02 - 0.01, 0.003 + index * 0.0012, float((h >> 17) % 100) / 100.0 * 0.02 - 0.01)
	return Transform3D(Basis(Vector3.UP, yaw), PILE_POS + off)


## The newest discard is propped up toward the viewer so it can be read.
func _pile_top_xform(id: int) -> Transform3D:
	var yaw := (float(hash(id) % 1000) / 1000.0 * 0.5 - 0.25) * 0.3
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.5)
	return Transform3D(b, PILE_POS + Vector3(0, 0.075, 0.03))


func _deck_xform() -> Transform3D:
	var count: int = view.get("deck_count", 40)
	return Transform3D(Basis(), DECK_POS + Vector3(0, 0.004 + count * 0.0012, 0))


func _held_xform(seat: int) -> Transform3D:
	if seat == me:
		var b := cam_rest.basis * Basis(Vector3.RIGHT, PI / 2)
		return Transform3D(b, cam_rest * Vector3(0.17, -0.12, -0.5))
	var sb := _seat_basis(seat) * Basis(Vector3.RIGHT, 0.6)
	return Transform3D(sb, _seat_dir(seat) * 0.36 + Vector3(0, 0.26, 0))


func _owner_of(id: int) -> int:
	for s in n:
		if view.seats[s].hand.has(id):
			return s
	return -1


# =========================================================================
# Card sync
# =========================================================================

func _sync_cards() -> void:
	if view.is_empty():
		return
	var ended: bool = view.phase == G.Phase.ENDED
	var desired := {}
	for s in n:
		var hand: Array = view.seats[s].hand
		for i in hand.size():
			var id = hand[i]
			if id == null:
				continue
			var x := _slot_xform(s, i, hand.size())
			if reveals.has(id) and not ended:
				x = _reveal_xform(x)
			desired[id] = [x, ended or reveals.has(id), "hand"]
	var base: int = view.discard_count - view.discard.size()
	for i in view.discard.size():
		var id: int = view.discard[i]
		if i == view.discard.size() - 1:
			desired[id] = [_pile_top_xform(id), true, "discard", PILE_TOP_SCALE, 0.08]
		else:
			desired[id] = [_pile_xform(id, base + i), true, "discard"]
	if view.held != -1:
		var lit := 0.75 if view.current == me else 0.0
		desired[view.held] = [_held_xform(view.current), true, "held", 1.0, lit]

	for id in cards.keys():
		if not desired.has(id):
			var c: Card3D = cards[id]
			if homes.get(id) == "discard":
				c.queue_free()
			else:
				c.discard_to(_deck_xform())
			cards.erase(id)
			homes.erase(id)
			if hovered == c:
				hovered = null

	for id in desired:
		var d: Array = desired[id]
		var c: Card3D = cards.get(id)
		if c == null:
			c = Card3D.new(id)
			world.add_child(c)
			c.move_to(_deck_xform(), false, 0.0)
			c.clicked.connect(_on_card_clicked)
			c.hover_changed.connect(_on_card_hover)
			cards[id] = c
			Sfx.play("card", -6.0)
		elif homes.get(id) != d[2]:
			Sfx.play("card", -4.0)
		if view.faces.has(id):
			var f: Array = view.faces[id]
			c.set_face(f[0], f[1], f[2] if f.size() > 2 else "")
		elif revealed_faces.has(id):
			var f: Array = revealed_faces[id]
			c.set_face(f[0], f[1], f[2] if f.size() > 2 else "")
		c.set_marker("ANCHORED" if d[2] == "hand" and view.get("stuck", []).has(id) else "")
		homes[id] = d[2]
		c.move_to(d[0], d[1])
		c.set_display_scale(d[3] if d.size() > 3 else 1.0)
		c.set_lit(d[4] if d.size() > 4 else (0.25 if reveals.has(id) else 0.0))

	deck_mesh.visible = view.deck_count > 0
	deck_top.visible = view.deck_count > 0
	deck_mesh.scale.y = maxf(0.01, view.deck_count)
	deck_mesh.position.y = view.deck_count * 0.0006
	deck_top.position.y = view.deck_count * 0.0012 + 0.0003
	pile_base.visible = base > 0
	pile_base.scale.y = maxf(0.01, base)
	pile_base.position = PILE_POS + Vector3(0, base * 0.0006, 0)
	_refresh_highlights()


# =========================================================================
# Input
# =========================================================================

func _card_action(id: int) -> String:
	if view.is_empty():
		return ""
	if homes.get(id) == "discard":
		return "pile" if _pile_action() != "" else ""
	if homes.get(id) != "hand":
		return ""
	var owner := _owner_of(id)
	if view.phase != G.Phase.ENDED and not reveals.has(id):
		var fp: Dictionary = view.get("free_peeks", {})
		var own_peek: bool = view.phase == G.Phase.PEEK and owner == me and view.seats[me].peeks_left > 0
		if not own_peek and fp.get("own" if owner == me else "other", 0) > 0:
			return "free_peek"
	match view.phase:
		G.Phase.PEEK:
			if owner == me and view.seats[me].peeks_left > 0 and not reveals.has(id):
				return "peek_initial"
			return ""
		G.Phase.PLAY:
			if not view.seats[me].active:
				return ""
			if view.give_target >= 0:
				return "give" if owner == me else ""
			if view.current == me:
				match view.turn_state:
					G.Turn.HOLDING_DECK, G.Turn.HOLDING_DISCARD:
						return "swap" if owner == me else ""
					G.Turn.PEEK_OWN:
						return "ability_peek" if owner == me else ""
					G.Turn.PEEK_OTHER:
						return "ability_peek" if owner != me else ""
					G.Turn.SWAP_OWN:
						return "ability_swap" if owner == me and not view.get("stuck", []).has(id) else ""
					G.Turn.SWAP_OTHER:
						return "ability_swap" if owner != me and not view.get("stuck", []).has(id) else ""
			if view.match_open and (view.current != me or view.turn_state == G.Turn.AWAIT_DRAW) \
					and view.get("match_owner", -1) in [-1, me]:
				return "match"
	return ""


func _pile_action() -> String:
	if view.is_empty() or view.phase != G.Phase.PLAY or view.current != me or view.give_target >= 0:
		return ""
	if view.turn_state == G.Turn.HOLDING_DECK:
		return "discard"
	if view.turn_state == G.Turn.AWAIT_DRAW and view.discard_count > 0:
		return "take_discard"
	return ""


func _deck_action() -> String:
	if view.is_empty() or view.phase != G.Phase.PLAY or view.current != me or view.give_target >= 0:
		return ""
	return "draw" if view.turn_state == G.Turn.AWAIT_DRAW else ""


func _on_card_clicked(card: Card3D) -> void:
	var action := _card_action(card.card_id)
	if action == "pile":
		_on_pile_clicked()
	elif action != "":
		Run.send_action(action, card.card_id)


func _on_card_hover(card: Card3D, on: bool) -> void:
	if on:
		hovered = card
	elif hovered == card:
		hovered = null
	_refresh_highlights()


func _refresh_highlights() -> void:
	for id in cards:
		var c: Card3D = cards[id]
		var color := Color.BLACK
		if c == hovered:
			var a := _card_action(id)
			if a != "":
				color = HOVER_COLORS[a]
		elif view.get("turn_state", -1) == G.Turn.SWAP_OTHER and view.get("swap_pick", -1) == id:
			color = HOVER_COLORS.ability_swap
		c.set_highlight(color)


func _on_pile_clicked() -> void:
	var a := _pile_action()
	if a != "":
		Run.send_action(a)


func _on_deck_clicked() -> void:
	if _deck_action() != "":
		Run.send_action("draw")


func _on_cambio_pressed() -> void:
	if _can_cambio():
		Run.send_action("cambio")


func _can_cambio() -> bool:
	return not view.is_empty() and view.phase == G.Phase.PLAY and view.current == me \
		and view.turn_state == G.Turn.AWAIT_DRAW and view.cambio_caller == -1 and view.give_target < 0


func _area(size: Vector3, pos: Vector3, on_click: Callable) -> Area3D:
	var a := Area3D.new()
	a.position = pos
	a.collision_layer = 2
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	a.add_child(cs)
	a.input_event.connect(func(_c, e, _p, _n, _i):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			on_click.call())
	world.add_child(a)
	return a


# =========================================================================
# Building
# =========================================================================

func _build_table_objects() -> void:
	var back_mat := Card3D.make_card_material(load(Card3D.BACK_PATH))
	var edge := StandardMaterial3D.new()
	edge.albedo_color = Color(0.75, 0.72, 0.65)
	edge.roughness = 0.9
	# The deck is a box whose height follows the card count; top shows a card back.
	deck_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(Card3D.W, 0.0012, Card3D.H)
	deck_mesh.mesh = bm
	deck_mesh.material_override = edge
	var deck_root := Node3D.new()
	deck_root.position = DECK_POS
	world.add_child(deck_root)
	deck_root.add_child(deck_mesh)
	var top := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(Card3D.W, Card3D.H)
	top.mesh = q
	top.material_override = back_mat
	top.rotation.x = -PI / 2
	deck_root.add_child(top)
	deck_top = top
	deck_area = _area(Vector3(Card3D.W, 0.12, Card3D.H), DECK_POS + Vector3(0, 0.03, 0), _on_deck_clicked)
	deck_area.mouse_entered.connect(func(): _set_mesh_glow(top, _deck_action() != ""))
	deck_area.mouse_exited.connect(func(): _set_mesh_glow(top, false))

	pile_base = MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(Card3D.W * 1.05, 0.0012, Card3D.H * 1.05)
	pile_base.mesh = pb
	pile_base.material_override = edge
	world.add_child(pile_base)
	pile_area = _area(Vector3(Card3D.W * 1.3, 0.04, Card3D.H * 1.3), PILE_POS + Vector3(0, 0.0, 0), _on_pile_clicked)
	pile_area.input_ray_pickable = true
	# Outline on the felt marking the discard spot.
	var outline := MeshInstance3D.new()
	var om := QuadMesh.new()
	om.size = Vector2(Card3D.W * 1.25, Card3D.H * 1.2)
	outline.mesh = om
	var omat := StandardMaterial3D.new()
	omat.albedo_color = Color(0.05, 0.12, 0.08)
	outline.material_override = omat
	outline.rotation.x = -PI / 2
	outline.position = PILE_POS + Vector3(0, 0.0005, 0)
	world.add_child(outline)

	# The Cambio bell.
	bell_root = Node3D.new()
	bell_root.position = BELL_POS
	world.add_child(bell_root)
	bell_mat = StandardMaterial3D.new()
	bell_mat.albedo_color = Color(0.75, 0.55, 0.2)
	bell_mat.metallic = 0.9
	bell_mat.roughness = 0.3
	bell_mat.emission_enabled = true
	bell_mat.emission = Color.BLACK
	var base := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.05
	bc.bottom_radius = 0.055
	bc.height = 0.015
	base.mesh = bc
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.06, 0.05)
	base.material_override = dark
	base.position.y = 0.0075
	bell_root.add_child(base)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.045
	sm.height = 0.06
	sm.is_hemisphere = true
	dome.mesh = sm
	dome.material_override = bell_mat
	dome.position.y = 0.015
	bell_root.add_child(dome)
	var knob := MeshInstance3D.new()
	var km := SphereMesh.new()
	km.radius = 0.01
	km.height = 0.02
	knob.mesh = km
	knob.material_override = bell_mat
	knob.position.y = 0.05
	bell_root.add_child(knob)
	var bl := Label3D.new()
	bl.text = "CAMBIO"
	bl.font = UiStyle.font()
	bl.font_size = 22
	bl.pixel_size = 0.0012
	bl.modulate = Color(0.85, 0.2, 0.15)
	bl.rotation.x = -PI / 2
	bl.position = Vector3(0, 0.001, 0.075)
	bl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	bell_root.add_child(bl)
	var ba := _area(Vector3(0.12, 0.08, 0.14), BELL_POS + Vector3(0, 0.03, 0.02), _on_cambio_pressed)
	ba.mouse_entered.connect(func(): bell_mat.emission = Color(0.5, 0.2, 0.05) if _can_cambio() else Color.BLACK)
	ba.mouse_exited.connect(func(): bell_mat.emission = Color.BLACK)

	my_label = Label3D.new()
	my_label.font = UiStyle.font()
	my_label.font_size = 26
	my_label.pixel_size = 0.0012
	my_label.rotation.x = -PI / 2
	my_label.position = Vector3(-0.42, 0.001, 0.85)
	my_label.modulate = Color(0.85, 0.82, 0.7)
	my_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	world.add_child(my_label)


func _set_mesh_glow(mesh: MeshInstance3D, on: bool) -> void:
	var m: ShaderMaterial = mesh.material_override
	m.set_shader_parameter("highlight", Vector4(0.8, 0.8, 0.7, 1.0 if on else 0.0))


func _ring_bell() -> void:
	var tw := create_tween()
	for i in 6:
		tw.tween_property(bell_root, "rotation:z", 0.25 if i % 2 == 0 else -0.25, 0.06)
	tw.tween_property(bell_root, "rotation:z", 0.0, 0.1)


func _build_figures() -> void:
	for f in figures.values():
		f.root.queue_free()
	figures.clear()
	for s in n:
		if s != me:
			_build_figure(s)


func _seat_look(s: int) -> Dictionary:
	return CosmeticData.sanitize(view.seats[s].get("look", {}))


func _build_figure(s: int) -> void:
	var look := _seat_look(s)
	var is_boss: bool = s == _run().get("boss_seat", -1)
	var boss_scene: String = _run().get("boss_scene", "") if is_boss else ""
	var fig := CharacterFigure.build_scene(boss_scene) if boss_scene != "" else CharacterFigure.build(look)
	var root: Node3D = fig.root
	root.position = _seat_dir(s) * FIGURE_DIST
	root.basis = _seat_basis(s)
	world.add_child(root)
	var label := Label3D.new()
	label.font = UiStyle.font()
	label.font_size = 36
	label.pixel_size = 0.0018
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.outline_size = 8
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.position = Vector3(0, 1.1 if look.hat != CosmeticData.NO_HAT else 0.95, 0)
	root.add_child(label)
	var back := OmniLight3D.new()
	back.light_color = Color(0.85, 0.25, 0.2)
	back.light_energy = 0.8
	back.omni_range = 1.1
	back.position = Vector3(0, 0.75, 0.45)
	root.add_child(back)
	figures[s] = {"root": root, "eye_mat": fig.eye_mat, "label": label, "head": fig.head, "head_rest": fig.head_rest, "look": look}
	if is_boss:
		root.scale = Vector3.ONE * 1.25
		root.position.y -= 0.12
		fig.eye_mat.emission = Color(1, 0.1, 0.05)
		back.light_color = Color(0.7, 0.1, 0.9)
		back.light_energy = 1.6
		figures[s]["boss"] = true
		if boss_scene != "":
			root.position += _seat_dir(s) * BOSS_MODEL_PUSHBACK
			# Key light from above the table so her whole figure is visible.
			var key := SpotLight3D.new()
			var key_pos := Vector3(0, 1.2, -0.9)
			key.transform = Transform3D(Basis.looking_at(Vector3(0, 0.2, 0) - key_pos), key_pos)
			key.light_color = Color(1.0, 0.8, 0.8)
			key.light_energy = 2.2
			key.spot_range = 3.0
			key.spot_angle = 40.0
			key.spot_attenuation = 0.6
			root.add_child(key)
			back.position = Vector3(0, 1.0, 0.45)
			back.omni_range = 2.0

func _update_figures() -> void:
	for s in figures.keys():
		if _seat_look(s) != figures[s].look:
			figures[s].root.queue_free()
			_build_figure(s)
	for s in figures:
		var f: Dictionary = figures[s]
		var seat: Dictionary = view.seats[s]
		var lines: Array = [seat.name]
		if view.cambio_caller == s:
			lines.append("* CAMBIO *")
		if not seat.active:
			lines.append("(gone)")
		if view.phase == G.Phase.ENDED and seat.score != null:
			lines.append("%d pts" % seat.score)
		elif view.phase == G.Phase.PEEK and seat.peeks_left > 0:
			lines.append("peeking...")
		elif view.givers.has(s):
			lines.append("owes a card")
		f.label.text = "\n".join(lines)
		var is_turn: bool = view.phase == G.Phase.PLAY and view.current == s
		f.label.modulate = Color(1, 0.35, 0.25) if is_turn else Color(0.85, 0.82, 0.75)
		var idle_eye := Color(1, 0.1, 0.05) if f.get("boss", false) else Color(0.9, 0.9, 0.85)
		f.eye_mat.emission = Color(1, 0.1, 0.05) if is_turn else idle_eye
		f.eye_mat.emission_energy_multiplier = 4.0 if is_turn else 1.5
		f.root.visible = seat.active
	var mine: Dictionary = view.seats[me]
	var txt: String = mine.name
	if view.phase == G.Phase.ENDED and mine.score != null:
		txt += "  -  %d pts" % mine.score
	my_label.text = txt


func _flash_eyes(seat: int, color: Color) -> void:
	var m: StandardMaterial3D = figures[seat].eye_mat
	m.emission = color
	m.emission_energy_multiplier = 6.0


# =========================================================================
# HUD
# =========================================================================

func _build_hud() -> void:
	var hud := Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)

	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-300, 14)
	top.size = Vector2(600, 120)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.alignment = BoxContainer.ALIGNMENT_BEGIN
	hud.add_child(top)
	banner = UiStyle.label("", 34, UiStyle.TEXT)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(banner)
	hint = UiStyle.label("", 18, UiStyle.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(hint)

	pile_status = UiStyle.label("", 18)
	pile_status.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	pile_status.position = Vector2(-400, -120)
	pile_status.size = Vector2(800, 30)
	pile_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.add_child(pile_status)

	toast = UiStyle.label("", 22, Color(1, 0.4, 0.3))
	toast.set_anchors_preset(Control.PRESET_CENTER)
	toast.position = Vector2(-400, 60)
	toast.size = Vector2(800, 40)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.modulate.a = 0.0
	hud.add_child(toast)

	players_box = VBoxContainer.new()
	players_box.position = Vector2(16, 16)
	players_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(players_box)

	log_box = VBoxContainer.new()
	log_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	log_box.position = Vector2(16, -230)
	log_box.size = Vector2(520, 210)
	log_box.alignment = BoxContainer.ALIGNMENT_END
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(log_box)

	var buttons := VBoxContainer.new()
	buttons.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	buttons.position = Vector2(-236, -200)
	buttons.size = Vector2(220, 180)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(buttons)
	skip_btn = UiStyle.button("SKIP PEEK", func(): Run.send_action("skip"))
	buttons.add_child(skip_btn)
	cambio_btn = UiStyle.button("CAMBIO!", _on_cambio_pressed, 26)
	cambio_btn.add_theme_color_override("font_color", Color(1, 0.35, 0.25))
	buttons.add_child(cambio_btn)
	leave_btn = UiStyle.button("SAVE & QUIT", func(): Run.quit_to_menu(), 14)
	buttons.add_child(leave_btn)

	# Run status, charms and usable items.
	run_panel = PanelContainer.new()
	run_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	run_panel.position = Vector2(-316, 14)
	run_panel.custom_minimum_size = Vector2(300, 0)
	hud.add_child(run_panel)
	run_rows = VBoxContainer.new()
	run_rows.add_theme_constant_override("separation", 4)
	run_panel.add_child(run_rows)

	end_panel = PanelContainer.new()
	end_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	end_panel.position = Vector2(-470, -190)
	end_panel.custom_minimum_size = Vector2(440, 0)
	end_panel.visible = false
	hud.add_child(end_panel)
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 10)
	end_panel.add_child(ev)
	end_title = UiStyle.label("ROUND OVER", 30, UiStyle.ACCENT)
	end_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ev.add_child(end_title)
	end_rows = VBoxContainer.new()
	ev.add_child(end_rows)
	end_buttons = HBoxContainer.new()
	end_buttons.add_theme_constant_override("separation", 8)
	ev.add_child(end_buttons)


func _update_hud() -> void:
	var cur_name: String = view.seats[view.current].name if view.current < n else ""
	var my: Dictionary = view.seats[me]
	match view.phase:
		G.Phase.PEEK:
			if my.peeks_left > 0:
				banner.text = "MEMORISE YOUR CARDS"
				hint.text = "Click %d more of your cards to peek. Remember them - they won't be shown again." % my.peeks_left
			else:
				banner.text = "WAITING FOR THE OTHERS..."
				hint.text = ""
		G.Phase.PLAY:
			banner.text = "YOUR TURN" if view.current == me else "%s'S TURN" % cur_name.to_upper()
			if view.cambio_caller != -1:
				banner.text += "  -  LAST ROUND"
			banner.add_theme_color_override("font_color", Color(1, 0.4, 0.3) if view.current == me else UiStyle.TEXT)
			hint.text = _hint_text(cur_name)
		G.Phase.ENDED:
			banner.text = "ROUND OVER"
			hint.text = view.end_reason
	if view.phase == G.Phase.PLAY and view.discard_count > 0:
		var owner: int = view.get("match_owner", -1)
		if view.match_open and owner == me:
			pile_status.text = "YOUR PILE - slam more cards of the same rank! Others are locked out until the next discard."
			pile_status.add_theme_color_override("font_color", UiStyle.GOOD)
		elif view.match_open and owner != -1:
			pile_status.text = "%s CLAIMED THE PILE - locked until the next discard" % str(view.seats[owner].name).to_upper()
			pile_status.add_theme_color_override("font_color", UiStyle.DIM)
		elif view.match_open:
			pile_status.text = "PILE OPEN - same rank? click that card (any hand) to slam it down. Wrong = penalty card."
			pile_status.add_theme_color_override("font_color", Color(1, 0.45, 0.35))
		else:
			pile_status.text = "PILE LOCKED until the next discard"
			pile_status.add_theme_color_override("font_color", UiStyle.DIM)
	else:
		pile_status.text = ""
	cambio_btn.disabled = not _can_cambio()
	cambio_btn.visible = view.phase == G.Phase.PLAY
	skip_btn.visible = view.phase == G.Phase.PLAY and view.current == me \
		and view.turn_state in [G.Turn.PEEK_OWN, G.Turn.PEEK_OTHER, G.Turn.SWAP_OWN, G.Turn.SWAP_OTHER]

	for c in players_box.get_children():
		c.queue_free()
	players_box.add_child(UiStyle.label("DECK %d" % view.deck_count, 16, UiStyle.DIM))
	var tl: int = my.get("turns_left", -1)
	if tl >= 0 and view.phase != G.Phase.ENDED:
		players_box.add_child(UiStyle.label("TURNS LEFT %d" % tl, 18, Color(1, 0.45, 0.35) if tl <= 2 else UiStyle.ACCENT))
	var total_label: String = _run().get("total_label", "total")
	for s in n:
		var seat: Dictionary = view.seats[s]
		var count := 0
		for id in seat.hand:
			if id != null:
				count += 1
		var marker := "> " if view.phase == G.Phase.PLAY and view.current == s else "  "
		var text := "%s%s  [%d cards]" % [marker, seat.name + (" (you)" if s == me else ""), count]
		if total_label != "":
			text += "  %s %d" % [total_label, seat.get("total", 0)]
		if view.cambio_caller == s:
			text += "  CAMBIO"
		if not seat.active:
			text += "  (left)"
		players_box.add_child(UiStyle.label(text, 16, Color(1, 0.4, 0.3) if marker != "  " else UiStyle.TEXT))

	if view.phase == G.Phase.ENDED:
		_fill_end_panel()
	_update_run_panel()


func _run() -> Dictionary:
	return view.get("run", {})


func _update_run_panel() -> void:
	for c in run_rows.get_children():
		c.queue_free()
	var r := _run()
	if r.is_empty():
		return
	run_rows.add_child(UiStyle.label("STAGE %d  -  %s" % [r.stage, str(r.phase).to_upper()], 18, UiStyle.ACCENT))
	run_rows.add_child(UiStyle.label("LIVES %s   GOLD %d" % ["♥".repeat(maxi(0, r.lives)), r.gold], 16))
	var prog := UiStyle.label(r.progress, 14, UiStyle.DIM)
	prog.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prog.custom_minimum_size.x = 280
	run_rows.add_child(prog)
	if not r.charms.is_empty():
		var ch := UiStyle.label("CHARMS: " + ", ".join(r.charms), 14, Color(0.7, 0.8, 1.0))
		ch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ch.custom_minimum_size.x = 280
		run_rows.add_child(ch)
	var playing: bool = view.phase != G.Phase.ENDED
	for it in r.items:
		var idx: int = it.index
		var b := UiStyle.button("USE " + str(it.name).to_upper(), func(): _use_item(idx), 14)
		b.tooltip_text = it.desc
		b.disabled = not playing
		run_rows.add_child(b)


func _use_item(index: int) -> void:
	var err := Run.use_item(index)
	if err != "":
		show_toast(err)
	else:
		Sfx.play("flip")


func _hint_text(cur_name: String) -> String:
	if view.give_target >= 0:
		return "You took %s's card. Click one of YOUR cards to give them in return." % view.seats[view.give_target].name
	if view.current != me:
		match view.turn_state:
			G.Turn.HOLDING_DECK, G.Turn.HOLDING_DISCARD:
				return "%s is deciding what to do with their card..." % cur_name
			G.Turn.PEEK_OWN:
				return "%s is peeking at one of their cards." % cur_name
			G.Turn.PEEK_OTHER:
				return "%s is about to peek at someone's card..." % cur_name
			G.Turn.SWAP_OWN, G.Turn.SWAP_OTHER:
				return "%s played a Queen and may swap a card with someone..." % cur_name
		return "Waiting for %s." % cur_name
	match view.turn_state:
		G.Turn.AWAIT_DRAW:
			if view.cambio_caller == -1:
				if n == 1:
					return "Click the deck to draw or the pile to take its top card. Ring the bell to call CAMBIO - solo, that ends the game at once."
				return "Click the deck to draw, the pile to take its top card, or ring the bell to call CAMBIO."
			return "Click the deck to draw or the pile to take its top card."
		G.Turn.HOLDING_DECK:
			return "Click one of your cards to swap it, or click the pile to discard. (7: peek yours, 8: peek someone else's, Q: swap blind)"
		G.Turn.HOLDING_DISCARD:
			return "Cards from the pile must be kept: click one of your cards to swap."
		G.Turn.PEEK_OWN:
			return "7! Click one of your own cards to peek at it."
		G.Turn.PEEK_OTHER:
			return "8! Click another player's card to peek at it."
		G.Turn.SWAP_OWN:
			return "Q! Click one of your own cards to give away (or Skip)."
		G.Turn.SWAP_OTHER:
			return "Q! Now click another player's card to trade it for yours."
	return ""


func _fill_end_panel() -> void:
	end_title.text = "ROUND OVER\n" + view.end_reason
	for c in end_rows.get_children():
		c.queue_free()
	var total_label: String = _run().get("total_label", "total")
	var order: Array = range(n)
	order.sort_custom(func(a, b): return view.seats[a].score < view.seats[b].score)
	for s in order:
		var seat: Dictionary = view.seats[s]
		var won: bool = view.winners.has(s)
		var text := "%s %-16s %4s pts" % ["*" if won else " ", seat.name, str(seat.score)]
		if total_label != "":
			text += "   %s %d" % [total_label, seat.get("total", 0)]
		if not seat.active:
			text += " (left)"
		end_rows.add_child(UiStyle.label(text, 18, UiStyle.GOOD if won else UiStyle.TEXT))
	end_rows.add_child(UiStyle.label("Lowest score wins.", 14, UiStyle.DIM))
	for c in end_buttons.get_children():
		c.queue_free()
	var sm: Dictionary = _run().get("summary", {})
	if not sm.is_empty():
		end_title.text = str(sm.get("title", "ROUND OVER"))
		end_title.add_theme_color_override("font_color", UiStyle.GOOD if sm.get("passed", true) else Color(1, 0.4, 0.3))
		for line in sm.get("lines", []):
			var l := UiStyle.label(str(line), 15, UiStyle.TEXT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 400
			end_rows.add_child(l)
	end_buttons.add_child(UiStyle.button("CONTINUE", func(): Run.continue_after_game()))


func add_log(text: String) -> void:
	var l := UiStyle.label(text, 15, Color(0.75, 0.72, 0.65))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 520
	log_box.add_child(l)
	while log_box.get_child_count() > 7:
		var old := log_box.get_child(0)
		log_box.remove_child(old)
		old.queue_free()
	for i in log_box.get_child_count():
		var c: Label = log_box.get_child(i)
		c.modulate.a = 0.35 + 0.65 * float(i + 1) / log_box.get_child_count()


func show_toast(text: String) -> void:
	toast.text = text
	if _toast_tween:
		_toast_tween.kill()
	toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.8)
	_toast_tween.tween_property(toast, "modulate:a", 0.0, 0.6)


func _flash_banner(text: String) -> void:
	show_toast(text)
	toast.add_theme_color_override("font_color", Color(1, 0.3, 0.2))
