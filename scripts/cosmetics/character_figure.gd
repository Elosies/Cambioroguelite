class_name CharacterFigure
## Builds a seated figure for a loadout {character, hat}. Used by the table and
## the character menu preview so both always look the same.
##
## build() returns {root, head, head_rest, eye_mat}:
##   root      Node3D to place in the world (not yet added to a parent)
##   head      Node3D that may bob/turn (root itself if the character has none)
##   head_rest resting local position of head
##   eye_mat   StandardMaterial3D shared by every eye mesh (glow on turn)


static func build(look: Dictionary) -> Dictionary:
	look = CosmeticData.sanitize(look)
	var def := CosmeticData.character(look.character)
	var fig: Dictionary
	var path: String = def.get("scene", "")
	if path != "" and ResourceLoader.exists(path):
		fig = _from_scene(load(path).instantiate())
	else:
		fig = _default_figure()
	fig.head_rest = fig.head.position
	if look.hat != CosmeticData.NO_HAT:
		attach_hat(fig.anchor, look.hat, def)
	fig.erase("anchor")
	return fig


## Builds a figure straight from a scene path (used for bosses with their own model).
static func build_scene(path: String) -> Dictionary:
	if path == "" or not ResourceLoader.exists(path):
		return build({})
	var fig := _from_scene(load(path).instantiate())
	fig.head_rest = fig.head.position
	fig.erase("anchor")
	return fig


## Puts the hat `hat_id` on `anchor`. Returns the hat node, or null if it can't be built.
static func attach_hat(anchor: Node3D, hat_id: String, character_def: Dictionary = {}) -> Node3D:
	var h := CosmeticData.hat(hat_id)
	var path: String = h.get("scene", "")
	if path == "" or not ResourceLoader.exists(path):
		return null
	var node: Node3D = load(path).instantiate()
	node.name = "Hat"
	node.position = h.get("offset", Vector3.ZERO) + character_def.get("hat_offset", Vector3.ZERO)
	node.rotation = h.get("rotation", Vector3.ZERO)
	node.scale = Vector3.ONE * float(h.get("scale", 1.0)) * float(character_def.get("hat_scale", 1.0))
	anchor.add_child(node)
	return node


static func _eye_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.BLACK
	m.emission_enabled = true
	m.emission = Color(0.9, 0.9, 0.85)
	m.emission_energy_multiplier = 2.0
	return m


static func _from_scene(root: Node3D) -> Dictionary:
	var head: Node3D = root.find_child("Head", true, false)
	if head == null:
		head = root
	var anchor: Node3D = root.find_child("HatAnchor", true, false)
	if anchor == null:
		anchor = Node3D.new()
		anchor.name = "HatAnchor"
		anchor.position = Vector3(0, 0.2, 0) if head != root else Vector3(0, 0.95, 0)
		head.add_child(anchor)
	var eye_mat := _eye_material()
	for n in _eyes(root):
		n.material_override = eye_mat
	return {"root": root, "head": head, "anchor": anchor, "eye_mat": eye_mat}


static func _eyes(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D and node.is_in_group("eyes"):
		out.append(node)
	for c in node.get_children():
		out.append_array(_eyes(c))
	return out


## The original faceless shadow with glowing eyes and a grin.
static func _default_figure() -> Dictionary:
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.09, 0.085, 0.09)
	body_mat.roughness = 0.95
	body_mat.rim_enabled = true
	body_mat.rim = 1.0
	body_mat.rim_tint = 0.3
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.3
	cap.height = 1.2
	body.mesh = cap
	body.material_override = body_mat
	body.scale = Vector3(1.0, 1.0, 0.6)
	root.add_child(body)
	var head := Node3D.new()
	head.name = "Head"
	head.position.y = 0.55
	root.add_child(head)
	var skull := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.17
	sp.height = 0.36
	skull.mesh = sp
	skull.material_override = body_mat
	head.add_child(skull)
	var eye_mat := _eye_material()
	for side in [-1, 1]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.022
		em.height = 0.03
		eye.mesh = em
		eye.material_override = eye_mat
		eye.position = Vector3(side * 0.06, 0.03, -0.155)
		head.add_child(eye)
	var grin := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.12, 0.012, 0.01)
	grin.mesh = gm
	grin.material_override = eye_mat
	grin.position = Vector3(0, -0.06, -0.162)
	head.add_child(grin)
	var anchor := Node3D.new()
	anchor.name = "HatAnchor"
	anchor.position.y = 0.16
	head.add_child(anchor)
	return {"root": root, "head": head, "anchor": anchor, "eye_mat": eye_mat}
