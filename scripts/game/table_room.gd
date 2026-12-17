extends Node3D
class_name TableRoom
## The grimy back room: table, hanging lamp, fog, props. Purely visual.
## The table surface is at y = 0.

const TABLE_SIZE := Vector2(2.1, 2.1)

var lamp_pivot: Node3D
var spot: SpotLight3D
var bulb_mat: StandardMaterial3D
var red_light: OmniLight3D
var _t := 0.0
var _flicker := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_build_environment()
	_build_room()
	_build_table()
	_build_lamp()
	_build_props()


func _process(delta: float) -> void:
	_t += delta
	lamp_pivot.rotation.z = sin(_t * 0.7) * 0.035
	lamp_pivot.rotation.x = sin(_t * 0.43 + 1.3) * 0.025
	var energy := 6.5
	if _flicker > 0.0:
		_flicker -= delta
		energy *= 0.25 if fmod(_flicker, 0.12) < 0.06 else 0.9
	elif _rng.randf() < delta * 0.08:
		_flicker = _rng.randf_range(0.15, 0.5)
	spot.light_energy = energy
	bulb_mat.emission_energy_multiplier = energy * 0.6
	red_light.light_energy = 0.9 + sin(_t * 2.1) * 0.15


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.28, 0.35)
	env.ambient_light_energy = 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.8
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.045
	env.volumetric_fog_albedo = Color(0.75, 0.72, 0.68)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 12.0
	env.ssao_enabled = true
	env.ssao_intensity = 2.5
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.15
	env.adjustment_saturation = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _mat(color: Color, roughness: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _grime_mat(color: Color, scale: float, roughness: float = 0.95) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi()
	noise.frequency = 0.02
	noise.fractal_octaves = 5
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	var ramp := Gradient.new()
	ramp.set_color(0, color.darkened(0.55))
	ramp.set_color(1, color.lightened(0.1))
	tex.color_ramp = ramp
	var m := _mat(Color.WHITE, roughness)
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.uv1_scale = Vector3(scale, scale, scale)
	m.uv1_triplanar = true
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl(top: float, bottom: float, height: float, pos: Vector3, mat: Material, parent: Node3D = self, segs: int = 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segs
	mesh.rings = 1
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_room() -> void:
	_box(Vector3(10, 0.1, 10), Vector3(0, -0.83, 0), _grime_mat(Color(0.16, 0.15, 0.14), 0.5))
	var wall := _grime_mat(Color(0.2, 0.22, 0.2), 0.35)
	_box(Vector3(10, 4, 0.2), Vector3(0, 1.2, -4.0), wall)
	_box(Vector3(10, 4, 0.2), Vector3(0, 1.2, 4.0), wall)
	_box(Vector3(0.2, 4, 10), Vector3(-4.0, 1.2, 0), wall)
	_box(Vector3(0.2, 4, 10), Vector3(4.0, 1.2, 0), wall)
	_box(Vector3(10, 0.2, 10), Vector3(0, 3.2, 0), _mat(Color(0.05, 0.05, 0.05)))
	# Pipes along the back wall.
	var pipe := _mat(Color(0.25, 0.22, 0.18), 0.5, 0.6)
	for i in 3:
		var p := _cyl(0.04, 0.04, 9.0, Vector3(0, 2.3 + i * 0.16, -3.85), pipe)
		p.rotation.z = PI / 2
	# A barely visible door with a red exit light above it.
	_box(Vector3(1.0, 2.1, 0.08), Vector3(-1.6, 0.22, -3.88), _mat(Color(0.12, 0.1, 0.09), 0.7, 0.3))
	var sign_mat := _mat(Color(0.3, 0.02, 0.02))
	sign_mat.emission_enabled = true
	sign_mat.emission = Color(1.0, 0.08, 0.05)
	sign_mat.emission_energy_multiplier = 3.0
	_box(Vector3(0.4, 0.14, 0.06), Vector3(-1.6, 1.45, -3.84), sign_mat)
	red_light = OmniLight3D.new()
	red_light.light_color = Color(1.0, 0.15, 0.1)
	red_light.omni_range = 4.5
	red_light.position = Vector3(-1.6, 1.4, -3.5)
	add_child(red_light)
	# Cold fill so the far walls are not pure black.
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.35, 0.45, 0.7)
	fill.light_energy = 0.25
	fill.omni_range = 7.0
	fill.position = Vector3(2.5, 2.4, 2.5)
	add_child(fill)


func _build_table() -> void:
	var felt := _grime_mat(Color(0.12, 0.26, 0.18), 1.5)
	_box(Vector3(TABLE_SIZE.x, 0.05, TABLE_SIZE.y), Vector3(0, -0.025, 0), felt)
	var wood := _grime_mat(Color(0.22, 0.12, 0.07), 2.0, 0.7)
	var half := TABLE_SIZE / 2.0
	_box(Vector3(TABLE_SIZE.x + 0.16, 0.08, 0.08), Vector3(0, -0.01, half.y + 0.04), wood)
	_box(Vector3(TABLE_SIZE.x + 0.16, 0.08, 0.08), Vector3(0, -0.01, -half.y - 0.04), wood)
	_box(Vector3(0.08, 0.08, TABLE_SIZE.y), Vector3(half.x + 0.04, -0.01, 0), wood)
	_box(Vector3(0.08, 0.08, TABLE_SIZE.y), Vector3(-half.x - 0.04, -0.01, 0), wood)
	_box(Vector3(TABLE_SIZE.x, 0.06, TABLE_SIZE.y), Vector3(0, -0.08, 0), wood)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_box(Vector3(0.1, 0.72, 0.1), Vector3(sx * (half.x - 0.12), -0.46, sz * (half.y - 0.12)), wood)


func _build_lamp() -> void:
	lamp_pivot = Node3D.new()
	lamp_pivot.position = Vector3(0, 3.1, 0)
	add_child(lamp_pivot)
	var metal := _mat(Color(0.08, 0.12, 0.09), 0.45, 0.7)
	_cyl(0.006, 0.006, 1.55, Vector3(0, -0.78, 0), _mat(Color(0.02, 0.02, 0.02)), lamp_pivot, 6)
	var shade := _cyl(0.07, 0.36, 0.24, Vector3(0, -1.66, 0), metal, lamp_pivot, 24)
	shade.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	(shade.mesh as CylinderMesh).cap_bottom = false
	(shade.mesh as CylinderMesh).cap_top = false
	bulb_mat = _mat(Color(1, 0.9, 0.7))
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.85, 0.6)
	var bulb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.06
	sphere.height = 0.12
	bulb.mesh = sphere
	bulb.material_override = bulb_mat
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulb.position = Vector3(0, -1.74, 0)
	lamp_pivot.add_child(bulb)
	spot = SpotLight3D.new()
	spot.position = Vector3(0, -1.72, 0)
	spot.rotation.x = -PI / 2
	spot.light_color = Color(1.0, 0.88, 0.7)
	spot.spot_range = 4.0
	spot.spot_angle = 52.0
	spot.spot_angle_attenuation = 0.6
	spot.shadow_enabled = true
	spot.light_volumetric_fog_energy = 1.6
	lamp_pivot.add_child(spot)


