class_name Main
extends Node3D

# Orquestrador da fatia jogável:
# - monta o cenário (floresta jurássica densa + caminho sinuoso -> clareira do chefe)
# - cria o herói e gerencia o fluxo: VIAGEM -> HORDA -> AVANÇO -> CHEFE -> RESGATE -> VITÓRIA
# - no fim da clareira há uma JAULA com um filhote preso; ao derrotar o chefe e
#   se aproximar, a jaula abre e o filhote (Companion) é libertado e segue o herói.
# Tudo construído por código para abrir e rodar sem depender do editor.

const CAM_DISTANCE := 26.0
const CAM_ROTATION := Vector3(-45, 45, 0)
const CAM_ORTHO_SIZE := 20.0
const HORDE_COUNT := 7

# Caminho (espaço local do nível; -Z local = "para cima na tela", rumo ao fim).
const PATH_HALF_WIDTH := 4.5
const PATH_START_Z := 12.0       # início do caminho (herói)
const PATH_HORDE_Z := -80.0      # onde a horda aguarda (~15s de caminhada)
const PATH_ARENA_Z := -118.0     # centro da clareira do chefe
const ARENA_RADIUS := 15.0
const HORDE_TRIGGER_DIST := 20.0 # o herói chega perto -> a horda surge
const BOSS_TRIGGER_DIST := 16.0  # o herói entra na clareira -> o chefe surge
const CAGE_TRIGGER_DIST := 3.4   # o herói chega na jaula -> ela abre
const REF_SPEED := 7.0           # só para estimar o tempo de caminhada

enum Phase { TRAVEL, HORDE, ADVANCE, BOSS, RESCUE, VICTORY, DEFEAT }

var player: Player
var camera: Camera3D
var hud: HUD
var boss: Enemy
var companion: Companion

var phase: int = Phase.TRAVEL
var alive_enemies := 0
var _pending_xp := 0          # XP acumulado dos inimigos derrotados antes do resgate
var _cam_offset := Vector3.ZERO
var _level: Node3D
var _horde_local := Vector3.ZERO
var _arena_local := Vector3.ZERO
var _cage_world := Vector3.ZERO
var _cage_bars: Node3D
var _leaf_mats: Array = []
var _trunk_mat: StandardMaterial3D
var _msg_token := 0

func _ready() -> void:
	randomize()
	_build_environment()
	_build_camera()
	_build_player()
	_build_hud()
	add_child(PauseMenu.new())   # menu de pausa (ESC)
	# Autoteste headless do fluxo (chefe -> resgate -> jaula -> companheiro).
	# Rodar com: godot --headless --path <proj> -- --selftest
	if "--selftest" in OS.get_cmdline_user_args():
		_run_selftest()
		return
	_begin_travel()
	print("[DinoDungeons] Caminho até a horda ≈ %.0f u  (~%.0fs a %.0f u/s)"
		% [_path_length_to(PATH_HORDE_Z), _path_length_to(PATH_HORDE_Z) / REF_SPEED, REF_SPEED])

# ===========================================================================
# Geometria do caminho sinuoso
func _path_x(z: float) -> float:
	var p := PATH_START_Z - z                  # distância percorrida desde o início
	var total := PATH_START_Z - PATH_ARENA_Z
	var t := clampf(p / total, 0.0, 1.0)
	var meander := 9.5 * sin(p * 0.055) + 5.0 * sin(p * 0.12 + 1.7)
	var taper := smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.86, 1.0, t))
	return meander * taper

func _path_point(z: float) -> Vector3:
	return Vector3(_path_x(z), 0.0, z)

func _path_length_to(z_end: float) -> float:
	var length := 0.0
	var prev := _path_point(PATH_START_Z)
	var z := PATH_START_Z
	while z > z_end:
		z = maxf(z_end, z - 1.0)
		var pt := _path_point(z)
		length += prev.distance_to(pt)
		prev = pt
	return length

func _in_arena(p: Vector3) -> bool:
	return Vector2(p.x, p.z).distance_to(Vector2(_arena_local.x, _arena_local.z)) < ARENA_RADIUS - 0.5

