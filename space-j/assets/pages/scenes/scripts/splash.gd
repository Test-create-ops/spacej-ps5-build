extends Node3D
## Splash Space-J EPICA: synthwave anni Ottanta, orizzonte neon gigante.
## Presenter nero, splash, titolo/descrizione restano, caricamento con
## suono, poi menu GIOCA/ESCI. Montagne pseudo-3D a faccette. Niente pianeta.

const TITLE_FONT := preload("res://assets/fonts/Monoton-Regular.ttf")
const UI_FONT := preload("res://assets/fonts/TASAOrbiter.ttf")
const PRESENTER_TEXT := "Francesco Grigor Teodor presenta"
const MUSIC: AudioStreamMP3 = preload("res://assets/audio/space_j_epica.mp3")
const LOADING_SOUND: AudioStreamMP3 = preload("res://assets/audio/caricamento.mp3")
const HOVER_SOUND: AudioStreamMP3 = preload("res://assets/audio/hover.mp3")
const CONFIRM_SOUND: AudioStreamMP3 = preload("res://assets/audio/conferma.mp3")
const SPEED_SOUND: AudioStreamMP3 = preload("res://assets/audio/velocita_doppia.mp3")
const EXPLOSION_SOUND: AudioStreamMP3 = preload("res://assets/audio/esplosione.mp3")
const GAME_SCENE: PackedScene = preload("res://assets/pages/scenes/tscn/gioco.tscn")
# Sequenza inizio gioco: menu fermo 3 s, fade-out, GIF che accelera
# x1 x2 x4 x8 x16 ogni 2 s, picco, esplosione senza fade-out, poi parkour.
const SEQ_HOLD := 3.0
const SEQ_FADE_OUT := 0.8
const SEQ_GIF_START := SEQ_HOLD + SEQ_FADE_OUT
const SEQ_STAGE := 2.0
const SEQ_PEAK := SEQ_GIF_START + SEQ_STAGE * 5.0
const SEQ_EXPLOSION := SEQ_PEAK + 2.0
const SEQ_END := SEQ_EXPLOSION + 1.2
const LOADING_START := 3.6
const LOADING_DURATION := 3.1

var _camera: Camera3D
var _title_2d: Control
var _title_group: Control
var _subtitle: Label
var _subtitle_band: ColorRect
var _presenter_bg: ColorRect
var _presenter_label: Label
var _fade: ColorRect
var _dots: Array[Label] = []
var _music: AudioStreamPlayer
var _shooting_stars: Array[MeshInstance3D] = []
var _shooting_timers: Array[float] = []
var _particles: MultiMesh
var _particle_pos: Array[Vector3] = []
var _particle_speed: Array[float] = []
var _time := 0.0
var _loading_ui: Control
var _loading_fill: ColorRect
var _loading_percent: Label
var _loading_player: AudioStreamPlayer
var _loading_started := false
var _menu_ui: VBoxContainer
var _menu_shown := false
var _placeholder: Label
var _btn_gioca: Button
var _btn_esci: Button
var _hover_player: AudioStreamPlayer
var _confirm_player: AudioStreamPlayer
var _menu_time := -10.0
var _starting := false
var _demo := false
var _demo_stage := 0
var _seq_time := -1.0
var _gif_clock := 0.0
var _gif_frames: Array[Texture2D] = []
var _gif_rect: TextureRect
var _seq_black: ColorRect
var _streak_rect: ColorRect
var _explosion_rect: ColorRect
var _explosion_particles: CPUParticles2D
var _explosion_player: AudioStreamPlayer
var _explosion_started := false
var _riser_player: AudioStreamPlayer
var _riser_started := false
var _seq_done := false
var _vib_level := -1  # Stage vibrazione tunnel gia' avviato (-1 = nessuno).
var _menu_stick_latched := false  # Stick menu: un passo per spinta.
var _game_node: Node3D
var _transitioned := false

func _ready() -> void:
	_build_environment()
	_build_camera()
	_build_sky()
	_build_stars()
	_build_sun()
	_build_mountains()
	_build_grid()
	_build_shooting_stars()
	_build_flare()
	_build_particles()
	_build_title()
	_build_ui()
	_build_loading_menu()
	_build_presenter()
	_music = AudioStreamPlayer.new()
	var stream := MUSIC.duplicate() as AudioStreamMP3
	stream.loop = true
	_music.stream = stream
	_music.volume_db = -24.0
	add_child(_music)
	_music.play()
	_loading_player = AudioStreamPlayer.new()
	_loading_player.stream = LOADING_SOUND
	_loading_player.volume_db = -6.0
	add_child(_loading_player)
	_hover_player = AudioStreamPlayer.new()
	_hover_player.stream = HOVER_SOUND
	_hover_player.volume_db = -8.0
	add_child(_hover_player)
	_confirm_player = AudioStreamPlayer.new()
	_confirm_player.stream = CONFIRM_SOUND
	_confirm_player.volume_db = -5.0
	add_child(_confirm_player)
	_riser_player = AudioStreamPlayer.new()
	_riser_player.stream = SPEED_SOUND
	_riser_player.volume_db = -4.0
	add_child(_riser_player)
	_explosion_player = AudioStreamPlayer.new()
	_explosion_player.stream = EXPLOSION_SOUND
	_explosion_player.volume_db = -2.0
	add_child(_explosion_player)
	_build_sequence_overlay()
	_demo = "demo" in OS.get_cmdline_user_args()
	if get_tree().has_meta("skip_intro"):
		# Ritorno dal gioco con ESC: dritto al menu, niente presenter/caricamento.
		_time = LOADING_START + LOADING_DURATION + 0.9
		_loading_started = true
		_menu_shown = true
		_menu_time = _time
		_menu_ui.visible = true
		_loading_ui.visible = false
		_music.volume_db = -7.0
		_btn_gioca.grab_focus.call_deferred()

func _unshaded(color: Color, emission_energy := 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mat.emission_energy_multiplier = emission_energy
	return mat

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.0, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.2, 0.65)
	env.ambient_light_energy = 0.7
	env.glow_enabled = true
	env.glow_intensity = 1.7
	env.glow_bloom = 0.32
	env.glow_hdr_threshold = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.32
	env.adjustment_contrast = 1.06
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sun_light := DirectionalLight3D.new()
	sun_light.light_color = Color(1.0, 0.45, 0.75)
	sun_light.light_energy = 1.6
	sun_light.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	add_child(sun_light)

func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.position = Vector3(0.0, 1.65, 13.4)
	_camera.fov = 72.0
	add_child(_camera)
	_camera.current = true
	_camera.look_at(Vector3(0.0, 3.2, -20.0))