func _build_props() -> void:
	# Ashtray with a smouldering cigarette.
	var glass := _mat(Color(0.3, 0.32, 0.3), 0.2, 0.1)
	var tray_pos := Vector3(-0.78, 0, 0.78)
	_cyl(0.075, 0.065, 0.03, tray_pos + Vector3(0, 0.015, 0), glass)
	var cig := _cyl(0.005, 0.005, 0.09, tray_pos + Vector3(0.04, 0.035, 0.0), _mat(Color(0.85, 0.82, 0.75)))
	cig.rotation = Vector3(0.0, 0.6, PI / 2 - 0.15)
	var ember := _mat(Color(1, 0.3, 0.05))
	ember.emission_enabled = true
	ember.emission = Color(1.0, 0.25, 0.02)
	ember.emission_energy_multiplier = 4.0
	_cyl(0.0055, 0.0055, 0.008, tray_pos + Vector3(0.082, 0.042, -0.028), ember).rotation = cig.rotation
	# Bottle and a glass.
	var bottle := _mat(Color(0.1, 0.2, 0.08), 0.15, 0.2)
	var bpos := Vector3(0.82, 0, -0.8)
	_cyl(0.045, 0.045, 0.2, bpos + Vector3(0, 0.1, 0), bottle)
	_cyl(0.014, 0.04, 0.08, bpos + Vector3(0, 0.24, 0), bottle)
	_cyl(0.036, 0.03, 0.08, Vector3(0.68, 0.04, -0.86), glass)
	# A few chips.
	var chip_colors := [Color(0.5, 0.05, 0.05), Color(0.08, 0.08, 0.1), Color(0.6, 0.55, 0.45)]
	for i in 7:
		var c := _cyl(0.022, 0.022, 0.008, Vector3(-0.82 + _rng.randf_range(-0.05, 0.05), 0.004 + (i % 4) * 0.008, -0.78 + _rng.randf_range(-0.05, 0.05)), _mat(chip_colors[i % 3], 0.6), self, 12)
		c.rotation.y = _rng.randf() * TAU