# ===========================================================================
# Construção do cenário
func _build_environment() -> void:
	# --- Atmosfera estilo Minecraft Dungeons: cores vivas + névoa leve + glow ---
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.15, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.6, 0.54)   # neutro levemente quente (verde mais "folha")
	env.ambient_light_energy = 1.0

	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.68, 0.64)       # névoa clara, quase neutra
	env.fog_density = 0.008

	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_strength = 0.95
	env.glow_bloom = 0.12
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.0

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.02
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.25

	we.environment = env
	add_child(we)

	# --- Luzes ---
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -50, 0)
	sun.light_color = Color(1.0, 0.95, 0.8)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, 130, 0)
	fill.light_color = Color(0.72, 0.7, 0.62)
	fill.light_energy = 0.35
	add_child(fill)

	# --- Raiz do cenário: -Z local aponta para "cima na tela" (rumo ao fim) ---
	var cam_basis := Basis.from_euler(Vector3(
		deg_to_rad(CAM_ROTATION.x), deg_to_rad(CAM_ROTATION.y), deg_to_rad(CAM_ROTATION.z)))
	var fwd := -cam_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_level = Node3D.new()
	_level.transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), Vector3.ZERO)
	add_child(_level)

	_horde_local = _path_point(PATH_HORDE_Z)
	_horde_local.y = 0.2
	_arena_local = _path_point(PATH_ARENA_Z)
	_arena_local.y = 0.2

	_build_materials()
	_build_ground()
	_build_path()
	_build_forest()
	_build_corridor_collision()
	_build_arena()
	_build_arena_ring()
	_build_cage()
	_build_boundary()

func _build_materials() -> void:
	# Paleta de materiais compartilhados (mantém o desempenho com muitas árvores).
	_leaf_mats = []
	var greens := [
		Color(0.20, 0.70, 0.25), Color(0.30, 0.80, 0.30), Color(0.15, 0.58, 0.22),
		Color(0.38, 0.85, 0.40), Color(0.18, 0.65, 0.45), Color(0.45, 0.80, 0.30)]
	for c in greens:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		_leaf_mats.append(m)
	_trunk_mat = StandardMaterial3D.new()
	_trunk_mat.albedo_color = Color(0.42, 0.28, 0.16)
	_trunk_mat.roughness = 1.0

# Caixa utilitária (placeholder de arte) — devolve um MeshInstance3D já pronto.
func _box(size: Vector3, pos: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = pos
	return m

func _build_ground() -> void:
	var center_z := (PATH_START_Z + PATH_ARENA_Z) * 0.5 - 6.0
	var len_z := (PATH_START_Z - PATH_ARENA_Z) + 60.0

	var body := StaticBody3D.new()
	_level.add_child(body)
	var mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(70.0, len_z)
	mesh.mesh = pm
	mesh.material_override = _grass_material()
	mesh.position = Vector3(0, 0, center_z)
	body.add_child(mesh)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(70.0, 0.4, len_z)
	col.shape = shape
	col.position = Vector3(0, -0.2, center_z)
	body.add_child(col)

# Grama procedural: ruído mapeado num gradiente de verdes (quebra o "chão chapado").
func _grass_material() -> StandardMaterial3D:
	var grad := Gradient.new()
	grad.set_color(0, Color(0.24, 0.38, 0.17))
	grad.set_color(1, Color(0.52, 0.68, 0.32))
	grad.add_point(0.5, Color(0.4, 0.56, 0.26))
	var ntex := NoiseTexture2D.new()
	ntex.width = 512
	ntex.height = 512
	ntex.seamless = true
	ntex.color_ramp = grad
	var noise := FastNoiseLite.new()
	noise.frequency = 0.03
	ntex.noise = noise
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ntex
	mat.uv1_scale = Vector3(26, 26, 1)
	mat.roughness = 1.0
	return mat

func _build_path() -> void:
	# Trilha de terra batida seguindo a curva do caminho.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.47, 0.30)
	mat.roughness = 1.0
	var z := PATH_START_Z + 6.0
	while z > PATH_ARENA_Z:
		var p := _path_point(z)
		var seg := _box(Vector3(PATH_HALF_WIDTH * 2.0 + 1.0, 0.08, 3.4), Vector3(p.x, 0.04, p.z), mat)
		var dir := _path_point(z - 1.0) - p
		dir.y = 0.0
		if dir.length() > 0.001:
			seg.rotation.y = atan2(dir.x, dir.z)
		_level.add_child(seg)
		z -= 2.8

func _build_forest() -> void:
	# Faixa densa de árvores dos dois lados, deixando livres o caminho e a clareira.
	var z := PATH_START_Z + 10.0
	while z > PATH_ARENA_Z - ARENA_RADIUS:
		var cx := _path_x(z)
		for side in [-1.0, 1.0]:
			if randf() < 0.5:
				_make_bush(Vector3(cx + side * randf_range(PATH_HALF_WIDTH + 0.2, PATH_HALF_WIDTH + 1.6), 0, z + randf_range(-1, 1)))
			if randf() < 0.12:
				_make_rock(Vector3(cx + side * randf_range(PATH_HALF_WIDTH + 1.5, PATH_HALF_WIDTH + 6.0), 0, z + randf_range(-1.5, 1.5)))
			for r in 4:
				if randf() > 0.72:
					continue
				var off := PATH_HALF_WIDTH + 1.6 + r * randf_range(2.6, 3.3)
				var tp := Vector3(cx + side * off, 0, z + randf_range(-1.4, 1.4))
				if _in_arena(tp):
					continue
				_make_tree(tp)
		z -= randf_range(2.4, 3.0)

func _build_arena() -> void:
	var c := _arena_local
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.28, 0.26)
	mat.roughness = 1.0
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = ARENA_RADIUS
	cyl.bottom_radius = ARENA_RADIUS
	cyl.height = 0.12
	disc.mesh = cyl
	disc.material_override = mat
	disc.position = Vector3(c.x, 0.06, c.z)
	_level.add_child(disc)

	for i in 8:
		var a := TAU * float(i) / 8.0
		_make_glow_plant(c + Vector3(cos(a), 0, sin(a)) * (ARENA_RADIUS - 1.5))

	for _i in 14:
		var gz := randf_range(PATH_ARENA_Z + 6.0, PATH_START_Z)
		var s := -1.0 if randf() < 0.5 else 1.0
		var gx := _path_x(gz) + s * randf_range(PATH_HALF_WIDTH - 0.5, PATH_HALF_WIDTH + 1.0)
		_make_glow_plant(Vector3(gx, 0, gz))