func _shader_quad(size: Vector2, pos: Vector3, code: String) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var shader := Shader.new()
	shader.code = code
	var mat := ShaderMaterial.new()
	mat.shader = shader
	quad.material = mat
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.position = pos
	add_child(node)
	return node

func _build_sky() -> void:
	_shader_quad(Vector2(300.0, 160.0), Vector3(0.0, 28.0, -70.0), """
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_opaque;
void fragment() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 horizon = vec3(1.00, 0.25, 0.55);
	vec3 mid = vec3(0.42, 0.05, 0.55);
	vec3 top = vec3(0.03, 0.00, 0.16);
	vec3 col = mix(horizon, mid, smoothstep(0.18, 0.48, h));
	col = mix(col, top, smoothstep(0.48, 0.85, h));
	col += vec3(0.10, 0.75, 0.90) * pow(1.0 - abs(h - 0.20), 18.0) * 0.55;
	ALBEDO = col;
}
""")

func _build_stars() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	quad.material = _unshaded(Color(1, 1, 1), 2.6)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = 1500
	var rng := RandomNumberGenerator.new()
	rng.seed = 1984
	for i in mm.instance_count:
		var pos := Vector3(rng.randf_range(-55.0, 55.0), rng.randf_range(5.0, 34.0), rng.randf_range(-58.0, -40.0))
		var s := rng.randf_range(0.5, 2.1)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), pos))
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = mm
	add_child(stars)

func _build_sun() -> void:
	# Sole synthwave enorme: disco con gradiente e strisce tagliate in basso.
	_shader_quad(Vector2(34.0, 34.0), Vector3(0.0, 6.4, -44.0), """
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_opaque;
void fragment() {
	vec2 c = UV - vec2(0.5);
	float d = length(c) * 2.0;
	if (d > 1.0) { discard; }
	float h = 1.0 - UV.y;
	vec3 col = mix(vec3(1.00, 0.08, 0.55), vec3(1.00, 0.45, 0.10), smoothstep(0.05, 0.55, h));
	col = mix(col, vec3(1.00, 0.90, 0.25), smoothstep(0.55, 0.95, h));
	if (h < 0.58) {
		float gap = 0.010 + (0.58 - h) * 0.09;
		float band = fract(h * 14.0 - TIME * 0.05);
		if (band < gap * 14.0) { discard; }
	}
	float edge = smoothstep(1.0, 0.985, d);
	ALBEDO = col * 2.15;
	ALPHA = edge;
}
""")
	# Bagliore dietro il sole.
	_shader_quad(Vector2(78.0, 78.0), Vector3(0.0, 6.4, -45.0), """
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float glow = pow(clamp(1.0 - d, 0.0, 1.0), 2.4);
	ALBEDO = vec3(1.00, 0.25, 0.60);
	ALPHA = glow * 0.85;
}
""")

func _facet_node(tris: Array, emissive := false) -> MeshInstance3D:
	# tris: [Vector3, Vector3, Vector3, Color] con colore per vertice.
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	for tri in tris:
		for k in 3:
			verts.append(tri[k])
			colors.append(tri[3])
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emissive:
		mat.emission_enabled = true
		mat.emission = Color(1, 1, 1)
		mat.emission_energy_multiplier = 2.6
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	add_child(node)
	return node

