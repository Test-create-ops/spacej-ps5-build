extends Node3D
## Space-J Obby synthwave in prima persona. Nessun personaggio, nessun HUD:
## solo camera FPS, WASD/mouse, salto con Spazio, ESC torna al menu.
## Percorso obby a tappe: piattaforme, rampe, muri, ostacoli, trave,
## piattaforme mobili, pilastri, scale, partenza e traguardo.
## I cerchi neon sono i checkpoint: cadendo si riparte dall'ultimo toccato.

const OBBY_MUSIC: AudioStreamMP3 = preload("res://assets/audio/obby_synthwave.mp3")
const SAVE_PATH := "user://checkpoint.cfg"
const NIGHT := Color8(11, 6, 38)
const PINK := Color8(255, 45, 149)
const VIOLET := Color8(138, 43, 226)
const CYAN := Color(0.15, 0.90, 1.0)
const YELLOW := Color(1.0, 0.85, 0.25)
const ORANGE := Color(1.0, 0.45, 0.15)
const BODY_A := Color(0.16, 0.06, 0.40)
const BODY_B := Color(0.24, 0.07, 0.48)
const TOP_A := Color(0.34, 0.10, 0.58)
const TOP_B := Color(0.45, 0.10, 0.55)

var _player: CharacterBody3D
var _head: Node3D
var _camera: Camera3D
var _yaw := 0.0
var _pitch := -0.05
var _demo := false
var _demo_time := 0.0
var _wp := 0
var _wp_timer := 0.0
var _coyote := 0.0
var _jump_buffer := 0.0
var _bob_time := 0.0
var _land_dip := 0.0
var _was_on_floor := true
var _fall_speed := 0.0
var _respawn := Vector3(0, 1.2, 12)
var _respawn_yaw := 0.0
var _respawn_wp := 0
var _checkpoints: Array = []  # {pos:Vector3, ring:MeshInstance3D, wp:int, done:bool}
var _movers: Array = []       # {body, base, amp, speed, phase}
var _spinners: Array = []     # {body, speed}
var _hazard_pulse: Array = [] # {node, base_scale, phase, speed} VFX ostacoli
var _decor: Array = []        # {node, speed, base_y, phase}
var _finish_particles: CPUParticles3D
var _finished := false
var _checkpoint_index := 0
var _completed_saved := false
var _mat_cache := {}
# VFX obby: particelle neon, scia di velocita', burst salto/atterraggio/
# respawn/checkpoint e ingresso continuo dalla fine del tunnel.
var _trail: CPUParticles3D
var _entry_time := -1.0
var _entry_from := Vector3.ZERO
var _entry_to := Vector3.ZERO
var _entry_streaks: ColorRect
var _entry_flash: ColorRect
var _flash_time := 1.0
var _time := 0.0
# Controlli touch Android: joystick virtuale, trascina per guardare,
# pulsante salto e pulsante menu. Nessun HUD extra oltre ai controlli.
var _touch_move := Vector2.ZERO
var _touch_jump := false
var _joy_touch := -1
var _look_touch := -1
var _joy_center := Vector2.ZERO
var _joy_base: Panel
var _joy_knob: Panel

const WAYPOINTS := [
	Vector3(0, 1, 4), Vector3(0, 1.4, -2), Vector3(-3.5, 2, -9.5),
	Vector3(3.5, 2.6, -17), Vector3(0, 3.2, -24.5), Vector3(0, 4.5, -34),
	Vector3(0, 6.8, -44), Vector3(0, 7, -55), Vector3(0, 7.2, -64),
	Vector3(0, 7.6, -71), Vector3(0, 8, -78), Vector3(0, 8.2, -85),
	Vector3(-2.5, 9, -91), Vector3(0, 9.8, -96), Vector3(2.5, 10.6, -101),
	Vector3(0, 11, -107), Vector3(0, 12.5, -117), Vector3(0, 14, -127),
	Vector3(4, 14.4, -135), Vector3(-4, 14.8, -142), Vector3(4, 15.2, -149),
	Vector3(0, 15.6, -157), Vector3(0, 13, -168), Vector3(0, 12, -176),
	Vector3(-3, 12.4, -183), Vector3(3, 12.8, -190), Vector3(0, 13.2, -198),
]

# ---------------------------------------------------------------- materiali
func _mat(color: Color, energy := 0.55) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color.to_html(), energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.55
	m.metallic = 0.15
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	if color.a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_cache[key] = m
	return m