func _build_arena_ring() -> void:
	var c := _arena_local

	# Barreira de colisão na borda; vão estreito na entrada (lado +Z, virado ao caminho).
	var n := 44
	for i in n:
		var a := TAU * float(i) / float(n)
		if sin(a) > 0.0 and absf(cos(a)) < 0.42:
			continue
		var p := c + Vector3(cos(a), 0, sin(a)) * ARENA_RADIUS
		p.y = 1.5
		_collider_post(p)

	# Árvores decorativas (sem colisão) preenchendo o contorno da clareira.
	var steps := 60
	for i in steps:
		var a := TAU * float(i) / float(steps)
		if sin(a) > 0.0 and absf(cos(a)) < 0.5:
			continue
		for r in 4:
			if randf() < 0.85:
				var rad := ARENA_RADIUS + 1.0 + r * randf_range(2.3, 3.2)
				var ja := a + randf_range(-0.05, 0.05)
				_make_tree(c + Vector3(cos(ja) * rad, 0, sin(ja) * rad), false)

# Jaula com o filhote preso, no fundo da clareira (oposto à entrada).
func _build_cage() -> void:
	var cpos := _arena_local + Vector3(0, 0, -7.0)
	_cage_world = _level.to_global(cpos)

	var cage := Node3D.new()
	cage.position = cpos
	_level.add_child(cage)

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.22, 0.2, 0.26)
	dark.roughness = 0.85
	var bar_mat := StandardMaterial3D.new()
	bar_mat.albedo_color = Color(0.6, 0.6, 0.66)
	bar_mat.metallic = 0.6
	bar_mat.roughness = 0.35

	cage.add_child(_box(Vector3(3.0, 0.3, 3.0), Vector3(0, 0.15, 0), dark))   # base
	cage.add_child(_box(Vector3(3.0, 0.3, 3.0), Vector3(0, 3.0, 0), dark))    # topo

	# Barras (guardadas para sumirem ao abrir).
	_cage_bars = Node3D.new()
	cage.add_child(_cage_bars)
	var half := 1.4
	var count := 5
	for i in count:
		var u := lerpf(-half, half, float(i) / float(count - 1))
		_cage_bars.add_child(_box(Vector3(0.12, 2.7, 0.12), Vector3(u, 1.5, -half), bar_mat))
		_cage_bars.add_child(_box(Vector3(0.12, 2.7, 0.12), Vector3(u, 1.5, half), bar_mat))
		_cage_bars.add_child(_box(Vector3(0.12, 2.7, 0.12), Vector3(-half, 1.5, u), bar_mat))
		_cage_bars.add_child(_box(Vector3(0.12, 2.7, 0.12), Vector3(half, 1.5, u), bar_mat))

	# O filhote preso. Fica como filho do Main (world space) para poder seguir depois.
	companion = Companion.new()
	add_child(companion)
	companion.global_position = _cage_world
	companion.evolved.connect(_on_companion_evolved)