func _ribbon(tris: Array, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var dir := (b - a).normalized()
	var side := Vector3(-dir.y, dir.x, 0.0) * width * 0.5
	tris.append([a - side, a + side, b + side, color])
	tris.append([a - side, b + side, b - side, color])

func _ridge_pseudo(x_from: float, x_to: float, z: float, seed_value: int, height: float, light: Color, dark: Color, crest: Color) -> void:
	# Montagne SYNTHWAVE anni Ottanta: sagome scure blu notte/viola,
	# faccette viola/magenta low-poly, wireframe e creste neon rosa/ciano.
	# Niente neve, niente grigi, niente aspetto roccia: poster synthwave.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var steps := 14
	var points: Array[Vector3] = []
	for i in steps + 1:
		var t := float(i) / float(steps)
		var x := lerpf(x_from, x_to, t)
		var envelope := sin(clampf(t, 0.0, 1.0) * PI)
		var y: float
		if i == 0 or i == steps:
			y = 0.4
		elif i % 2 == 1:
			y = (0.55 + rng.randf_range(0.0, 0.45)) * height * (0.35 + envelope * 0.75)
		else:
			y = (0.16 + rng.randf_range(0.0, 0.16)) * height * (0.35 + envelope * 0.75)
		points.append(Vector3(x, y, z))
	var tris: Array = []
	var neon: Array = []
	var back_off := Vector3(0.45, 0.20, -1.4)
	var back_dark := dark.darkened(0.35)
	for i in steps:
		var a := points[i]
		var b := points[i + 1]
		var ba := Vector3(a.x, -0.25, z)
		var bb := Vector3(b.x, -0.25, z)
		# Silhouette posteriore: dà spessore pseudo-3D.
		tris.append([ba + back_off, a + back_off, b + back_off, back_dark])
		tris.append([ba + back_off, b + back_off, bb + back_off, back_dark])
		# Bordo superiore tra fronte e retro (fianco della cresta).
		tris.append([a, a + back_off, b + back_off, dark.lerp(Color.html("#FF2D95"), 0.28)])
		tris.append([a, b + back_off, b, dark.lerp(Color.html("#FF2D95"), 0.28)])
		# Faccette frontali: salita chiara, discesa scura, diagonale netta.
		var up := b.y > a.y
		tris.append([ba, a, b, light if up else dark])
		tris.append([ba, b, bb, dark.lerp(Color.html("#8A2BE2"), 0.35) if up else light.lerp(Color.html("#FF2D95"), 0.18)])
	for i in range(1, steps):
		if points[i].y > points[i - 1].y and points[i].y > points[i + 1].y:
			var peak := points[i] + Vector3(0, 0, 0.06)
			# Faccetta centrale chiara dal picco alla base.
			tris.append([peak, Vector3(peak.x - 1.5, -0.25, z + 0.06), Vector3(peak.x + 0.4, -0.25, z + 0.06), light.lerp(Color.html("#FF2D95"), 0.35)])
			tris.append([peak, Vector3(peak.x + 0.4, -0.25, z + 0.06), Vector3(peak.x + 1.8, -0.25, z + 0.06), dark.lerp(Color.html("#8A2BE2"), 0.45)])
			# Spine neon tenui dal picco in giù.
			_ribbon(neon, peak + Vector3(0, 0, 0.08), Vector3(peak.x - 1.5, 0.15, z + 0.08), 0.055, Color.html("#00E5FF"))
			_ribbon(neon, peak + Vector3(0, 0, 0.08), Vector3(peak.x + 1.8, 0.15, z + 0.08), 0.055, Color.html("#FF2D95"))
	# Wireframe neon low-poly: diagonali e verticali sulle faccette.
	for i in steps:
		var a2 := points[i] + Vector3(0, 0, 0.09)
		var b2 := points[i + 1] + Vector3(0, 0, 0.09)
		var base_a := Vector3(points[i].x, -0.2, z + 0.09)
		var base_b := Vector3(points[i + 1].x, -0.2, z + 0.09)
		var wire := Color.html("#FF2D95").lerp(Color.html("#00E5FF"), float(i) / float(steps))
		_ribbon(neon, base_a, b2, 0.028, wire.darkened(0.25))
		if i % 2 == 0:
			_ribbon(neon, a2, base_a, 0.028, wire.darkened(0.35))
	# Cresta neon luminosa con alone: gradiente rosa -> ciano lungo la catena.
	for i in steps:
		var t := float(i) / float(steps)
		var col := crest.lerp(Color.html("#00E5FF"), t * 0.65)
		_ribbon(neon, points[i] + Vector3(0, 0.02, 0.11), points[i + 1] + Vector3(0, 0.02, 0.11), 0.24, col.darkened(0.45))
		_ribbon(neon, points[i] + Vector3(0, 0.02, 0.13), points[i + 1] + Vector3(0, 0.02, 0.13), 0.10, col)
	_facet_node(tris)
	_facet_node(neon, true)

func _build_mountains() -> void:
	# Tre strati con parallasse: lontano viola, medio magenta, vicino blu notte.
	_ridge_pseudo(-60.0, -6.0, -37.0, 11, 10.5, Color.html("#2E0854"), Color.html("#160433"), Color.html("#FF2D95"))
	_ridge_pseudo(6.0, 60.0, -37.0, 29, 10.5, Color.html("#2E0854"), Color.html("#160433"), Color.html("#FF2D95"))
	_ridge_pseudo(-50.0, -10.0, -28.0, 47, 8.6, Color.html("#20063F"), Color.html("#0B0626"), Color.html("#FF2D95"))
	_ridge_pseudo(10.0, 50.0, -28.0, 63, 8.6, Color.html("#20063F"), Color.html("#0B0626"), Color.html("#FF2D95"))
	_ridge_pseudo(-42.0, -14.0, -20.5, 71, 6.4, Color.html("#160433"), Color.html("#050214"), Color.html("#00E5FF"))
	_ridge_pseudo(14.0, 42.0, -20.5, 83, 6.4, Color.html("#160433"), Color.html("#050214"), Color.html("#00E5FF"))

func _build_grid() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(180.0, 120.0)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, fog_disabled;
void fragment() {
	vec2 g = vec2(UV.x * 88.0, UV.y * 68.0 - TIME * 2.9);
	vec2 cell = abs(fract(g) - 0.5);
	float line_x = smoothstep(0.475, 0.5, cell.x);
	float line_y = smoothstep(0.465, 0.5, cell.y);
	float line = max(line_x, line_y);
	float horizon_fade = smoothstep(0.0, 0.30, UV.y);
	float center_glow = exp(-abs(UV.x - 0.5) * 5.0);
	vec3 base = mix(vec3(0.03, 0.0, 0.10), vec3(0.10, 0.0, 0.20), UV.y);
	vec3 neon = mix(vec3(1.0, 0.10, 0.80), vec3(0.05, 0.85, 1.0), UV.x);
	vec3 col = base + neon * line * (0.42 + center_glow * 0.65);
	col += vec3(1.0, 0.30, 0.55) * pow(UV.y, 6.0) * 0.65;
	float refl = exp(-abs(UV.x - 0.5) * 10.0) * pow(UV.y, 2.6);
	col += vec3(1.0, 0.42, 0.18) * refl * (0.75 + 0.45 * sin(UV.y * 160.0 - TIME * 9.0));
	ALBEDO = col * horizon_fade + base * (1.0 - horizon_fade);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	plane.material = mat
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.position = Vector3(0.0, 0.0, -45.0)
	add_child(node)

func _build_shooting_stars() -> void:
	for k in 3:
		var quad := QuadMesh.new()
		quad.size = Vector2(3.6, 0.07)
		quad.material = _unshaded(Color(1, 1, 1, 0), 5.0)
		var star := MeshInstance3D.new()
		star.mesh = quad
		star.position = Vector3(-18.0 - float(k) * 7.0, 15.0 - float(k) * 2.0, -36.0)
		star.rotation_degrees = Vector3(0, 0, -24.0)
		add_child(star)
		_shooting_stars.append(star)
		_shooting_timers.append(2.45 + float(k) * 0.85)

func _build_flare() -> void:
	# Lens flare orizzontale epico attraverso il sole + fantasmi.
	_shader_quad(Vector2(86.0, 3.2), Vector3(0.0, 6.4, -40.0), """
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never;
void fragment() {
	float dx = abs(UV.x - 0.5) * 2.0;
	float dy = abs(UV.y - 0.5) * 2.0;
	float streak = pow(clamp(1.0 - dy, 0.0, 1.0), 6.0) * pow(clamp(1.0 - dx, 0.0, 1.0), 1.6);
	float pulse = 0.85 + 0.15 * sin(TIME * 2.2);
	ALBEDO = mix(vec3(0.15, 0.85, 1.0), vec3(1.0, 0.45, 0.85), UV.x);
	ALPHA = streak * 0.75 * pulse;
}
""")
	for i in 4:
		var gx := -16.0 + float(i) * 10.5
		var gs := 2.2 + float(i % 2) * 1.6
		_shader_quad(Vector2(gs, gs), Vector3(gx, 6.4 - float(i) * 0.55, -39.0), """
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float ring = smoothstep(0.55, 0.8, d) * smoothstep(1.0, 0.82, d);
	ALBEDO = vec3(0.2, 0.9, 1.0);
	ALPHA = ring * 0.35;
}
""")

func _build_particles() -> void:
	# Particelle luminose che volano verso la camera.
	var quad := QuadMesh.new()
	quad.size = Vector2(0.075, 0.075)
	quad.material = _unshaded(Color(0.65, 0.95, 1.0), 3.4)
	_particles = MultiMesh.new()
	_particles.transform_format = MultiMesh.TRANSFORM_3D
	_particles.mesh = quad
	_particles.instance_count = 260
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for i in _particles.instance_count:
		var pos := Vector3(rng.randf_range(-17.0, 17.0), rng.randf_range(0.3, 13.0), rng.randf_range(-38.0, 6.0))
		_particle_pos.append(pos)
		_particle_speed.append(rng.randf_range(5.0, 13.0))
		_particles.set_instance_transform(i, Transform3D(Basis(), pos))
	var node := MultiMeshInstance3D.new()
	node.multimesh = _particles
	add_child(node)

func _title_label_2d(color: Color, outline_size: int, offset: Vector2, outline_color := Color.html("#0B0626")) -> Label:
	var label := Label.new()
	label.text = "SPACE-J"
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = offset.x
	label.offset_right = offset.x
	label.offset_top = offset.y
	label.offset_bottom = offset.y
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", TITLE_FONT)
	label.add_theme_font_size_override("font_size", 116)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", outline_color)
	label.add_theme_constant_override("outline_size", outline_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _build_title() -> void:
	# Titolo 2D in Monoton, colore solido blu notte #0B0626.
	# Alone neon chiaro sottile dietro, per leggerlo su cielo e sole.
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_title_2d = Control.new()
	_title_2d.anchor_left = 0.5
	_title_2d.anchor_right = 0.5
	_title_2d.offset_left = -470.0
	_title_2d.offset_right = 470.0
	_title_2d.offset_top = -20.0
	_title_2d.offset_bottom = 158.0
	_title_2d.pivot_offset = Vector2(470.0, 89.0)
	_title_2d.scale = Vector2.ONE * 0.5
	_title_2d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_group = Control.new()
	_title_group.anchor_left = 0.5
	_title_group.anchor_right = 0.5
	_title_group.offset_left = -640.0
	_title_group.offset_right = 640.0
	_title_group.offset_top = 0.0
	_title_group.offset_bottom = 720.0
	_title_group.pivot_offset = Vector2(640.0, 104.0)
	_title_group.scale = Vector2.ONE * 0.58
	_title_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_title_group)
	_title_group.add_child(_title_2d)
	_title_2d.add_child(_title_label_2d(Color(0.02, 0.0, 0.10, 0.55), 8, Vector2(0.0, 6.0)))
	_title_2d.add_child(_title_label_2d(Color.html("#0B0626"), 3, Vector2.ZERO, Color(0.65, 0.98, 1.0, 0.98)))
	# Sottotitolo 2D blu notte su fascia chiara: leggibile anche sul sole.
	var band := ColorRect.new()
	_subtitle_band = band
	band.color = Color(1.0, 0.88, 0.97, 0.45)
	band.anchor_left = 0.5
	band.anchor_right = 0.5
	band.offset_left = -400.0
	band.offset_right = 400.0
	band.offset_top = 146.0
	band.offset_bottom = 188.0
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_group.add_child(band)
	_subtitle = Label.new()
	_subtitle.text = "U N   V I A G G I O   N E L L O   S P A Z I O"
	_subtitle.anchor_left = 0.5
	_subtitle.anchor_right = 0.5
	_subtitle.offset_left = -460.0
	_subtitle.offset_right = 460.0
	_subtitle.offset_top = 146.0
	_subtitle.offset_bottom = 188.0
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_override("font", UI_FONT)
	_subtitle.add_theme_font_size_override("font_size", 29)
	_subtitle.add_theme_color_override("font_color", Color.html("#0B0626"))
	_subtitle.add_theme_color_override("font_outline_color", Color(1.0, 1.0, 1.0, 0.95))
	_subtitle.add_theme_constant_override("outline_size", 6)
	_subtitle.modulate.a = 0.0
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_group.add_child(_subtitle)
	for bar_data in [[560.0, 196.0, Color.html("#FF2D95")], [400.0, 206.0, Color.html("#8A2BE2")]]:
		var bar := ColorRect.new()
		bar.color = bar_data[2]
		bar.anchor_left = 0.5
		bar.anchor_right = 0.5
		bar.offset_left = -bar_data[0] * 0.5
		bar.offset_right = bar_data[0] * 0.5
		bar.offset_top = bar_data[1]
		bar.offset_bottom = bar_data[1] + 3.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_title_group.add_child(bar)

func _neon_bar(width: float, y: float, color: Color) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(width, 0.045)
	quad.material = _unshaded(color, 2.8)
	var bar := MeshInstance3D.new()
	bar.mesh = quad
	bar.position = Vector3(0.0, y, -5.0)
	add_child(bar)

func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", UI_FONT)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; void fragment(){ vec2 c=UV-0.5; float v=smoothstep(0.95,0.45,length(c)*1.35); float scan=0.96+0.04*sin(UV.y*720.0); COLOR=vec4(vec3(0.02,0.0,0.08),(1.0-v)*0.42); COLOR.a*=scan; }"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	overlay.material = sm
	root.add_child(overlay)
	for corner in [Vector2(24,24), Vector2(-24,24), Vector2(24,-24), Vector2(-24,-24)]:
		for horiz in [true, false]:
			var line := ColorRect.new()
			line.color = Color(0.35, 0.9, 1.0, 0.55)
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.anchor_left = 0.0 if corner.x > 0.0 else 1.0
			line.anchor_right = line.anchor_left
			line.anchor_top = 0.0 if corner.y > 0.0 else 1.0
			line.anchor_bottom = line.anchor_top
			if horiz:
				line.offset_left = corner.x if corner.x > 0.0 else corner.x - 54.0
				line.offset_right = line.offset_left + 54.0
				line.offset_top = corner.y
				line.offset_bottom = corner.y + 2.0
			else:
				line.offset_left = corner.x
				line.offset_right = corner.x + 2.0
				line.offset_top = corner.y if corner.y > 0.0 else corner.y - 54.0
				line.offset_bottom = line.offset_top + 54.0
			root.add_child(line)
	var studio := _make_label("G R E E N P I X E L   G A M E S", 14, Color(1.0, 0.75, 0.95, 0.9))
	studio.offset_left = 44.0
	studio.offset_top = 38.0
	root.add_child(studio)
	var version := _make_label("v0.1", 15, Color(0.65, 0.95, 1.0, 0.8))
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.anchor_left = 1.0
	version.anchor_right = 1.0
	version.offset_left = -90.0
	version.offset_right = -44.0
	version.offset_top = 38.0
	root.add_child(version)
	for i in 3:
		var dot := _make_label("●", 17, Color(1.0, 0.35, 0.9, 0.25))
		dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dot.anchor_left = 0.5
		dot.anchor_right = 0.5
		dot.anchor_top = 1.0
		dot.anchor_bottom = 1.0
		dot.offset_left = -42.0 + float(i) * 30.0
		dot.offset_right = -14.0 + float(i) * 30.0
		dot.offset_top = -56.0
		dot.offset_bottom = -28.0
		root.add_child(dot)
		_dots.append(dot)

func _menu_button(text: String, accent: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(320.0, 60.0)
	btn.add_theme_font_override("font", UI_FONT)
	btn.add_theme_font_size_override("font_size", 30)
	btn.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_focus_color", Color(1, 1, 1))
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color.html("#0B0626")
		box.bg_color.a = 0.88 if state == "normal" else 0.97
		box.border_color = Color(1, 1, 1) if state == "focus" else accent
		box.set_border_width_all(2 if state == "normal" else 4)
		box.set_corner_radius_all(10)
		box.shadow_color = accent
		box.shadow_size = 6 if state == "normal" else 16
		btn.add_theme_stylebox_override(state, box)
	btn.set_meta("accent", accent)
	btn.clip_contents = false
	# Scanline animate sopra il pulsante, visibili in hover/focus.
	var scan := ColorRect.new()
	scan.name = "Scan"
	scan.set_anchors_preset(Control.PRESET_FULL_RECT)
	scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scan.visible = false
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; uniform vec4 tint : source_color; void fragment(){ float line = smoothstep(0.35, 0.5, abs(fract(UV.y * 9.0 - TIME * 1.6) - 0.5)); float sweep = exp(-abs(UV.x - fract(TIME * 0.55)) * 7.0); COLOR = vec4(tint.rgb, line * 0.20 + sweep * 0.30); }"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("tint", accent)
	scan.material = sm
	btn.add_child(scan)
	# Particelle neon che salgono dal pulsante in hover/focus.
	var particles := CPUParticles2D.new()
	particles.name = "Sparkle"
	particles.amount = 22
	particles.lifetime = 0.75
	particles.emitting = false
	particles.position = Vector2(160.0, 30.0)
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.emission_rect_extents = Vector2(150.0, 24.0)
	particles.direction = Vector2(0.0, -1.0)
	particles.spread = 55.0
	particles.gravity = Vector2.ZERO
	particles.initial_velocity_min = 35.0
	particles.initial_velocity_max = 85.0
	particles.scale_amount_min = 1.6
	particles.scale_amount_max = 3.4
	particles.color = accent
	btn.add_child(particles)
	btn.mouse_entered.connect(_set_button_active.bind(btn, true))
	btn.mouse_exited.connect(_set_button_active.bind(btn, false))
	btn.focus_entered.connect(_set_button_active.bind(btn, true))
	btn.focus_exited.connect(_set_button_active.bind(btn, false))
	return btn

func _set_button_active(btn: Button, active: bool) -> void:
	btn.pivot_offset = btn.size * 0.5
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn, "scale", Vector2.ONE * (1.09 if active else 1.0), 0.22)
	var scan := btn.get_node_or_null("Scan") as ColorRect
	if scan:
		scan.visible = active
	var sparkle := btn.get_node_or_null("Sparkle") as CPUParticles2D
	if sparkle:
		sparkle.emitting = active
	if active and _menu_shown and not _starting and _time > _menu_time + 0.45:
		_hover_player.stop()
		_hover_player.play()

func _build_loading_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	# Caricamento sotto titolo/descrizione, che restano a schermo.
	_loading_ui = Control.new()
	_loading_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading_ui.modulate.a = 0.0
	layer.add_child(_loading_ui)
	var label := _make_label("C A R I C A M E N T O", 20, Color(0.85, 0.97, 1.0, 0.95))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.anchor_left = 0.5
	label.anchor_right = 0.5
	label.offset_left = -220.0
	label.offset_right = 220.0
	label.offset_top = 498.0
	label.offset_bottom = 530.0
	_loading_ui.add_child(label)
	var bar_bg := ColorRect.new()
	bar_bg.color = Color(0.04, 0.02, 0.14, 0.82)
	bar_bg.anchor_left = 0.5
	bar_bg.anchor_right = 0.5
	bar_bg.offset_left = -230.0
	bar_bg.offset_right = 230.0
	bar_bg.offset_top = 538.0
	bar_bg.offset_bottom = 554.0
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading_ui.add_child(bar_bg)
	_loading_fill = ColorRect.new()
	_loading_fill.color = Color.html("#FF2D95")
	_loading_fill.anchor_left = 0.5
	_loading_fill.anchor_right = 0.5
	_loading_fill.offset_left = -226.0
	_loading_fill.offset_right = -226.0
	_loading_fill.offset_top = 541.0
	_loading_fill.offset_bottom = 551.0
	_loading_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading_ui.add_child(_loading_fill)
	_loading_percent = _make_label("0%", 18, Color(1.0, 0.80, 0.95, 0.95))
	_loading_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_percent.anchor_left = 0.5
	_loading_percent.anchor_right = 0.5
	_loading_percent.offset_left = -80.0
	_loading_percent.offset_right = 80.0
	_loading_percent.offset_top = 560.0
	_loading_percent.offset_bottom = 588.0
	_loading_ui.add_child(_loading_percent)
	# Menu synthwave: appare dopo il caricamento.
	_menu_ui = VBoxContainer.new()
	_menu_ui.anchor_left = 0.5
	_menu_ui.anchor_right = 0.5
	_menu_ui.offset_left = -160.0
	_menu_ui.offset_right = 160.0
	_menu_ui.offset_top = 478.0
	_menu_ui.offset_bottom = 630.0
	_menu_ui.add_theme_constant_override("separation", 18)
	_menu_ui.modulate.a = 0.0
	_menu_ui.visible = false
	layer.add_child(_menu_ui)
	_btn_gioca = _menu_button("GIOCA", Color.html("#FF2D95"))
	_btn_esci = _menu_button("ESCI", Color(0.15, 0.85, 1.0))
	_menu_ui.add_child(_btn_gioca)
	_menu_ui.add_child(_btn_esci)
	_btn_gioca.focus_mode = Control.FOCUS_ALL
	_btn_esci.focus_mode = Control.FOCUS_ALL
	_btn_gioca.focus_neighbor_bottom = _btn_gioca.get_path_to(_btn_esci)
	_btn_gioca.focus_neighbor_top = _btn_gioca.get_path_to(_btn_esci)
	_btn_esci.focus_neighbor_top = _btn_esci.get_path_to(_btn_gioca)
	_btn_esci.focus_neighbor_bottom = _btn_esci.get_path_to(_btn_gioca)
	_btn_gioca.pressed.connect(_on_gioca)
	_btn_esci.pressed.connect(_on_esci)
	_placeholder = _make_label("", 22, Color(0.90, 0.98, 1.0, 0.98))
	_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder.anchor_left = 0.5
	_placeholder.anchor_right = 0.5
	_placeholder.offset_left = -320.0
	_placeholder.offset_right = 320.0
	_placeholder.offset_top = 640.0
	_placeholder.offset_bottom = 676.0
	_placeholder.modulate.a = 0.0
	layer.add_child(_placeholder)

func _input(event: InputEvent) -> void:
	# Menu col DualSense: gestione diretta del joypad, senza dipendere
	# dalle azioni ui_* (su PS5 il focus da solo non bastava).
	# Freccette su/giu' e stick sinistro cambiano pulsante, X conferma.
	# Mouse e tastiera restano quelli di sempre.
	if not _menu_shown or _starting or _transitioned:
		return
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
				_menu_toggle_focus()
				get_viewport().set_input_as_handled()
			JOY_BUTTON_A:  # X / Cross
				if _btn_esci.has_focus():
					_on_esci()
				else:
					_on_gioca()
				get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_Y:
		if absf(event.axis_value) < 0.35:
			_menu_stick_latched = false
		elif absf(event.axis_value) > 0.6 and not _menu_stick_latched:
			_menu_stick_latched = true
			_menu_toggle_focus()
			get_viewport().set_input_as_handled()

func _menu_toggle_focus() -> void:
	# Due soli pulsanti: su/giu' alterna GIOCA <-> ESCI (con wrap).
	# L'effetto visivo e' quello hover esistente, via focus_entered.
	if _btn_gioca.has_focus():
		_btn_esci.grab_focus()
	else:
		_btn_gioca.grab_focus()

func _on_gioca() -> void:
	# Suono di conferma, poi inizia davvero il gioco.
	if _starting:
		return
	_starting = true
	_confirm_player.play()
	_btn_gioca.pivot_offset = _btn_gioca.size * 0.5
	var tween := create_tween()
	tween.tween_property(_btn_gioca, "scale", Vector2.ONE * 1.16, 0.12)
	tween.tween_property(_btn_gioca, "scale", Vector2.ONE * 1.09, 0.16)
	_btn_gioca.disabled = true
	_btn_esci.disabled = true
	_seq_time = 0.0  # Menu fermo 3 s, fade, GIF che accelera, poi gioco.

func _on_esci() -> void:
	if _starting:
		return
	_starting = true
	_confirm_player.play()
	await get_tree().create_timer(0.45).timeout
	get_tree().quit()

func _build_sequence_overlay() -> void:
	for i in 90:
		_gif_frames.append(load("res://assets/gif/frames/frame_%03d.jpg" % (i + 1)))
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	_seq_black = ColorRect.new()
	_seq_black.color = Color(0, 0, 0, 0)
	_seq_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_seq_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_seq_black)
	_gif_rect = TextureRect.new()
	_gif_rect.texture = _gif_frames[0]
	_gif_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gif_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_gif_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_gif_rect.modulate.a = 0.0
	_gif_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gif_rect.pivot_offset = Vector2(640.0, 360.0)
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; uniform float split = 0.0; uniform float boost = 1.0; void fragment(){ vec2 d = (UV - 0.5) * split; vec4 c; c.r = texture(TEXTURE, UV + d).r; c.g = texture(TEXTURE, UV).g; c.b = texture(TEXTURE, UV - d).b; c.a = texture(TEXTURE, UV).a; COLOR = vec4(c.rgb * boost, c.a) * COLOR; }"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_gif_rect.material = sm
	layer.add_child(_gif_rect)
	# Streaks radiali di velocita' sopra la GIF.
	_streak_rect = ColorRect.new()
	_streak_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_streak_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh2 := Shader.new()
	sh2.code = "shader_type canvas_item; uniform float intensity = 0.0; void fragment(){ vec2 c = UV - vec2(0.5, 0.5); float ang = atan(c.y, c.x); float r = length(c) * 2.0; float lines = smoothstep(0.75, 1.0, sin(ang * 90.0 + sin(ang * 13.0) * 4.0) * 0.5 + 0.5); float flow = fract(r * 1.6 - TIME * (2.0 + intensity * 14.0)); float dash = smoothstep(0.0, 0.25, flow) * smoothstep(0.75, 0.45, flow); vec3 col = mix(vec3(0.1, 0.9, 1.0), vec3(1.0, 0.2, 0.8), fract(ang / 6.2831 + 0.5)); COLOR = vec4(col, lines * dash * smoothstep(0.15, 0.95, r) * intensity * 0.85); }"
	var sm2 := ShaderMaterial.new()
	sm2.shader = sh2
	_streak_rect.material = sm2
	layer.add_child(_streak_rect)
	# Esplosione finale: solo visiva, nessuna scritta.
	_explosion_rect = ColorRect.new()
	_explosion_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_explosion_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh3 := Shader.new()
	sh3.code = "shader_type canvas_item; uniform float boom = 0.0; void fragment(){ vec2 c = UV - vec2(0.5, 0.5); c.x *= 1.78; float r = length(c) * 2.0; float ring = smoothstep(0.10, 0.0, abs(r - boom * 1.9)); float ring2 = smoothstep(0.06, 0.0, abs(r - boom * 1.35)); float core = smoothstep(0.55, 0.0, r) * (1.0 - boom); float rays = smoothstep(0.72, 1.0, sin(atan(c.y, c.x) * 36.0) * 0.5 + 0.5) * smoothstep(1.0, 0.15, r) * (1.0 - boom * 0.7); vec3 col = mix(vec3(1.0, 0.25, 0.75), vec3(1.0, 0.85, 0.25), core + ring * 0.5); col = mix(col, vec3(0.15, 0.9, 1.0), ring2 * 0.8); float a = clamp(core * 1.6 + ring + ring2 + rays * 0.8, 0.0, 1.0) * step(0.001, boom); COLOR = vec4(col * (1.0 + core * 2.2), a); }"
	var sm3 := ShaderMaterial.new()
	sm3.shader = sh3
	_explosion_rect.material = sm3
	layer.add_child(_explosion_rect)
	_explosion_particles = CPUParticles2D.new()
	_explosion_particles.position = Vector2(640.0, 360.0)
	_explosion_particles.amount = 320
	_explosion_particles.lifetime = 1.1
	_explosion_particles.one_shot = true
	_explosion_particles.explosiveness = 0.92
	_explosion_particles.direction = Vector2(1, 0)
	_explosion_particles.spread = 180.0
	_explosion_particles.gravity = Vector2(0, 260)
	_explosion_particles.initial_velocity_min = 180.0
	_explosion_particles.initial_velocity_max = 720.0
	_explosion_particles.scale_amount_min = 2.0
	_explosion_particles.scale_amount_max = 5.0
	_explosion_particles.color = Color(1.0, 0.55, 0.15)
	_explosion_particles.emitting = false
	layer.add_child(_explosion_particles)

## Fine tunnel = inizio obby, senza taglio: l'obby nasce sotto l'overlay
## dell'esplosione, la sua camera sfreccia nella stessa direzione del
## tunnel e GIF/streaks si dissolvono rivelando gia' l'ambiente obby.
func _start_game_continuous() -> void:
	_transitioned = true
	_game_node = GAME_SCENE.instantiate() as Node3D
	add_child(_game_node)
	if _game_node.has_method("begin_entry_transition"):
		_game_node.begin_entry_transition()
	# Via tutto il mondo splash/menu: resta solo overlay sequenza + audio.
	for child in get_children():
		if child == _game_node:
			continue
		if child is AudioStreamPlayer:
			continue
		if child is CanvasLayer and (child as CanvasLayer).layer >= 30:
			continue
		child.queue_free()

## Vibrazione DualSense (porter PS5: due motori, weak + strong).
func _vibrate(weak: float, strong: float, seconds: float) -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		pads = [0]
	for pad in pads:
		Input.start_joy_vibration(pad, weak, strong, seconds)

func _process_sequence(delta: float) -> void:
	_seq_time += delta
	var t := _seq_time
	if t < SEQ_HOLD:
		return  # Menu fermo 3 secondi.
	if t < SEQ_GIF_START:
		_seq_black.color.a = (t - SEQ_HOLD) / SEQ_FADE_OUT
		_music.volume_db = lerpf(-7.0, -60.0, (t - SEQ_HOLD) / SEQ_FADE_OUT)
		return
	if not _riser_started:
		_riser_started = true
		_music.stop()
		_riser_player.play()
	var gif_t := t - SEQ_GIF_START
	var stage := clampi(int(gif_t / SEQ_STAGE), 0, 4)
	var peak := t >= SEQ_PEAK
	var speed := 48.0 if peak else pow(2.0, float(stage))
	_gif_clock += delta * speed
	_gif_rect.texture = _gif_frames[int(_gif_clock * 12.5) % _gif_frames.size()]
	_gif_rect.modulate.a = clampf(gif_t / 0.8, 0.0, 1.0)
	_seq_black.color.a = 1.0
	var intensity := 1.0 if peak else float(stage) / 5.0
	var mat := _gif_rect.material as ShaderMaterial
	mat.set_shader_parameter("split", intensity * 0.045)
	mat.set_shader_parameter("boost", 1.0 + intensity * 0.55)
	var smat := _streak_rect.material as ShaderMaterial
	smat.set_shader_parameter("intensity", intensity)
	var zoom := 1.0 + intensity * 0.10 + (sin(t * 26.0) * 0.02 if peak else 0.0)
	_gif_rect.scale = Vector2.ONE * zoom
	_gif_rect.position = Vector2(randf_range(-7.0, 7.0), randf_range(-5.0, 5.0)) * intensity if peak else Vector2.ZERO
	# Vibrazione DualSense sempre piu' forte a ogni stage di velocita'
	# della GIF tunnel (x1..x16, poi picco x48), fino all'esplosione.
	if t < SEQ_EXPLOSION:
		var vib_level := 5 if peak else stage
		if vib_level != _vib_level:
			_vib_level = vib_level
			var strengths := [[0.15, 0.05], [0.30, 0.15], [0.50, 0.30],
				[0.70, 0.50], [0.90, 0.75], [1.0, 1.0]]
			_vibrate(strengths[vib_level][0], strengths[vib_level][1], 2.1)
	if t >= SEQ_EXPLOSION:
		# Fine senza fade-out e senza taglio: esplosione visiva + SF2 che
		# si apre direttamente sull'inizio dell'obby (gia' vivo sotto).
		if not _explosion_started:
			_explosion_started = true
			_riser_player.stop()
			_vibrate(1.0, 1.0, 1.2)  # Esplosione finale: vibrazione forte.
			_explosion_player.play()
			_explosion_particles.restart()
			_start_game_continuous()
		var b := clampf((t - SEQ_EXPLOSION) / 1.2, 0.0, 1.0)
		var emat := _explosion_rect.material as ShaderMaterial
		emat.set_shader_parameter("boom", b)
		_gif_rect.position = Vector2(randf_range(-16.0, 16.0), randf_range(-11.0, 11.0)) * (1.0 - b)
		_gif_rect.scale = Vector2.ONE * (1.10 + b * 0.35)
		# Il tunnel si dissolve nell'obby: GIF e nero via, streaks che
		# calano mentre quelle dell'obby continuano lo stesso movimento.
		_gif_rect.modulate.a = 1.0 - clampf(b * 1.35, 0.0, 1.0)
		_seq_black.color.a = 1.0 - clampf(b * 1.2, 0.0, 1.0)
		smat.set_shader_parameter("intensity", 1.0 - b * 0.85)
	if t >= SEQ_END and not _seq_done:
		_seq_done = true
		_seq_black.visible = false
		_gif_rect.visible = false
		_streak_rect.visible = false
		_explosion_rect.visible = false

func _build_presenter() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_presenter_bg = ColorRect.new()
	_presenter_bg.color = Color(0, 0, 0, 1)
	_presenter_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_presenter_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_presenter_bg)
	_presenter_label = _make_label(PRESENTER_TEXT, 42, Color(1, 1, 1, 1))
	_presenter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_presenter_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_presenter_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_presenter_label)
	_fade = _presenter_bg