func _mesh(parent: Node, mesh: Mesh, pos: Vector3, color: Color,
		rot := Vector3.ZERO, energy := 0.55, scale := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mesh.material = _mat(color, energy)
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scale
	parent.add_child(mi)
	return mi

func _box(parent: Node, pos: Vector3, size: Vector3, color: Color,
		rot := Vector3.ZERO, collide := true, energy := 0.55) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := _mesh(parent, mesh, pos, color, rot, energy)
	if collide:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		body.position = pos
		body.rotation_degrees = rot
		parent.add_child(body)
	return mi

func _cyl(parent: Node, pos: Vector3, radius: float, height: float, color: Color,
		rot := Vector3.ZERO, collide := false, energy := 0.55) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	var mi := _mesh(parent, mesh, pos, color, rot, energy)
	if collide:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = radius
		cyl.height = height
		shape.shape = cyl
		body.add_child(shape)
		body.position = pos
		body.rotation_degrees = rot
		parent.add_child(body)
	return mi

func _ring(parent: Node, pos: Vector3, radius: float, tube: float, color: Color,
		rot := Vector3.ZERO, energy := 1.8) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - tube
	mesh.outer_radius = radius + tube
	mesh.rings = 40
	mesh.ring_segments = 10
	return _mesh(parent, mesh, pos, color, rot, energy)

## VFX ostacoli: sfera neon pulsante (solo visiva, nessuna collisione).
func _glow_orb(parent: Node, pos: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 18
	mesh.rings = 12
	var mi := _mesh(parent, mesh, pos, color, Vector3.ZERO, 2.6)
	_hazard_pulse.append({"node": mi, "base_scale": mi.scale,
		"phase": pos.x * 1.7 + pos.z * 0.9, "speed": 4.2})
	return mi

## Emettitore neon continuo per ostacoli (propulsori, scie della barra).
func _obstacle_emitter(parent: Node, pos: Vector3, color: Color,
		dir: Vector3, amount: int, life: float, speed: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = true
	p.direction = dir
	p.spread = 26.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = speed * 0.55
	p.initial_velocity_max = speed
	p.damping_min = 1.0
	p.damping_max = 2.2
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.35
	p.color = color
	p.color_ramp = _ramp_colors(color, color)
	p.mesh = _particle_mesh(0.05)
	parent.add_child(p)
	return p

# ---------------------------------------------------------------- modelli
## Piattaforma obby: corpo, piano superiore, bordi neon, isola fluttuante sotto.
func _plat(x: float, top: float, z: float, sx: float, sz: float, trim: Color,
		alt := false, beam := false) -> void:
	var body_col := BODY_B if alt else BODY_A
	var top_col := TOP_B if alt else TOP_A
	_box(self, Vector3(x, top - 0.55, z), Vector3(sx, 1.1, sz), body_col, Vector3.ZERO, true, 0.5)
	_box(self, Vector3(x, top + 0.02, z), Vector3(sx - 0.35, 0.08, sz - 0.35),
		top_col, Vector3.ZERO, false, 0.75)
	var hx := sx * 0.5
	var hz := sz * 0.5
	_box(self, Vector3(x, top + 0.05, z - hz), Vector3(sx, 0.10, 0.16), trim, Vector3.ZERO, false, 1.9)
	_box(self, Vector3(x, top + 0.05, z + hz), Vector3(sx, 0.10, 0.16), trim, Vector3.ZERO, false, 1.9)
	_box(self, Vector3(x - hx, top + 0.05, z), Vector3(0.16, 0.10, sz), trim, Vector3.ZERO, false, 1.9)
	_box(self, Vector3(x + hx, top + 0.05, z), Vector3(0.16, 0.10, sz), trim, Vector3.ZERO, false, 1.9)
	for cx in [-hx, hx]:
		for cz in [-hz, hz]:
			_box(self, Vector3(x + cx, top + 0.16, z + cz), Vector3(0.22, 0.22, 0.22),
				trim, Vector3(0, 45, 0), false, 2.0)
	# Puntale dell'isola fluttuante.
	var prism := PrismMesh.new()
	prism.size = Vector3(sx * 0.72, 2.6, sz * 0.72)
	_mesh(self, prism, Vector3(x, top - 2.35, z), Color(0.10, 0.03, 0.30),
		Vector3(0, 0, 180), 0.35)
	if beam:
		# Trave stretta: linea guida tratteggiata al centro, chiglia
		# inferiore lunga, tiranti diagonali e sfere neon alle estremita'.
		# Solo visivo: la collisione resta quella della piattaforma.
		var dashes := int(sz / 1.2)
		for i in dashes:
			var zz := z - sz * 0.5 + 0.7 + float(i) * 1.2
			_box(self, Vector3(x, top + 0.075, zz), Vector3(0.20, 0.045, 0.62),
				PINK if i % 2 == 0 else CYAN, Vector3.ZERO, false, 2.2)
		var keel := PrismMesh.new()
		keel.size = Vector3(sx * 0.55, 1.7, sz * 0.92)
		_mesh(self, keel, Vector3(x, top - 1.85, z), Color(0.12, 0.03, 0.34),
			Vector3(0, 0, 180), 0.45)
		for i in 5:
			var zz2 := z - sz * 0.38 + float(i) * sz * 0.19
			for side in [-1.0, 1.0]:
				_box(self, Vector3(x + side * sx * 0.34, top - 1.15, zz2),
					Vector3(0.10, 1.55, 0.10), trim,
					Vector3(0, 0, side * 32.0), false, 1.5)
		_glow_orb(self, Vector3(x, top + 0.34, z - hz), 0.17, trim)
		_glow_orb(self, Vector3(x, top + 0.34, z + hz), 0.17, PINK)

func _ramp(x: float, top_mid: float, z: float, width: float, length: float,
		angle: float, trim: Color) -> void:
	_box(self, Vector3(x, top_mid - 0.3, z), Vector3(width, 0.6, length),
		BODY_A, Vector3(angle, 0, 0), true, 0.5)
	for side in [-1.0, 1.0]:
		_box(self, Vector3(x + side * width * 0.5, top_mid - 0.05, z),
			Vector3(0.16, 0.16, length), trim, Vector3(angle, 0, 0), false, 1.9)
	# Strisce neon trasversali sulla rampa.
	var rad := deg_to_rad(angle)
	for i in 5:
		var f := -0.4 + float(i) * 0.2
		var lz := f * length
		_box(self, Vector3(x, top_mid + 0.04 - sin(rad) * lz, z + cos(rad) * lz),
			Vector3(width - 0.5, 0.07, 0.18), trim, Vector3(angle, 0, 0), false, 1.4)

func _wall(x: float, base_top: float, z: float, sx: float, height: float,
		sz: float, color: Color) -> void:
	# Collisione invariata: un solo box sx x height x sz.
	_box(self, Vector3(x, base_top + height * 0.5, z), Vector3(sx, height, sz),
		color, Vector3.ZERO, true, 0.55)
	_box(self, Vector3(x, base_top + height + 0.05, z), Vector3(sx + 0.1, 0.10, sz + 0.1),
		CYAN, Vector3.ZERO, false, 1.9)
	# Pannelli incassati, binari neon orizzontali e chevron hazard su
	# entrambe le facce; sfere pulsanti agli angoli superiori.
	for face in [-1.0, 1.0]:
		var fx: float = x + face * (sx * 0.5 + 0.035)
		_box(self, Vector3(fx, base_top + height * 0.5, z),
			Vector3(0.07, height * 0.66, sz * 0.86), BODY_A, Vector3.ZERO, false, 0.7)
		for fy in [0.16, 0.84]:
			_box(self, Vector3(fx, base_top + height * fy, z),
				Vector3(0.09, 0.09, sz * 0.92), CYAN, Vector3.ZERO, false, 1.9)
		var chevrons := maxi(3, int(sz / 1.1))
		for i in chevrons:
			var cz := z - sz * 0.42 + sz * 0.84 * float(i) / float(maxi(1, chevrons - 1))
			_box(self, Vector3(fx, base_top + height * 0.5, cz),
				Vector3(0.09, height * 0.42, 0.16),
				YELLOW if i % 2 == 0 else PINK, Vector3(38.0, 0, 0), false, 1.7)
	var n := maxi(2, int(sz / 1.6))
	for i in n:
		var zz := z - sz * 0.5 + sz * (float(i) + 0.5) / float(n)
		_box(self, Vector3(x, base_top + height * 0.5, zz),
			Vector3(sx + 0.08, height * 0.82, 0.10), PINK, Vector3.ZERO, false, 1.2)
	for cz in [z - sz * 0.5, z + sz * 0.5]:
		_glow_orb(self, Vector3(x, base_top + height + 0.30, cz), 0.16, PINK)

func _barrier(x: float, base_top: float, z: float, width: float) -> void:
	# Collisioni invariate: due pali + barra superiore da saltare.
	for side in [-1.0, 1.0]:
		var px: float = x + side * width * 0.5
		_box(self, Vector3(px, base_top + 0.55, z),
			Vector3(0.18, 1.1, 0.18), VIOLET, Vector3.ZERO, true, 0.9)
		# Base a piede, striscia luminosa sul palo, anelli e sfera pulsante.
		_box(self, Vector3(px, base_top + 0.07, z), Vector3(0.52, 0.14, 0.52),
			BODY_B, Vector3.ZERO, false, 0.8)
		_box(self, Vector3(px, base_top + 0.14, z), Vector3(0.58, 0.06, 0.58),
			CYAN, Vector3.ZERO, false, 1.9)
		_box(self, Vector3(px, base_top + 0.55, z - 0.115),
			Vector3(0.07, 0.92, 0.05), CYAN, Vector3.ZERO, false, 2.0)
		_ring(self, Vector3(px, base_top + 0.86, z), 0.24, 0.04, PINK,
			Vector3.ZERO, 1.9)
		_box(self, Vector3(px, base_top + 1.18, z),
			Vector3(0.30, 0.30, 0.30), CYAN, Vector3(0, 45, 0), false, 2.0)
		_glow_orb(self, Vector3(px, base_top + 1.48, z), 0.15, YELLOW)
	_box(self, Vector3(x, base_top + 1.02, z), Vector3(width + 0.25, 0.20, 0.20),
		PINK, Vector3.ZERO, true, 2.0)
	# Strisce hazard diagonali giallo/notte su entrambe le facce della barra.
	var stripes := maxi(5, int(width / 0.72))
	for i in stripes:
		var sxp := x - width * 0.46 + width * 0.92 * float(i) / float(maxi(1, stripes - 1))
		for face in [-1.0, 1.0]:
			_box(self, Vector3(sxp, base_top + 1.02, z + face * 0.125),
				Vector3(0.34, 0.13, 0.045),
				YELLOW if i % 2 == 0 else NIGHT, Vector3(0, 0, 42.0), false, 1.8)
	_box(self, Vector3(x, base_top + 0.52, z), Vector3(width + 0.25, 0.11, 0.11),
		CYAN, Vector3.ZERO, false, 1.6)
	# Pendagli neon sotto la barra bassa (solo visivi, non bloccano il salto).
	for i in 3:
		var hx := x + (float(i) - 1.0) * width * 0.30
		_box(self, Vector3(hx, base_top + 0.40, z), Vector3(0.05, 0.20, 0.05),
			VIOLET, Vector3.ZERO, false, 1.2)
		_glow_orb(self, Vector3(hx, base_top + 0.26, z), 0.10,
			PINK if i % 2 == 0 else CYAN)

func _pillar(x: float, base_top: float, z: float, top: float, color: Color,
		radius := 1.15) -> void:
	var h := top - base_top
	# Collisione invariata: cilindro radius x h.
	_cyl(self, Vector3(x, base_top + h * 0.5, z), radius, h, color,
		Vector3.ZERO, true, 0.55)
	# Segmenti ad anello, strisce verticali luminose e base neon.
	for i in 3:
		var fy := 0.24 + float(i) * 0.26
		_ring(self, Vector3(x, base_top + h * fy, z), radius + 0.10, 0.055,
			CYAN if i % 2 == 0 else PINK, Vector3.ZERO, 1.9)
	for i in 4:
		var ang := TAU * float(i) / 4.0 + PI * 0.25
		_box(self, Vector3(x + cos(ang) * (radius + 0.03), base_top + h * 0.5,
			z + sin(ang) * (radius + 0.03)), Vector3(0.09, h * 0.88, 0.09),
			YELLOW, Vector3.ZERO, false, 1.5)
	_ring(self, Vector3(x, base_top + 0.10, z), radius + 0.30, 0.06,
		PINK, Vector3.ZERO, 1.9)
	# Piano di atterraggio: disco, anello guida e centro luminoso piatto.
	_cyl(self, Vector3(x, top + 0.03, z), radius + 0.12, 0.12, YELLOW,
		Vector3.ZERO, false, 1.7)
	_ring(self, Vector3(x, top + 0.11, z), radius * 0.62, 0.045,
		CYAN, Vector3.ZERO, 2.1)
	_cyl(self, Vector3(x, top + 0.105, z), 0.20, 0.05, PINK,
		Vector3.ZERO, false, 2.2)

func _arch(x: float, base_top: float, z: float, width: float, height: float,
		color: Color) -> void:
	for side in [-1.0, 1.0]:
		_box(self, Vector3(x + side * width * 0.5, base_top + height * 0.5, z),
			Vector3(0.4, height, 0.4), color, Vector3.ZERO, true, 1.2)
		_box(self, Vector3(x + side * width * 0.5, base_top + height + 0.25, z),
			Vector3(0.55, 0.55, 0.55), color, Vector3(0, 45, 0), false, 2.0)
	_box(self, Vector3(x, base_top + height, z), Vector3(width + 0.5, 0.4, 0.4),
		color, Vector3.ZERO, false, 1.9)
	_ring(self, Vector3(x, base_top + height - 1.15, z), 0.85, 0.09, color,
		Vector3(90, 0, 0), 2.0)

func _stairs(x: float, base_top: float, z: float, steps: int, rise: float,
		run: float, width: float) -> void:
	for i in steps:
		var top := base_top + rise * float(i + 1)
		var zz := z - run * float(i)
		_box(self, Vector3(x, top - 0.5, zz), Vector3(width, 1.0, run + 0.15),
			BODY_B if i % 2 else BODY_A, Vector3.ZERO, true, 0.5)
		_box(self, Vector3(x, top + 0.03, zz - run * 0.5), Vector3(width, 0.09, 0.15),
			CYAN if i % 2 == 0 else PINK, Vector3.ZERO, false, 1.9)

## Checkpoint: cerchio neon sul piano + colonna di luce, nessun testo.
func _checkpoint(x: float, top: float, z: float, wp: int, color := CYAN) -> void:
	var ring := _ring(self, Vector3(x, top + 0.10, z), 1.55, 0.09, color,
		Vector3.ZERO, 2.2)
	var column := _cyl(self, Vector3(x, top + 2.5, z), 1.10, 5.0,
		Color(color.r, color.g, color.b, 0.07), Vector3.ZERO, false, 1.2)
	_checkpoints.append({"pos": Vector3(x, top + 1.2, z), "ring": ring,
		"column": column, "wp": wp, "done": false, "color": color})

## Piattaforma mobile laterale (corpo animato, ci si sta sopra).
func _mover(x: float, top: float, z: float, sx: float, sz: float, trim: Color,
		amp: float, speed: float, phase: float) -> void:
	# Binario guida statico che mostra tutto il percorso laterale (visivo).
	_box(self, Vector3(x, top - 1.42, z), Vector3(amp * 2.0 + sx, 0.10, 0.22),
		VIOLET, Vector3.ZERO, false, 1.1)
	_box(self, Vector3(x, top - 1.34, z), Vector3(amp * 2.0 + sx, 0.05, 0.08),
		trim, Vector3.ZERO, false, 2.0)
	for side in [-1.0, 1.0]:
		_glow_orb(self, Vector3(x + side * (amp + sx * 0.5), top - 1.30, z),
			0.16, trim)
	var body := AnimatableBody3D.new()
	body.position = Vector3(x, top - 0.55, z)
	add_child(body)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(sx, 1.1, sz)
	_mesh(body, mesh, Vector3.ZERO, BODY_B, Vector3.ZERO, 0.55)
	var top_mesh := BoxMesh.new()
	top_mesh.size = Vector3(sx - 0.35, 0.08, sz - 0.35)
	_mesh(body, top_mesh, Vector3(0, 0.57, 0), TOP_B, Vector3.ZERO, 0.8)
	for side in [-1.0, 1.0]:
		var edge := BoxMesh.new()
		edge.size = Vector3(sx, 0.10, 0.16)
		_mesh(body, edge, Vector3(0, 0.60, side * sz * 0.5), trim, Vector3.ZERO, 1.9)
		var edge2 := BoxMesh.new()
		edge2.size = Vector3(0.16, 0.10, sz)
		_mesh(body, edge2, Vector3(side * sx * 0.5, 0.60, 0), trim, Vector3.ZERO, 1.9)
	# Dettagli visivi mobili: chevron di direzione sul piano, gonna
	# laterale, puntale inferiore, propulsori con particelle e angoli neon.
	# Collisione invariata: box sx x 1.1 x sz.
	for i in 3:
		var cx := (float(i) - 1.0) * sx * 0.28
		for side in [-1.0, 1.0]:
			_box(body, Vector3(cx, 0.625, side * sz * 0.20),
				Vector3(0.62, 0.045, 0.16), YELLOW,
				Vector3(0, side * 38.0, 0), false, 1.9)
	for side in [-1.0, 1.0]:
		_box(body, Vector3(side * (sx * 0.5 + 0.04), 0.05, 0),
			Vector3(0.08, 0.62, sz * 0.82), trim, Vector3.ZERO, false, 1.3)
		_box(body, Vector3(0, 0.05, side * (sz * 0.5 + 0.04)),
			Vector3(sx * 0.82, 0.62, 0.08), trim, Vector3.ZERO, false, 1.3)
	var keel := PrismMesh.new()
	keel.size = Vector3(sx * 0.66, 1.5, sz * 0.66)
	_mesh(body, keel, Vector3(0, -1.25, 0), Color(0.12, 0.03, 0.34),
		Vector3(0, 0, 180), 0.45)
	for cx in [-sx * 0.32, sx * 0.32]:
		for cz in [-sz * 0.32, sz * 0.32]:
			_cyl(body, Vector3(cx, -0.72, cz), 0.20, 0.34, VIOLET,
				Vector3.ZERO, false, 1.0)
			_obstacle_emitter(body, Vector3(cx, -0.95, cz), trim,
				Vector3(0, -1, 0), 22, 0.55, 3.4)
	for cx in [-sx * 0.5, sx * 0.5]:
		for cz in [-sz * 0.5, sz * 0.5]:
			_glow_orb(body, Vector3(cx, 0.78, cz), 0.14, trim)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(sx, 1.1, sz)
	shape.shape = box
	body.add_child(shape)
	_movers.append({"body": body, "base": body.position, "amp": amp,
		"speed": speed, "phase": phase})

## Barra rotante da evitare/temporeggiare sopra una piattaforma.
func _spinner(x: float, base_top: float, z: float, length: float, speed: float) -> void:
	# Anello di pericolo a terra + tacche radiali: mostra il raggio spazzato.
	_ring(self, Vector3(x, base_top + 0.07, z), length * 0.5, 0.06,
		ORANGE, Vector3.ZERO, 2.0)
	_ring(self, Vector3(x, base_top + 0.07, z), length * 0.34, 0.04,
		PINK, Vector3.ZERO, 1.5)
	for i in 12:
		var ang := TAU * float(i) / 12.0
		_box(self, Vector3(x + cos(ang) * length * 0.5, base_top + 0.07,
			z + sin(ang) * length * 0.5), Vector3(0.42, 0.05, 0.13),
			YELLOW if i % 2 == 0 else ORANGE, Vector3(0, -rad_to_deg(ang), 0),
			false, 1.8)
	_cyl(self, Vector3(x, base_top + 0.55, z), 0.32, 1.1, VIOLET,
		Vector3.ZERO, true, 0.9)
	_ring(self, Vector3(x, base_top + 0.30, z), 0.46, 0.05, CYAN,
		Vector3.ZERO, 1.9)
	_ring(self, Vector3(x, base_top + 0.80, z), 0.46, 0.05, PINK,
		Vector3.ZERO, 1.9)
	_glow_orb(self, Vector3(x, base_top + 1.42, z), 0.20, ORANGE)
	var body := AnimatableBody3D.new()
	body.position = Vector3(x, base_top + 0.95, z)
	add_child(body)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(length, 0.34, 0.34)
	_mesh(body, mesh, Vector3.ZERO, PINK, Vector3.ZERO, 2.0)
	# Segmenti hazard lungo la barra, mozzo ad anelli, punte con scia neon.
	# Collisione invariata: box length x 0.34 x 0.34.
	var segments := 9
	for i in segments:
		var sxp := -length * 0.44 + length * 0.88 * float(i) / float(segments - 1)
		_box(body, Vector3(sxp, 0, 0), Vector3(0.34, 0.40, 0.40),
			YELLOW if i % 2 == 0 else NIGHT, Vector3.ZERO, false, 1.7)
	_ring(body, Vector3.ZERO, 0.52, 0.08, CYAN, Vector3.ZERO, 2.1)
	_ring(body, Vector3(0, 0.24, 0), 0.40, 0.06, YELLOW, Vector3.ZERO, 2.0)
	for side in [-1.0, 1.0]:
		var tip := BoxMesh.new()
		tip.size = Vector3(0.5, 0.5, 0.5)
		_mesh(body, tip, Vector3(side * length * 0.5, 0, 0), YELLOW,
			Vector3(0, 45, 0), 2.0)
		_glow_orb(body, Vector3(side * (length * 0.5 + 0.28), 0, 0), 0.19,
			ORANGE)
		var trail := _obstacle_emitter(body,
			Vector3(side * length * 0.5, 0, 0), ORANGE,
			Vector3(0, 0.25, 0), 40, 0.5, 1.1)
		trail.local_coords = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(length, 0.34, 0.34)
	shape.shape = box
	body.add_child(shape)
	_spinners.append({"body": body, "speed": speed})

# ---------------------------------------------------------------- sfondo
func _build_backdrop() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.05, 0.01, 0.24)
	sm.sky_horizon_color = Color(0.85, 0.16, 0.62)
	sm.sky_curve = 0.09
	sm.sky_energy_multiplier = 1.15
	sm.ground_bottom_color = Color(0.04, 0.0, 0.16)
	sm.ground_horizon_color = Color(0.55, 0.08, 0.48)
	sm.ground_curve = 0.08
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_color = Color(0.62, 0.40, 0.95)
	e.ambient_light_energy = 0.85
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.38
	e.glow_strength = 1.05
	e.glow_bloom = 0.12
	e.fog_enabled = true
	e.fog_light_color = Color(0.48, 0.10, 0.55)
	e.fog_density = 0.0026
	e.fog_sky_affect = 0.35
	env.environment = e
	add_child(env)
	var sun_light := DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-34, -28, 0)
	sun_light.light_color = Color(1.0, 0.62, 0.85)
	sun_light.light_energy = 1.15
	sun_light.shadow_enabled = false
	add_child(sun_light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 140, 0)
	fill.light_color = Color(0.35, 0.75, 1.0)
	fill.light_energy = 0.35
	add_child(fill)
	# Griglia neon infinita sotto il percorso (shader, si muove piano).
	var grid := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(340, 420)
	grid.mesh = plane
	grid.position = Vector3(0, -8, -100)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = abs(fract(wp.xz / 4.0 + vec2(0.0, TIME * 0.06)) - 0.5);
	float line = smoothstep(0.46, 0.5, max(g.x, g.y));
	float d = length(wp.xz - CAMERA_POSITION_WORLD.xz);
	float fade = exp(-d * 0.012);
	vec3 col = mix(vec3(1.0, 0.18, 0.59), vec3(0.15, 0.9, 1.0),
		clamp(0.5 + wp.x * 0.012, 0.0, 1.0));
	ALBEDO = mix(vec3(0.10, 0.01, 0.26), col * 1.6, line);
	ALPHA = clamp(0.25 + fade, 0.0, 1.0);
}
"""
	var gmat := ShaderMaterial.new()
	gmat.shader = sh
	grid.material_override = gmat
	add_child(grid)
	# Sole synthwave a strisce in fondo al percorso.
	var sun_mesh := SphereMesh.new()
	sun_mesh.radius = 24.0
	sun_mesh.height = 48.0
	sun_mesh.radial_segments = 48
	sun_mesh.rings = 24
	_mesh(self, sun_mesh, Vector3(0, 26, -272), Color(1.0, 0.62, 0.16),
		Vector3.ZERO, 1.55, Vector3(1, 1, 0.10))
	for i in 6:
		var y := 19.0 - float(i) * 2.8
		var w := 40.0 - float(i) * 1.6
		_box(self, Vector3(0, y, -269.5), Vector3(w, 0.55 + float(i) * 0.28, 0.4),
			Color(0.30, 0.03, 0.38), Vector3.ZERO, false, 0.5)
	# Montagne synthwave: fondo + due file laterali con creste neon.
	for i in 15:
		var x := -112.0 + float(i) * 16.0
		var h := 15.0 + fmod(float(i) * 7.7, 13.0)
		_mountain(Vector3(x, -8, -238), 19.0, h)
	for i in 13:
		var z := 16.0 - float(i) * 19.0
		var h1 := 10.0 + fmod(float(i) * 5.3, 9.0)
		var h2 := 10.0 + fmod(float(i) * 8.1 + 3.0, 9.0)
		_mountain(Vector3(-42, -8, z), 17.0, h1)
		_mountain(Vector3(42, -8, z - 9), 17.0, h2)
	# Stelle.
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.14
	star_mesh.height = 0.28
	star_mesh.radial_segments = 6
	star_mesh.rings = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = star_mesh
	mm.instance_count = 420
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261223
	for i in 420:
		var pos := Vector3(rng.randf_range(-150, 150), rng.randf_range(18, 95),
			rng.randf_range(-280, 40))
		var s := rng.randf_range(0.6, 2.2)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), pos))
		mm.set_instance_color(i, [Color(1, 1, 1), PINK, CYAN][i % 3])
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = mm
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.vertex_color_use_as_albedo = true
	stars.material_override = smat
	add_child(stars)
	# Cubi e anelli neon fluttuanti ai lati del percorso.
	for i in 16:
		var z := 6.0 - float(i) * 13.5
		var side := -1.0 if i % 2 == 0 else 1.0
		var col := PINK if i % 3 == 0 else (CYAN if i % 3 == 1 else VIOLET)
		var node: MeshInstance3D
		if i % 2 == 0:
			var cube := BoxMesh.new()
			cube.size = Vector3.ONE * rng.randf_range(0.8, 1.5)
			node = _mesh(self, cube, Vector3(side * rng.randf_range(9, 15),
				rng.randf_range(3, 17), z), col, Vector3(20, 35, 0), 1.5)
		else:
			node = _ring(self, Vector3(side * rng.randf_range(9, 15),
				rng.randf_range(3, 17), z), rng.randf_range(0.9, 1.6), 0.09, col,
				Vector3(15, 25, 0), 1.7)
		_decor.append({"node": node, "speed": rng.randf_range(0.4, 1.1) * side,
			"base_y": node.position.y, "phase": rng.randf_range(0, TAU)})

func _mountain(base: Vector3, width: float, height: float) -> void:
	var prism := PrismMesh.new()
	prism.size = Vector3(width, height, width * 0.62)
	_mesh(self, prism, base + Vector3(0, height * 0.5, 0),
		Color(0.11, 0.03, 0.34), Vector3.ZERO, 0.4)
	# Creste neon sulle due falde.
	var slope := rad_to_deg(atan2(height, width * 0.5))
	var ridge_len := sqrt(height * height + pow(width * 0.5, 2.0))
	for side in [-1.0, 1.0]:
		_box(self, base + Vector3(side * width * 0.25, height * 0.52, width * 0.20),
			Vector3(ridge_len, 0.13, 0.13), PINK if side < 0 else CYAN,
			Vector3(0, 0, side * slope), false, 1.5)

# ---------------------------------------------------------------- percorso
func _build_course() -> void:
	# PARTENZA
	_plat(0, 0, 10, 12, 14, PINK)
	_arch(0, 0, 4, 7, 5.5, CYAN)
	_checkpoint(0, 0, 12, 0, PINK)
	# Tappa 1: salti alternati in salita.
	_plat(0, 0.4, -2, 5, 5, CYAN)
	_plat(-3.5, 1.0, -9.5, 4.5, 4.5, PINK, true)
	_plat(3.5, 1.6, -17, 4.5, 4.5, CYAN)
	_plat(0, 2.2, -24.5, 7, 7, PINK, true)
	_checkpoint(0, 2.2, -22.5, 4)
	_barrier(0, 2.2, -26, 5.0)
	# Tappa 2: rampa, corridoio con muri e ostacolo.
	_ramp(0, 4.0, -34, 5.5, 12, 15.5, CYAN)
	_plat(0, 5.8, -44, 8, 9, PINK)
	_checkpoint(0, 5.8, -41.5, 6)
	_wall(-3.6, 5.8, -44, 0.5, 2.6, 9, VIOLET)
	_wall(3.6, 5.8, -44, 0.5, 2.6, 9, VIOLET)
	_barrier(0, 5.8, -46, 5.5)
	# Tappa 3: trave stretta.
	_plat(0, 6.0, -55, 1.5, 12, YELLOW, true, true)
	_plat(0, 6.2, -64, 7, 7, CYAN)
	_checkpoint(0, 6.2, -62, 8)
	# Tappa 4: piattaforme mobili.
	_mover(0, 6.6, -71, 4.2, 4.2, PINK, 3.4, 0.85, 0.0)
	_mover(0, 7.0, -78, 4.2, 4.2, CYAN, 3.4, 1.05, PI)
	_plat(0, 7.2, -85, 7, 7, PINK, true)
	_checkpoint(0, 7.2, -83, 11)
	# Tappa 5: pilastri in salita.
	_pillar(-2.5, 7.2, -91, 8.0, VIOLET)
	_pillar(0, 7.2, -96, 8.8, PINK)
	_pillar(2.5, 7.2, -101, 9.6, VIOLET)
	_plat(0, 10.0, -107, 7, 7, CYAN)
	_checkpoint(0, 10.0, -105, 15)
	# Tappa 6: scale e barra rotante.
	_stairs(0, 10.0, -112, 6, 0.5, 1.7, 5.0)
	_plat(0, 13.0, -127, 9, 9, PINK, true)
	_checkpoint(0, 13.0, -124, 17)
	_spinner(0, 13.0, -128.5, 7.6, 1.15)
	# Tappa 7: zig-zag.
	_plat(4, 13.4, -135, 5.5, 5.5, CYAN)
	_plat(-4, 13.8, -142, 5.5, 5.5, PINK, true)
	_wall(-4, 13.8, -142, 0.5, 2.2, 5.5, VIOLET)
	_plat(4, 14.2, -149, 5.5, 5.5, CYAN)
	_plat(0, 14.6, -157, 8, 8, PINK)
	_checkpoint(0, 14.6, -155, 21)
	_barrier(0, 14.6, -159.5, 5.5)
	# Tappa 8: rampa in discesa e salti piccoli.
	_ramp(0, 13.0, -168, 5.5, 12, -15.5, PINK)
	_plat(0, 11.0, -176, 5, 5, YELLOW, true)
	_plat(-3, 11.4, -183, 3.6, 3.6, PINK)
	_plat(3, 11.8, -190, 3.6, 3.6, CYAN, true)
	# TRAGUARDO
	_plat(0, 12.2, -198, 12, 12, YELLOW)
	_arch(0, 12.2, -194, 8, 6.5, YELLOW)
	_checkpoint(0, 12.2, -198, 26, YELLOW)
	_pillar(-5.2, 12.2, -201, 16.4, CYAN, 0.55)
	_pillar(5.2, 12.2, -201, 16.4, PINK, 0.55)
	_finish_particles = CPUParticles3D.new()
	_finish_particles.position = Vector3(0, 14.5, -198)
	_finish_particles.amount = 260
	_finish_particles.lifetime = 1.6
	_finish_particles.one_shot = true
	_finish_particles.explosiveness = 0.9
	_finish_particles.direction = Vector3(0, 1, 0)
	_finish_particles.spread = 55.0
	_finish_particles.gravity = Vector3(0, -7, 0)
	_finish_particles.initial_velocity_min = 6.0
	_finish_particles.initial_velocity_max = 13.0
	_finish_particles.scale_amount_min = 0.05
	_finish_particles.scale_amount_max = 0.12
	_finish_particles.color = YELLOW
	_finish_particles.emitting = false
	add_child(_finish_particles)

# ---------------------------------------------------------------- VFX
func _particle_mesh(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.emission_enabled = true
	m.emission = Color(1, 1, 1)
	m.emission_energy_multiplier = 2.2
	mesh.material = m
	return mesh

func _ramp_colors(a: Color, b: Color) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([a, Color(b.r, b.g, b.b, 0.0)])
	return g

## Burst neon una tantum (salto, atterraggio, respawn, checkpoint).
func _burst(pos: Vector3, color: Color, amount := 42, speed := 5.0,
		up := 0.85, life := 0.65) -> void:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.92
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.gravity = Vector3(0, -6.5, 0)
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	p.color = color
	p.color_ramp = _ramp_colors(color, color)
	p.mesh = _particle_mesh(0.055)
	# Schiaccia il burst in verticale per salto/atterraggio a terra.
	p.scale = Vector3(1.0, up, 1.0)
	add_child(p)
	p.restart()
	var tw := create_tween()
	tw.tween_interval(life + 0.25)
	tw.tween_callback(p.queue_free)

## Anello neon che si espande e svanisce (checkpoint, traguardo, respawn).
func _shock_ring(pos: Vector3, color: Color, max_radius := 3.4) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.92
	mesh.outer_radius = 1.0
	mesh.rings = 48
	mesh.ring_segments = 8
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, 0.95)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.6
	mesh.material = m
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.scale = Vector3(0.4, 1.0, 0.4)
	add_child(node)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(node, "scale", Vector3(max_radius, 1.0, max_radius), 0.7) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.7)
	tw.chain().tween_callback(node.queue_free)

## Particelle neon ambientali che salgono lungo tutto il percorso.
func _build_ambient_vfx() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19841223
	for i in 15:
		var z := 14.0 - float(i) * 15.0
		var p := CPUParticles3D.new()
		p.position = Vector3(0, 1.0 + float(i) * 0.75, z)
		p.amount = 46
		p.lifetime = 3.4
		p.preprocess = 3.4
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(9.0, 3.2, 7.0)
		p.direction = Vector3(0, 1, 0)
		p.spread = 24.0
		p.gravity = Vector3.ZERO
		p.initial_velocity_min = 0.55
		p.initial_velocity_max = 1.45
		p.scale_amount_min = 0.55
		p.scale_amount_max = 1.25
		var col := PINK if i % 3 == 0 else (CYAN if i % 3 == 1 else VIOLET.lightened(0.35))
		p.color = col
		p.color_ramp = _ramp_colors(Color(col.r, col.g, col.b, 0.0), col)
		# Il ramp sopra parte trasparente: correggi con fade in/out vero.
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
		g.colors = PackedColorArray([
			Color(col.r, col.g, col.b, 0.0), col, col,
			Color(col.r, col.g, col.b, 0.0)])
		p.color_ramp = g
		p.mesh = _particle_mesh(0.05)
		p.randomness = 0.85
		add_child(p)

## Scia neon dietro la camera quando si corre, si cade o si entra dal tunnel.
func _build_trail() -> void:
	_trail = CPUParticles3D.new()
	_trail.amount = 90
	_trail.lifetime = 0.5
	_trail.local_coords = false
	_trail.emitting = false
	_trail.position = Vector3(0, 0.15, 0.45)
	_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_trail.emission_sphere_radius = 0.34
	_trail.direction = Vector3(0, 0, 1)
	_trail.spread = 38.0
	_trail.gravity = Vector3(0, 1.6, 0)
	_trail.initial_velocity_min = 0.4
	_trail.initial_velocity_max = 1.4
	_trail.scale_amount_min = 0.7
	_trail.scale_amount_max = 1.6
	_trail.color = PINK
	_trail.color_ramp = _ramp_colors(CYAN, PINK)
	_trail.mesh = _particle_mesh(0.045)
	_player.add_child(_trail)

## Overlay streaks + flash: continuita' visiva tunnel -> obby e respawn.
func _build_entry_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	_entry_streaks = ColorRect.new()
	_entry_streaks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_entry_streaks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; uniform float intensity = 0.0; void fragment(){ vec2 c = UV - vec2(0.5, 0.5); float ang = atan(c.y, c.x); float r = length(c) * 2.0; float lines = smoothstep(0.75, 1.0, sin(ang * 90.0 + sin(ang * 13.0) * 4.0) * 0.5 + 0.5); float flow = fract(r * 1.6 - TIME * (2.0 + intensity * 14.0)); float dash = smoothstep(0.0, 0.25, flow) * smoothstep(0.75, 0.45, flow); vec3 col = mix(vec3(0.1, 0.9, 1.0), vec3(1.0, 0.2, 0.8), fract(ang / 6.2831 + 0.5)); COLOR = vec4(col, lines * dash * smoothstep(0.15, 0.95, r) * intensity * 0.85); }"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_entry_streaks.material = sm
	layer.add_child(_entry_streaks)
	_entry_flash = ColorRect.new()
	_entry_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_entry_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_entry_flash.color = Color(1.0, 0.75, 0.95, 0.0)
	layer.add_child(_entry_flash)

## Persistenza checkpoint: salva solo indice e completamento in user://.
## Al traguardo segna completato e azzera il checkpoint, cosi' la prossima
## partita riparte dall'inizio senza testi o HUD aggiunti.
func _save_checkpoint(index: int, completed: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("obby", "checkpoint", index)
	cfg.set_value("obby", "completed", completed)
	cfg.save(SAVE_PATH)

func _load_checkpoint_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	_completed_saved = bool(cfg.get_value("obby", "completed", false))
	var saved_index := int(cfg.get_value("obby", "checkpoint", 0))
	if _checkpoints.is_empty():
		return
	_checkpoint_index = clampi(saved_index, 0, maxi(0, _checkpoints.size() - 2))
	# Un salvataggio completato riparte sempre dall'inizio.
	if _completed_saved:
		_checkpoint_index = 0
	var cp: Dictionary = _checkpoints[_checkpoint_index]
	_respawn = cp["pos"]
	_respawn_yaw = 0.0
	_respawn_wp = int(cp["wp"])
	_wp = _respawn_wp
	for i in _checkpoint_index + 1:
		var done_cp: Dictionary = _checkpoints[i]
		done_cp["done"] = true
		(done_cp["ring"] as MeshInstance3D).mesh.material = _mat(YELLOW, 2.4)

## Chiamata dalla splash all'esplosione: la camera dell'obby parte indietro
## e in alto, stessa direzione del tunnel (-Z), e sfreccia fino alla
## partenza mentre streaks e flash si dissolvono nell'ambiente obby.
func begin_entry_transition() -> void:
	_entry_time = 0.0
	_entry_to = _respawn
	_entry_from = _entry_to + Vector3(0, 3.4, 22.0)
	_player.position = _entry_from
	_player.velocity = Vector3.ZERO
	_yaw = 0.0
	_pitch = -0.10
	_camera.fov = 112.0
	_camera.make_current()
	_flash_time = 0.0

# ---------------------------------------------------------------- giocatore
func _ready() -> void:
	_build_backdrop()
	_build_course()
	_load_checkpoint_save()
	_build_ambient_vfx()
	_player = CharacterBody3D.new()
	_player.floor_snap_length = 0.45
	_player.floor_max_angle = deg_to_rad(52.0)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.75
	shape.shape = capsule
	_player.add_child(shape)
	_head = Node3D.new()
	_head.position = Vector3(0, 0.72, 0)
	_player.add_child(_head)
	_camera = Camera3D.new()
	_camera.fov = 80.0
	_camera.far = 420.0
	_head.add_child(_camera)
	_player.position = _respawn
	add_child(_player)
	_build_trail()
	_build_entry_overlay()
	# Canzone dell'obby: originale, solo SF2 GeneralUser GS, in loop.
	var music := AudioStreamPlayer.new()
	var stream := OBBY_MUSIC.duplicate() as AudioStreamMP3
	stream.loop = true
	music.stream = stream
	music.volume_db = -7.0
	add_child(music)
	music.play()
	_demo = "demo" in OS.get_cmdline_user_args()
	if OS.has_feature("android") or DisplayServer.is_touchscreen_available():
		_build_touch_controls()
	elif not _demo:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _circle_panel(color: Color, border: Color) -> Panel:
	var panel := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(999)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel

func _build_touch_controls() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_joy_base = _circle_panel(Color(0.04, 0.02, 0.15, 0.45), Color(PINK, 0.8))
	_joy_base.size = Vector2(220, 220)
	_joy_base.position = Vector2(48, 452)
	layer.add_child(_joy_base)
	_joy_knob = _circle_panel(Color(PINK, 0.55), Color(CYAN, 0.9))
	_joy_knob.size = Vector2(92, 92)
	_joy_knob.position = _joy_base.position + Vector2(64, 64)
	layer.add_child(_joy_knob)
	var jump := Button.new()
	jump.text = "SALTA"
	jump.size = Vector2(190, 110)
	jump.position = Vector2(1042, 548)
	jump.add_theme_font_size_override("font_size", 34)
	jump.button_down.connect(func() -> void: _touch_jump = true)
	jump.button_up.connect(func() -> void: _touch_jump = false)
	layer.add_child(jump)
	var menu := Button.new()
	menu.text = "MENU"
	menu.size = Vector2(150, 76)
	menu.position = Vector2(1082, 36)
	menu.add_theme_font_size_override("font_size", 28)
	menu.pressed.connect(_go_menu)
	layer.add_child(menu)

func _go_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().set_meta("skip_intro", true)
	get_tree().change_scene_to_file("res://assets/pages/scenes/tscn/splash.tscn")

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if touch.position.x < 560.0 and touch.position.y > 330.0 and _joy_touch == -1:
				_joy_touch = touch.index
				_joy_center = Vector2(158, 562)
				_update_joystick(touch.position)
			elif _look_touch == -1 and touch.position.y > 130.0 and not (touch.position.x > 1000.0 and touch.position.y > 500.0):
				_look_touch = touch.index
		else:
			if touch.index == _joy_touch:
				_joy_touch = -1
				_touch_move = Vector2.ZERO
				if _joy_knob:
					_joy_knob.position = Vector2(112, 516)
			if touch.index == _look_touch:
				_look_touch = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _joy_touch:
			_update_joystick(drag.position)
		elif drag.index == _look_touch:
			_yaw -= drag.relative.x * 0.0045
			_pitch = clampf(_pitch - drag.relative.y * 0.0045, -1.45, 1.45)

func _update_joystick(pos: Vector2) -> void:
	var offset := pos - _joy_center
	if offset.length() > 72.0:
		offset = offset.normalized() * 72.0
	_touch_move = offset / 72.0
	if _touch_move.length() < 0.12:
		_touch_move = Vector2.ZERO
	if _joy_knob:
		_joy_knob.position = _joy_center + offset - Vector2(46, 46)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.0022
		_pitch = clampf(_pitch - mm.relative.y * 0.0022, -1.45, 1.45)
	if event.is_action_pressed("ui_cancel"):
		_go_menu()

func _respawn_player() -> void:
	# Eliminato/caduto: colpo di vibrazione DualSense al respawn.
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		pads = [0]
	for pad in pads:
		Input.start_joy_vibration(pad, 0.9, 1.0, 0.45)
	_player.position = _respawn
	_player.velocity = Vector3.ZERO
	_yaw = _respawn_yaw
	_pitch = -0.05
	_wp = _respawn_wp
	_wp_timer = 0.0
	# VFX respawn: flash breve, burst e anello al checkpoint.
	_flash_time = 0.0
	_burst(_respawn + Vector3(0, -0.7, 0), CYAN, 54, 5.5, 1.15, 0.8)
	_shock_ring(_respawn + Vector3(0, -1.05, 0), CYAN, 3.0)

func _process(delta: float) -> void:
	_time += delta
	var t := Time.get_ticks_msec() / 1000.0
	for cp in _checkpoints:
		var ring := cp["ring"] as MeshInstance3D
		var s := 1.0 + sin(t * 3.2) * 0.07
		ring.scale = Vector3(s, 1.0, s)
		# Colonna di luce del checkpoint che respira (glow).
		var column := cp["column"] as MeshInstance3D
		if column:
			var cs := 1.0 + sin(t * 2.4 + float(cp["wp"])) * 0.16
			column.scale = Vector3(cs, 1.0, cs)
	# Flash overlay (ingresso dal tunnel e respawn): si spegne piano.
	if _flash_time < 1.0:
		_flash_time = clampf(_flash_time + delta / 0.85, 0.0, 1.0)
		_entry_flash.color.a = (1.0 - _flash_time) * 0.55
	# Scia neon attiva in corsa, in caduta veloce e durante l'ingresso.
	if _trail and _trail.is_inside_tree():
		var h_speed := Vector2(_player.velocity.x, _player.velocity.z).length()
		_trail.emitting = _entry_time >= 0.0 or h_speed > 7.2 \
			or _player.velocity.y < -9.0
	# VFX ostacoli: sfere neon che pulsano (barriere, muri, mobili, barra).
	for h in _hazard_pulse:
		var hnode := h["node"] as MeshInstance3D
		if is_instance_valid(hnode):
			var hs := 1.0 + sin(t * float(h["speed"]) + float(h["phase"])) * 0.20
			hnode.scale = (h["base_scale"] as Vector3) * hs
	for d in _decor:
		var node := d["node"] as MeshInstance3D
		node.rotation.y += float(d["speed"]) * delta
		node.rotation.x += float(d["speed"]) * 0.6 * delta
		node.position.y = float(d["base_y"]) + sin(t * 0.9 + float(d["phase"])) * 0.55

func _physics_process(delta: float) -> void:
	# Piattaforme mobili e barra rotante.
	var t := Time.get_ticks_msec() / 1000.0
	for m in _movers:
		var body := m["body"] as AnimatableBody3D
		var base := m["base"] as Vector3
		body.position = base + Vector3(
			sin(t * float(m["speed"]) + float(m["phase"])) * float(m["amp"]), 0, 0)
	for s in _spinners:
		(s["body"] as AnimatableBody3D).rotation.y += float(s["speed"]) * delta
	# Ingresso continuo dal tunnel: stessa direzione (-Z) e velocita'
	# percepita dell'esplosione, la camera sfreccia fino alla partenza
	# mentre le streaks diventano l'ambiente dell'obby. Nessun taglio.
	if _entry_time >= 0.0:
		_entry_time += delta
		var p := clampf(_entry_time / 1.9, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - p, 2.4)
		_player.position = _entry_from.lerp(_entry_to, eased)
		_player.position.y += sin(p * PI) * 0.7
		_player.rotation.y = 0.0
		_pitch = lerpf(-0.10, -0.05, eased)
		_head.rotation.x = _pitch
		_camera.fov = lerpf(112.0, 80.0, eased)
		var smat := _entry_streaks.material as ShaderMaterial
		smat.set_shader_parameter("intensity", pow(1.0 - p, 1.25))
		if p >= 1.0:
			_entry_time = -1.0
			_player.position = _entry_to
			_player.velocity = Vector3(0, 0, -6.5)  # slancio in avanti
			smat.set_shader_parameter("intensity", 0.0)
			_burst(_entry_to + Vector3(0, -0.6, 0), PINK, 46, 5.0, 0.8, 0.7)
			_shock_ring(_entry_to + Vector3(0, -1.05, 0), PINK, 3.2)
		return
	# Checkpoint toccati: cerchio diventa oro, respawn aggiornato e salvato.
	for checkpoint_i in _checkpoints.size():
		var cp: Dictionary = _checkpoints[checkpoint_i]
		var pos := cp["pos"] as Vector3
		var flat := Vector2(_player.position.x - pos.x, _player.position.z - pos.z)
		if flat.length() < 2.1 and absf(_player.position.y - pos.y) < 2.6:
			if _respawn != pos:
				_respawn = pos
				_respawn_yaw = 0.0
				_respawn_wp = int(cp["wp"])
				_checkpoint_index = checkpoint_i
				if pos.z >= -195.0:
					_completed_saved = false
					_save_checkpoint(checkpoint_i, false)
			if not bool(cp["done"]):
				cp["done"] = true
				(cp["ring"] as MeshInstance3D).mesh.material = _mat(YELLOW, 2.4)
				# VFX checkpoint: burst oro e anello che si espande.
				_burst(pos + Vector3(0, -0.6, 0), YELLOW, 58, 6.0, 1.25, 0.85)
				_shock_ring(pos + Vector3(0, -1.05, 0), YELLOW, 3.8)
				if pos.z < -195.0 and not _finished:
					_finished = true
					_completed_saved = true
					_save_checkpoint(0, true)
					_finish_particles.restart()
					_burst(pos + Vector3(0, 0.6, 0), PINK, 90, 8.5, 1.3, 1.1)
					_burst(pos + Vector3(0, 0.6, 0), CYAN, 90, 8.5, 1.3, 1.1)
					_shock_ring(pos + Vector3(0, -1.05, 0), PINK, 5.2)
	var input_dir := Vector2.ZERO
	var jump_pressed := false
	var sprint := false
	if _demo:
		_demo_time += delta
		_wp_timer += delta
		if _wp < WAYPOINTS.size():
			var target: Vector3 = WAYPOINTS[_wp]
			var to: Vector3 = target - _player.position
			to.y = 0.0
			if to.length() < 1.9:
				_wp += 1
				_wp_timer = 0.0
			else:
				var want := atan2(-to.x, -to.z)
				_yaw = lerp_angle(_yaw, want, clampf(delta * 7.0, 0.0, 1.0))
				_pitch = lerpf(_pitch, -0.07, clampf(delta * 4.0, 0.0, 1.0))
				input_dir = Vector2(0, -1)
				jump_pressed = _demo_wants_jump()
		if _wp_timer > 7.0:
			_respawn_player()
	else:
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			input_dir.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			input_dir.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			input_dir.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			input_dir.y += 1.0
		if _touch_move != Vector2.ZERO:
			input_dir = _touch_move
		# Stick sinistro DualSense: movimento analogico (assi 0/1),
		# deadzone radiale 0.15 con riscalatura, integrato con WASD/touch.
		var left_stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
		if left_stick.length() > 0.15:
			input_dir = left_stick.normalized() * clampf(
				(left_stick.length() - 0.15) / 0.85, 0.0, 1.0)
		# Stick destro DualSense: guarda (assi 2/3), deadzone 0.15,
		# pitch clampato come il mouse look.
		var right_stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X),
			Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
		if right_stick.length() > 0.15:
			var look := right_stick.normalized() * clampf(
				(right_stick.length() - 0.15) / 0.85, 0.0, 1.0)
			_yaw -= look.x * 2.6 * delta
			_pitch = clampf(_pitch - look.y * 2.0 * delta, -1.45, 1.45)
		# Salto anche con X (Cross) e pressione touchpad del DualSense.
		# Il porter PS5 mappa il click touchpad su JOY_BUTTON_BACK;
		# JOY_BUTTON_TOUCHPAD copre gli altri controller.
		jump_pressed = Input.is_key_pressed(KEY_SPACE) or _touch_jump \
			or Input.is_joy_button_pressed(0, JOY_BUTTON_A) \
			or Input.is_joy_button_pressed(0, JOY_BUTTON_BACK) \
			or Input.is_joy_button_pressed(0, JOY_BUTTON_TOUCHPAD)
		sprint = Input.is_key_pressed(KEY_SHIFT) or _touch_move.length() > 0.92
		if Input.is_key_pressed(KEY_R):
			_respawn_player()
	_player.rotation.y = _yaw
	_head.rotation.x = _pitch
	var on_floor := _player.is_on_floor()
	if on_floor:
		_coyote = 0.12
		if not _was_on_floor and _fall_speed < -6.0:
			_land_dip = clampf(-_fall_speed * 0.012, 0.0, 0.16)
			# VFX atterraggio: polvere neon ai piedi, piu' forte se cadevi forte.
			var strength := clampf(-_fall_speed / 14.0, 0.35, 1.0)
			_burst(_player.position + Vector3(0, -0.82, 0), PINK,
				int(30.0 + strength * 42.0), 2.6 + strength * 3.2, 0.38, 0.55)
			_shock_ring(_player.position + Vector3(0, -0.86, 0), CYAN,
				1.4 + strength * 1.8)
	else:
		_coyote -= delta
	if jump_pressed:
		_jump_buffer = 0.12
	else:
		_jump_buffer -= delta
	if _jump_buffer > 0.0 and _coyote > 0.0:
		_player.velocity.y = 9.2
		_jump_buffer = 0.0
		_coyote = 0.0
		# VFX salto: anello e scintille ciano ai piedi.
		_burst(_player.position + Vector3(0, -0.82, 0), CYAN, 30, 3.0, 0.45, 0.5)
		_shock_ring(_player.position + Vector3(0, -0.86, 0), CYAN, 1.7)
	elif not on_floor:
		_player.velocity.y -= 24.0 * delta
	_fall_speed = _player.velocity.y
	_was_on_floor = on_floor
	var dir := _player.transform.basis * Vector3(input_dir.x, 0, input_dir.y)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.ZERO
	var speed := 10.5 if sprint else 8.0
	if _demo:
		speed = 8.0
	# Magnitudine analogica: stick a meta' = meta' velocita' (WASD resta 1).
	var input_mag := clampf(input_dir.length(), 0.0, 1.0)
	var blend := clampf(delta * (14.0 if on_floor else (10.0 if _demo else 5.0)), 0.0, 1.0)
	_player.velocity.x = lerpf(_player.velocity.x, dir.x * speed * input_mag, blend)
	_player.velocity.z = lerpf(_player.velocity.z, dir.z * speed * input_mag, blend)
	_player.move_and_slide()
	# Head-bob leggero e FOV che respira con la corsa (solo camera).
	var h_speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	if on_floor and h_speed > 0.5:
		_bob_time += delta * h_speed * 1.35
	_land_dip = lerpf(_land_dip, 0.0, clampf(delta * 9.0, 0.0, 1.0))
	_head.position.y = 0.72 + sin(_bob_time * 2.0) * 0.035 * clampf(h_speed / 8.0, 0.0, 1.0) - _land_dip
	_camera.fov = lerpf(_camera.fov, 86.0 if sprint and h_speed > 6.0 else 80.0,
		clampf(delta * 6.0, 0.0, 1.0))
	if _player.position.y < maxf(-6.0, _respawn.y - 14.0):
		_respawn_player()

## Autopilota anteprime: salta se davanti finisce il pavimento o c'e' un ostacolo.
func _demo_wants_jump() -> bool:
	if not _player.is_on_floor():
		return false
	var space := get_world_3d().direct_space_state
	var fwd := -_player.transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var ahead := _player.position + fwd * 1.15 + Vector3(0, 0.6, 0)
	var down := PhysicsRayQueryParameters3D.create(ahead, ahead + Vector3(0, -3.2, 0))
	down.exclude = [_player.get_rid()]
	if space.intersect_ray(down).is_empty():
		return true
	var chest := _player.position + Vector3(0, 0.12, 0)
	var fwd_ray := PhysicsRayQueryParameters3D.create(chest, chest + fwd * 2.3)
	fwd_ray.exclude = [_player.get_rid()]
	var hit := space.intersect_ray(fwd_ray)
	if not hit.is_empty() and absf((hit["normal"] as Vector3).y) < 0.3:
		return true
	# Secondo raggio basso: gradini e bordi piattaforma da saltare.
	var shin := _player.position + Vector3(0, -0.62, 0)
	var shin_ray := PhysicsRayQueryParameters3D.create(shin, shin + fwd * 1.6)
	shin_ray.exclude = [_player.get_rid()]
	var shin_hit := space.intersect_ray(shin_ray)
	return not shin_hit.is_empty() and absf((shin_hit["normal"] as Vector3).y) < 0.3