func _build_boundary() -> void:
	var back := StaticBody3D.new()
	back.position = Vector3(0, 1.5, PATH_START_Z + 3.0)
	back.collision_layer = 2
	back.collision_mask = 0
	_level.add_child(back)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0 * PATH_HALF_WIDTH + 8.0, 3.0, 0.6)
	col.shape = shape
	back.add_child(col)

func _collider_post(pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = 2     # camada "paredes": só o herói colide (inimigos atravessam)
	body.collision_mask = 0
	_level.add_child(body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.6, 3.0, 2.6)
	col.shape = shape
	body.add_child(col)

# Muro invisível CONTÍNUO dos dois lados do caminho sinuoso (sem vãos).
func _build_corridor_collision() -> void:
	var z := PATH_START_Z + 4.0
	while z > PATH_ARENA_Z + ARENA_RADIUS:
		var cx := _path_x(z)
		_collider_post(Vector3(cx - (PATH_HALF_WIDTH + 1.0), 1.5, z))
		_collider_post(Vector3(cx + (PATH_HALF_WIDTH + 1.0), 1.5, z))
		z -= 2.2

# ---------------------------------------------------------------------------
# Vegetação: modelos do Kenney Nature Kit (CC0). A colisão de caixa segue
# definindo as "paredes" do caminho; o modelo entra só como visual.
const NATURE := "res://assets/nature/"
const TREE_MODELS := [
	"tree_default.glb", "tree_oak.glb", "tree_detailed.glb", "tree_fat.glb",
	"tree_tall.glb", "tree_thin.glb", "tree_plateau.glb",
	"tree_pineTallA.glb", "tree_pineTallB.glb", "tree_pineTallC.glb",
	"tree_pineRoundA.glb", "tree_pineRoundB.glb", "tree_pineDefaultA.glb",
	"tree_palmTall.glb", "tree_palmDetailedTall.glb",
]
const BUSH_MODELS := [
	"plant_bush.glb", "plant_bushDetailed.glb", "plant_bushLarge.glb", "plant_bushSmall.glb",
	"grass_large.glb", "grass_leafsLarge.glb", "flower_redA.glb", "flower_yellowA.glb",
	"flower_purpleA.glb", "mushroom_redGroup.glb",
]
const ROCK_MODELS := [
	"rock_largeA.glb", "rock_largeB.glb", "rock_largeC.glb", "rock_tallA.glb",
	"rock_tallC.glb", "stone_largeA.glb", "stone_largeC.glb",
]

func _spawn_model(parent: Node3D, file: String, scale_min: float, scale_max: float) -> void:
	var ps: PackedScene = load(NATURE + file)
	if ps == null:
		return
	var m: Node3D = ps.instantiate()
	m.scale = Vector3.ONE * randf_range(scale_min, scale_max)
	parent.add_child(m)

func _make_tree(pos: Vector3, _with_collider := true) -> void:
	# Árvores são só visuais; a contenção do caminho é o muro contínuo invisível.
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = randf() * TAU
	_level.add_child(root)
	_spawn_model(root, TREE_MODELS[randi() % TREE_MODELS.size()], 3.5, 4.5)

func _make_rock(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = randf() * TAU
	_level.add_child(root)
	_spawn_model(root, ROCK_MODELS[randi() % ROCK_MODELS.size()], 2.5, 4.0)

func _make_bush(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = randf() * TAU
	_level.add_child(root)
	_spawn_model(root, BUSH_MODELS[randi() % BUSH_MODELS.size()], 4.0, 6.5)

func _make_glow_plant(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	_level.add_child(root)

	var colors := [Color(0.3, 0.9, 1.0), Color(0.7, 0.4, 1.0), Color(1.0, 0.8, 0.3), Color(0.4, 1.0, 0.6)]
	var glow_col: Color = colors[randi() % colors.size()]

	var stem_mat := StandardMaterial3D.new()
	stem_mat.albedo_color = Color(0.85, 0.85, 0.8)
	root.add_child(_box(Vector3(0.16, 0.5, 0.16), Vector3(0, 0.25, 0), stem_mat))

	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = glow_col
	cap_mat.emission_enabled = true
	cap_mat.emission = glow_col
	cap_mat.emission_energy_multiplier = 3.0
	var cap := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.6
	cap.mesh = sm
	cap.material_override = cap_mat
	cap.position = Vector3(0, 0.6, 0)
	root.add_child(cap)

	var light := OmniLight3D.new()
	light.light_color = glow_col
	light.light_energy = 1.2
	light.omni_range = 4.0
	light.position = Vector3(0, 0.7, 0)
	root.add_child(light)

# ===========================================================================
# Câmera, herói e HUD
func _build_camera() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = CAM_ORTHO_SIZE
	camera.rotation_degrees = CAM_ROTATION
	camera.near = 0.05
	camera.far = 200.0
	add_child(camera)
	_cam_offset = camera.global_transform.basis.z * CAM_DISTANCE

func _build_player() -> void:
	player = Player.new()
	add_child(player)
	player.global_position = _level.to_global(Vector3(0, 0.1, PATH_START_Z))
	player.camera = camera
	player.died.connect(_on_player_died)
	camera.global_position = player.global_position + _cam_offset

func _build_hud() -> void:
	hud = HUD.new()
	add_child(hud)
	player.health_changed.connect(hud.set_health)
	player.class_changed.connect(hud.set_class)
	hud.set_class(player.data)
	hud.set_health(player.current_health, player.data.max_health)

# ===========================================================================
# Loop e fluxo (viagem -> horda -> avanço -> chefe -> resgate)
func _process(delta: float) -> void:
	if camera and is_instance_valid(player):
		var target_pos: Vector3 = player.global_position + _cam_offset
		camera.global_position = camera.global_position.lerp(target_pos, 1.0 - pow(0.001, delta))

	match phase:
		Phase.TRAVEL:
			if is_instance_valid(player) and player.global_position.distance_to(_level.to_global(_horde_local)) < HORDE_TRIGGER_DIST:
				_start_horde()
		Phase.ADVANCE:
			if is_instance_valid(player) and player.global_position.distance_to(_level.to_global(_arena_local)) < BOSS_TRIGGER_DIST:
				_start_boss()
		Phase.RESCUE:
			if is_instance_valid(player) and player.global_position.distance_to(_cage_world) < CAGE_TRIGGER_DIST:
				_open_cage()

	if boss and is_instance_valid(boss):
		hud.set_boss(true, boss.current_health, boss.max_health, "CHEFE — T-REX VERMELHO")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R:
			get_tree().reload_current_scene()
		elif event.physical_keycode == KEY_I:
			hud.toggle_inventory()
		elif event.physical_keycode == KEY_K:
			# DEBUG: elimina os inimigos vivos (para testar o fluxo rapidamente).
			for e in get_tree().get_nodes_in_group("enemies"):
				if e.has_method("take_damage"):
					e.take_damage(99999.0)

func _begin_travel() -> void:
	phase = Phase.TRAVEL
	_update_info()

func _start_horde() -> void:
	phase = Phase.HORDE
	for _i in HORDE_COUNT:
		# Espalha a horda ao longo do caminho e na largura (não nasce colada).
		var off := Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-9.0, 9.0))
		_spawn_enemy_at(_horde_local + off, false)
	_update_info()

func _start_boss() -> void:
	phase = Phase.BOSS
	_spawn_enemy_at(_arena_local, true)
	_update_info()

func _spawn_enemy_at(local: Vector3, is_boss: bool) -> Enemy:
	var e: Enemy = Boss.new() if is_boss else Enemy.new()
	e.is_boss = is_boss
	e.target = player
	add_child(e)
	e.global_position = _level.to_global(local)
	e.died.connect(_on_enemy_died)
	alive_enemies += 1
	if is_boss:
		boss = e
	return e

func _on_enemy_died(enemy: Enemy) -> void:
	alive_enemies = maxi(0, alive_enemies - 1)
	if enemy == boss:
		boss = null
		hud.set_boss(false)
	# XP do companheiro: se já está solto, ganha na hora; senão, acumula para ser
	# creditado ao ser libertado (ele "cresce" com a batalha que o soltou).
	var xp_value := 40 if enemy.is_boss else 15
	if companion and companion.state == Companion.State.FOLLOWING:
		companion.gain_xp(xp_value)
		_update_companion_hud()
	else:
		_pending_xp += xp_value
	_update_info()
	if alive_enemies <= 0:
		_on_wave_cleared()

func _on_wave_cleared() -> void:
	if phase == Phase.HORDE:
		phase = Phase.ADVANCE
		_update_info()
	elif phase == Phase.BOSS:
		# Chefe derrotado: agora é resgatar o filhote na jaula.
		phase = Phase.RESCUE
		_update_info()

# Herói chegou na jaula: abre as barras e liberta o companheiro.
func _open_cage() -> void:
	phase = Phase.VICTORY
	if is_instance_valid(_cage_bars):
		var tw := create_tween()
		tw.tween_property(_cage_bars, "position:y", 4.0, 0.5)
		tw.parallel().tween_property(_cage_bars, "scale", Vector3(1, 0.05, 1), 0.5)
		tw.tween_callback(_cage_bars.queue_free)
	companion.target = player
	companion.free_from_cage()
	if _pending_xp > 0:
		companion.gain_xp(_pending_xp)   # cresce com a experiência da batalha que o libertou
		_pending_xp = 0
	_update_companion_hud()
	_update_info()

func _on_player_died() -> void:
	phase = Phase.DEFEAT
	_update_info()

func _on_companion_evolved(_level: int) -> void:
	_update_companion_hud()

func _update_companion_hud() -> void:
	if companion:
		hud.set_companion("Companheiro: %s  Nv.%d" % [companion.stage_name(), companion.level])

func _update_info() -> void:
	var fase := ""
	match phase:
		Phase.TRAVEL:
			fase = "Explorando"
		Phase.HORDE:
			fase = "Horda"
		Phase.ADVANCE:
			fase = "Avançando"
		Phase.BOSS:
			fase = "CHEFE"
		Phase.RESCUE:
			fase = "Resgate — aproxime-se da jaula"
		Phase.VICTORY:
			fase = "Vitória"
		Phase.DEFEAT:
			fase = "Derrota"
	hud.set_info("Fase: %s   •   Dinos restantes: %d" % [fase, alive_enemies])

# ---------------------------------------------------------------------------
# Mensagens centrais desativadas a pedido. Helpers mantidos para reativar fácil:
# basta chamar _flash_message(texto, segundos) ou _show_message(texto).
func _flash_message(text: String, secs: float) -> void:
	_msg_token += 1
	var my := _msg_token
	hud.show_message(text)
	await get_tree().create_timer(secs).timeout
	if is_instance_valid(hud) and _msg_token == my:
		hud.hide_message()

func _show_message(text: String) -> void:
	_msg_token += 1
	hud.show_message(text)

# ---------------------------------------------------------------------------
# Autoteste headless: chefe -> resgate -> jaula aberta -> companheiro seguindo.
func _run_selftest() -> void:
	await get_tree().process_frame
	await _selftest_bite_los()
	_selftest_roll_iframes()
	await _selftest_mage_teleport()
	await _selftest_enemy_leash()
	# Horda
	_start_horde()
	await get_tree().process_frame
	for e in get_tree().get_nodes_in_group("enemies"):
		e.take_damage(999999.0)
	await get_tree().process_frame
	assert(phase == Phase.ADVANCE, "esperado ADVANCE apos limpar a horda")
	# Chefe
	_start_boss()
	await get_tree().process_frame
	boss.take_damage(999999.0)
	await get_tree().process_frame
	await get_tree().process_frame
	assert(phase == Phase.RESCUE, "esperado RESCUE apos a morte do chefe")
	# Resgate
	player.global_position = _cage_world
	await get_tree().process_frame
	await get_tree().process_frame
	assert(phase == Phase.VICTORY, "esperado VICTORY apos abrir a jaula")
	assert(companion.state == Companion.State.FOLLOWING, "o companheiro deveria estar seguindo")
	assert(companion.level > 1, "o companheiro deveria ter evoluido com o XP da batalha")
	print("[SELFTEST] OK: horda+chefe -> resgate -> companheiro seguindo e evoluido (Nv.%d %s)"
		% [companion.level, companion.stage_name()])
	get_tree().quit()

# Regressão: a mordida do chefe NÃO deve atravessar parede; deve conectar sem parede.
func _selftest_bite_los() -> void:
	var b := Boss.new()
	b.target = player
	add_child(b)
	b.set_physics_process(false)   # controlamos a posição manualmente
	b.global_position = _level.to_global(_arena_local)
	player.global_position = b.global_position + Vector3(0, 0, 3.0)

	# Parede sólida entre o chefe e o herói.
	var wall := StaticBody3D.new()
	add_child(wall)
	wall.global_position = b.global_position + Vector3(0, 1.0, 1.5)
	var wcol := CollisionShape3D.new()
	var wshape := BoxShape3D.new()
	wshape.size = Vector3(8, 4, 0.6)
	wcol.shape = wshape
	wall.add_child(wcol)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var hp_before: float = player.current_health
	b._bite_attack()
	assert(player.current_health == hp_before, "mordida NAO deveria atravessar a parede")

	# Sem parede -> a mordida conecta.
	wall.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	b._bite_attack()
	assert(player.current_health < hp_before, "mordida com visada limpa deveria dar dano")

	b.queue_free()
	player.current_health = player.data.max_health
	# Volta o herói ao início para não disparar os gatilhos de proximidade no resto do teste.
	player.global_position = _level.to_global(Vector3(0, 0.1, PATH_START_Z))
	await get_tree().physics_frame
	print("[SELFTEST] OK: mordida bloqueada por parede / conecta sem parede")

# Regressão: durante a rolagem o herói é invulnerável (i-frames); fora dela, não.
func _selftest_roll_iframes() -> void:
	player.current_health = player.data.max_health
	var hp0: float = player.current_health
	player._roll_timer = 0.3            # simula rolagem em andamento
	player.take_damage(40.0)
	assert(player.current_health == hp0, "rolagem deveria ser invulneravel (i-frames)")
	player._roll_timer = 0.0
	player._invuln_timer = 0.3          # simula i-frames do teleporte
	player.take_damage(40.0)
	assert(player.current_health == hp0, "teleporte deveria ser invulneravel (i-frames)")
	player._invuln_timer = 0.0
	player.take_damage(40.0)
	assert(player.current_health < hp0, "sem esquiva o herói deveria tomar dano")
	player.current_health = player.data.max_health
	print("[SELFTEST] OK: i-frames da esquiva (rolagem e teleporte)")

# Regressão: o teleporte do mago move o herói e concede i-frames.
func _selftest_mage_teleport() -> void:
	player.set_class(3)   # mago (teleport_dodge)
	assert(player.data.teleport_dodge, "mago deveria ter teleport_dodge")
	player.global_position = _level.to_global(_arena_local)
	player._facing = Vector3(1, 0, 0)
	await get_tree().physics_frame
	var before := player.global_position
	player._do_teleport(player._facing)
	await get_tree().physics_frame
	assert(player.global_position.distance_to(before) > 1.0, "teleporte deveria mover o herói")
	assert(player._invuln_timer > 0.0, "teleporte deveria conceder i-frames")
	# Restaura para o resto do autoteste
	player.set_class(GameState.selected_class)
	player.global_position = _level.to_global(Vector3(0, 0.1, PATH_START_Z))
	player._invuln_timer = 0.0
	player._roll_cooldown = 0.0
	await get_tree().physics_frame
	print("[SELFTEST] OK: teleporte do mago (move + i-frames)")

# Regressão: inimigo longe demais é trazido para perto (anti-trava / anti soft-lock).
func _selftest_enemy_leash() -> void:
	var e := Enemy.new()
	e.target = player
	add_child(e)
	player.global_position = _level.to_global(_arena_local)
	e.global_position = player.global_position + Vector3(52, 0.2, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert(e.global_position.distance_to(player.global_position) < 30.0,
		"inimigo muito distante deveria ser teletransportado para perto")
	e.queue_free()
	player.global_position = _level.to_global(Vector3(0, 0.1, PATH_START_Z))
	await get_tree().physics_frame
	print("[SELFTEST] OK: anti-trava do inimigo (leash)")