func _process(delta: float) -> void:
	_time += delta
	if _seq_time >= 0.0:
		_process_sequence(delta)
	if _transitioned:
		return  # Ormai si gioca: il mondo splash non esiste piu'.
	# Presenter: nero, testo bianco, poi dissolvenza alla splash synthwave.
	var text_alpha := clampf((_time - 0.25) / 0.65, 0.0, 1.0)
	if _time > 1.75:
		text_alpha = clampf(1.0 - (_time - 1.75) / 0.45, 0.0, 1.0)
	_presenter_label.modulate.a = text_alpha
	_presenter_bg.color.a = clampf(1.0 - (_time - 1.9) / 0.75, 0.0, 1.0)
	_presenter_bg.visible = _presenter_bg.color.a > 0.001
	_presenter_label.visible = text_alpha > 0.001
	if _seq_time < SEQ_HOLD:
		_music.volume_db = lerpf(-24.0, -7.0, clampf((_time - 1.9) / 1.6, 0.0, 1.0))

	# Avvicinamento cinematografico al testo, come nei prototipi:
	# titolo+descrizione partono lontani/piccoli, la camera li raggiunge
	# durante splash e caricamento, poi si assestano sopra il menu.
	var approach := clampf((_time - 1.9) / 2.4, 0.0, 1.0)
	var approach_ease := 1.0 - pow(1.0 - approach, 3.0)
	var loading_push := clampf((_time - LOADING_START) / LOADING_DURATION, 0.0, 1.0)
	var settle := clampf((_time - LOADING_START - LOADING_DURATION) / 0.85, 0.0, 1.0)
	var settle_ease := settle * settle * (3.0 - 2.0 * settle)
	var group_scale := lerpf(0.58, 1.14, approach_ease)
	group_scale = lerpf(group_scale, 1.21, loading_push * loading_push)
	group_scale = lerpf(group_scale, 1.03, settle_ease)
	var breathe := 1.0 + sin(_time * 1.25) * 0.008
	_title_group.scale = Vector2.ONE * group_scale * breathe
	_title_group.position.y = lerpf(-26.0, 14.0, approach_ease) + loading_push * 5.0
	_title_group.position.y = lerpf(_title_group.position.y, -10.0, settle_ease) + 50.0
	_title_group.rotation = sin(_time * 0.45) * 0.004
	_title_2d.scale = Vector2.ONE
	_title_2d.position.y = -20.0 + sin(_time * 1.1) * 3.0
	_subtitle.modulate.a = clampf((_time - 2.55) / 0.8, 0.0, 1.0) * 0.95
	_subtitle_band.modulate.a = _subtitle.modulate.a

	# Caricamento con suono, poi menu. Titolo e descrizione restano.
	if _time >= LOADING_START and not _loading_started:
		_loading_started = true
		_loading_player.play()
	if _loading_started and not _menu_shown:
		var p := clampf((_time - LOADING_START) / LOADING_DURATION, 0.0, 1.0)
		var eased := p * p * (3.0 - 2.0 * p)
		_loading_ui.modulate.a = clampf((_time - LOADING_START) / 0.45, 0.0, 1.0)
		_loading_fill.offset_right = -226.0 + 452.0 * eased
		_loading_fill.color = Color.html("#FF2D95").lerp(Color(0.15, 0.90, 1.0), eased * eased)
		_loading_percent.text = str(int(round(eased * 100.0))) + "%"
		if p >= 1.0:
			_menu_shown = true
			_menu_time = _time
			_menu_ui.visible = true
			_btn_gioca.grab_focus.call_deferred()
	if _menu_shown:
		var mp := clampf((_time - LOADING_START - LOADING_DURATION) / 0.65, 0.0, 1.0)
		_menu_ui.modulate.a = mp
		_menu_ui.pivot_offset = Vector2(160.0, 76.0)
		_menu_ui.scale = Vector2.ONE * lerpf(0.92, 1.0, mp)
		_menu_ui.position.y = 478.0 + (1.0 - mp) * 26.0
		_loading_ui.modulate.a = 1.0 - mp
		_loading_ui.visible = mp < 1.0
		for dot in _dots:
			dot.visible = mp < 0.5
		# Bordo animato e glow pulsante sul pulsante attivo (hover o focus).
		for btn: Button in [_btn_gioca, _btn_esci]:
			var active: bool = btn.is_hovered() or btn.has_focus()
			var accent := btn.get_meta("accent") as Color
			var pulse := 0.5 + 0.5 * sin(_time * 6.0)
			for state in ["normal", "hover", "focus"]:
				var box := btn.get_theme_stylebox(state) as StyleBoxFlat
				if box:
					box.border_color = accent.lerp(Color(1, 1, 1), 0.35 + pulse * 0.55) if active else accent
					box.set_border_width_all(4 if active else 2)
					box.shadow_size = int(20.0 + pulse * 14.0) if active else 6
					box.shadow_color = accent
		# Demo automatica per le anteprime: hover su ESCI, torna su GIOCA, avvia.
		if _demo and not _starting:
			var dt := _time - _menu_time
			if _demo_stage == 0 and dt > 0.8:
				_demo_stage = 1
				_btn_esci.grab_focus()
			elif _demo_stage == 1 and dt > 1.7:
				_demo_stage = 2
				_btn_gioca.grab_focus()
			elif _demo_stage == 2 and dt > 2.6:
				_demo_stage = 3
				_on_gioca()

	for i in _dots.size():
		var phase := fmod(_time * 1000.0 / 1100.0 + float(i) * 0.22, 1.0)
		var glow := 0.25 + 0.75 * pow(maxf(0.0, sin(phase * PI)), 2.0)
		_dots[i].modulate = Color(1, 1, 1, glow)

	for k in _shooting_stars.size():
		_shooting_timers[k] -= delta
		if _shooting_timers[k] <= 0.0:
			var star := _shooting_stars[k]
			star.position += Vector3(19.0, -8.0, 0.0) * delta
			var mat := star.mesh.material as StandardMaterial3D
			mat.albedo_color.a = clampf(mat.albedo_color.a + delta * 4.0, 0.0, 0.98)
			if star.position.x > 22.0:
				star.position = Vector3(-19.0, randf_range(11.0, 17.0), -36.0)
				mat.albedo_color.a = 0.0
				_shooting_timers[k] = randf_range(2.2, 4.5)

	# Particelle verso camera, riciclate in fondo.
	for i in _particle_pos.size():
		var pos := _particle_pos[i]
		pos.z += _particle_speed[i] * delta
		if pos.z > 7.5:
			pos = Vector3(randf_range(-17.0, 17.0), randf_range(0.3, 13.0), -38.0)
		_particle_pos[i] = pos
		var stretch := 1.0 + _particle_speed[i] * 0.12
		_particles.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(1.0, 1.0, stretch)), pos))

	# Camera bassa sull'orizzonte: avanza piano, parallasse col mouse.
	var vp := get_viewport()
	if vp == null:
		return
	var view := vp.get_visible_rect().size
	var mouse := vp.get_mouse_position()
	var mx := 0.0
	var my := 0.0
	if view.x > 0.0 and view.y > 0.0:
		mx = clampf((mouse.x / view.x) * 2.0 - 1.0, -1.0, 1.0)
		my = clampf((mouse.y / view.y) * 2.0 - 1.0, -1.0, 1.0)
	var reveal := clampf((_time - 1.9) / 4.8, 0.0, 1.0)
	var reveal_ease := reveal * reveal * (3.0 - 2.0 * reveal)
	var cam_settle := clampf((_time - LOADING_START - LOADING_DURATION) / 0.85, 0.0, 1.0)
	var cam_z := lerpf(13.4, 5.9, reveal_ease)
	cam_z = lerpf(cam_z, 6.7, cam_settle)
	var cam_y := lerpf(1.65, 2.55, reveal_ease) - my * 0.28 + sin(_time * 0.7) * 0.05
	var target := Vector3(mx * 0.75, cam_y, cam_z)
	_camera.position = _camera.position.lerp(target, clampf(delta * 3.2, 0.0, 1.0))
	_camera.fov = lerpf(lerpf(72.0, 52.0, reveal_ease), 55.0, cam_settle)
	_camera.look_at(Vector3(mx * 1.5, lerpf(3.2, 3.75, reveal_ease) - my * 0.5, -20.0))
