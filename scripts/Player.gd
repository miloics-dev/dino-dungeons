class_name Player
extends CharacterBody3D

# Herói controlado pelo jogador.
# - Move com WASD / setas (relativo à câmera isométrica)
# - Ataca com mouse esquerdo / J
# - Esquiva no Espaço: rolagem no chão (guerreiro/arqueiro/lanceiro) ou teleporte
#   espectral (mago) — ambos com invulnerabilidade (i-frames)
# A classe é escolhida no menu inicial (GameState.selected_class); sem troca em jogo.
# Os nós visuais e de colisão são montados por código em _build_visuals().

signal health_changed(current: float, maximum: float)
signal class_changed(data: ClassData)
signal died

const GRAVITY := 25.0
const ROLL_SPEED := 16.0
const ROLL_DURATION := 0.32
const ROLL_COOLDOWN := 0.6
const TELEPORT_DISTANCE := 4.0
const TELEPORT_IFRAMES := 0.25
const TELEPORT_COOLDOWN := 4.0   # mago: intervalo maior (teleporte é forte)

var data: ClassData
var current_health := 100.0
var camera: Camera3D           # definido pelo Main; usado p/ mover relativo à câmera
var alive := true

var _attack_timer := 0.0
var _facing := Vector3(0, 0, -1)
var _mesh_root: Node3D
var _material: StandardMaterial3D
var _base_color := Color.WHITE   # cor do corpo (da classe ou customizada)
var _slash_mesh: MeshInstance3D
var _hit_flash := 0.0
var _attack_anim := 0.0
var _roll_timer := 0.0          # > 0 enquanto rola (e está invulnerável)
var _roll_cooldown := 0.0
var _roll_dir := Vector3.ZERO
var _roll_requested := false
var _invuln_timer := 0.0        # i-frames sem movimento (usado pelo teleporte do mago)

func _ready() -> void:
	_build_visuals()
	set_class(GameState.selected_class)
	_apply_customization()

func _build_visuals() -> void:
	collision_layer = 1
	collision_mask = 1 | 2   # colide com o chão (camada 1) e as paredes (camada 2)
	# Colisão em cápsula
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.5
	shape.height = 1.8
	col.shape = shape
	col.position.y = 0.9
	add_child(col)

	# Raiz visual: giramos só ela para "olhar" na direção do movimento
	_mesh_root = Node3D.new()
	add_child(_mesh_root)

	_material = StandardMaterial3D.new()

	# Corpo (cápsula)
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.5
	capsule.height = 1.8
	body.mesh = capsule
	body.material_override = _material
	body.position.y = 0.9
	_mesh_root.add_child(body)

	# Indicador de "frente" (para onde o herói está virado). Frente local = -Z.
	var nose := MeshInstance3D.new()
	var nose_mesh := BoxMesh.new()
	nose_mesh.size = Vector3(0.34, 0.34, 0.55)
	nose.mesh = nose_mesh
	nose.material_override = _material
	nose.position = Vector3(0, 1.15, -0.55)
	_mesh_root.add_child(nose)

	# Efeito de golpe corpo a corpo (fica visível por um instante ao atacar)
	_slash_mesh = MeshInstance3D.new()
	var slash := BoxMesh.new()
	slash.size = Vector3(2.2, 0.1, 1.6)
	_slash_mesh.mesh = slash
	var slash_mat := StandardMaterial3D.new()
	slash_mat.albedo_color = Color(1, 1, 1, 0.55)
	slash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slash_mesh.material_override = slash_mat
	_slash_mesh.position = Vector3(0, 1.0, -1.3)
	_slash_mesh.visible = false
	_mesh_root.add_child(_slash_mesh)

func _physics_process(delta: float) -> void:
	if not alive:
		return
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_attack_anim = maxf(0.0, _attack_anim - delta)
	_roll_cooldown = maxf(0.0, _roll_cooldown - delta)
	_invuln_timer = maxf(0.0, _invuln_timer - delta)

	# Iniciar esquiva (rolagem ou teleporte), se pedida e disponível
	if _roll_requested:
		_roll_requested = false
		_try_dodge()

	# Durante a rolagem: dash invulnerável; ignora movimento e ataque normais.
	if _roll_timer > 0.0:
		_roll_timer -= delta
		velocity.x = _roll_dir.x * ROLL_SPEED
		velocity.z = _roll_dir.z * ROLL_SPEED
		_apply_gravity(delta)
		move_and_slide()
		_update_roll_visual()
		if _roll_timer <= 0.0:
			_mesh_root.rotation.x = 0.0   # encerra a cambalhota
		_update_visual_feedback()
		return

	# Movimento normal
	var move_dir := _camera_relative_dir(_read_move_input())
	var speed: float = data.move_speed if data else 6.0
	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed

	if move_dir.length() > 0.01:
		_facing = move_dir.normalized()
		_face_towards(_facing)

	_apply_gravity(delta)
	move_and_slide()

	# Ataque: segurar para atacar; o cooldown controla a cadência
	if _attack_pressed() and _attack_timer <= 0.0:
		_do_attack()

	_update_visual_feedback()

func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

func _read_move_input() -> Vector2:
	var input := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		input.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		input.y += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		input.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		input.x += 1.0
	return input

func _try_dodge() -> void:
	if _roll_cooldown > 0.0 or _roll_timer > 0.0 or _invuln_timer > 0.0:
		return
	# Direção: para onde está se movendo; se parado, para onde está virado.
	var dir := _camera_relative_dir(_read_move_input())
	dir.y = 0.0
	if dir.length() < 0.01:
		dir = _facing
		dir.y = 0.0
	if dir.length() < 0.01:
		dir = Vector3(0, 0, -1)
	dir = dir.normalized()
	_facing = dir
	_face_towards(dir)
	if data and data.teleport_dodge:
		_roll_cooldown = TELEPORT_COOLDOWN
		_do_teleport(dir)            # mago: piscada espectral
	else:
		_roll_cooldown = ROLL_COOLDOWN
		_roll_dir = dir
		_roll_timer = ROLL_DURATION  # demais classes: rolagem no chão

func _do_teleport(dir: Vector3) -> void:
	# Piscada para frente, parando antes de paredes; deixa um rastro espectral.
	var motion := dir * TELEPORT_DISTANCE
	var col := move_and_collide(motion, true)   # test_only: só verifica o caminho
	if col != null:
		motion = dir * maxf(0.0, col.get_travel().length() - 0.4)
	_spawn_ghost(global_position)
	global_position += motion
	_spawn_ghost(global_position)
	_invuln_timer = TELEPORT_IFRAMES

func _spawn_ghost(pos: Vector3) -> void:
	var ghost := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.5
	cap.height = 1.8
	ghost.mesh = cap
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.65, 0.45, 1.0, 0.5)   # roxo espectral
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.4, 1.0)
	ghost.material_override = mat
	ghost.position = pos + Vector3(0, 0.9, 0)
	_world().add_child(ghost)
	var tw := ghost.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tw.parallel().tween_property(ghost, "scale", Vector3(1.25, 1.25, 1.25), 0.45)
	tw.tween_callback(ghost.queue_free)

func _is_invulnerable() -> bool:
	return _roll_timer > 0.0 or _invuln_timer > 0.0

func _update_roll_visual() -> void:
	# Cambalhota: gira o corpo em torno do eixo horizontal durante a esquiva.
	var progress := 1.0 - (_roll_timer / ROLL_DURATION)
	_mesh_root.rotation.x = TAU * progress

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SPACE:
			_roll_requested = true

# ---------------------------------------------------------------------------
# Direção relativa à câmera: faz "W" andar para cima na tela isométrica.
func _camera_relative_dir(input: Vector2) -> Vector3:
	if input == Vector2.ZERO:
		return Vector3.ZERO
	var fwd := Vector3(0, 0, -1)
	var right := Vector3(1, 0, 0)
	if camera:
		var b := camera.global_transform.basis
		fwd = -b.z
		right = b.x
		fwd.y = 0.0
		right.y = 0.0
		fwd = fwd.normalized()
		right = right.normalized()
	var dir := right * input.x + fwd * (-input.y)
	return dir.limit_length(1.0)

func _face_towards(dir: Vector3) -> void:
	# A frente local do _mesh_root é -Z; look_at aponta -Z para o alvo.
	var target := global_position + dir
	if target.distance_to(global_position) > 0.001:
		_mesh_root.look_at(target, Vector3.UP)

func _attack_pressed() -> bool:
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
		or Input.is_physical_key_pressed(KEY_J)

# ---------------------------------------------------------------------------
# Classes
func set_class(index: int) -> void:
	# Preserva a proporção de vida ao trocar (evita "curar" trocando de classe).
	var ratio := 1.0
	if data and current_health > 0.0:
		ratio = clampf(current_health / data.max_health, 0.0, 1.0)
	data = ClassData.by_index(index)
	current_health = data.max_health * ratio
	_base_color = data.color
	if _material:
		_material.albedo_color = _base_color
	class_changed.emit(data)
	health_changed.emit(current_health, data.max_health)

# Aplica a customização cosmética (cor do corpo + acessórios) vinda do GameState.
func _apply_customization() -> void:
	if not _material or not _mesh_root:
		return
	_base_color = CustomizationData.resolve_body_color(data, GameState.body_color_index)
	CustomizationData.build_accessories(_mesh_root, GameState.accessory_choices)
	_update_visual_feedback()

# ---------------------------------------------------------------------------
# Ataque
func _do_attack() -> void:
	_attack_timer = data.attack_cooldown
	_attack_anim = 0.15
	if data.attack_type == ClassData.AttackType.RANGED:
		_ranged_attack()
	else:
		_melee_attack()

func _ranged_attack() -> void:
	# Mira no inimigo mais próximo; se não houver, atira para onde está virado.
	var aim := _facing
	var nearest := _nearest_enemy()
	if nearest:
		var to_e: Vector3 = nearest.global_position - global_position
		to_e.y = 0.0
		if to_e.length() > 0.01:
			aim = to_e.normalized()
			_facing = aim
			_face_towards(_facing)
	var spawn_pos := global_position + Vector3(0, 1.0, 0) + aim * 0.8
	var proj := Projectile.create(spawn_pos, aim * data.projectile_speed, data.damage, data.color)
	_world().add_child(proj)

func _melee_attack() -> void:
	var half_arc := deg_to_rad(data.attack_arc_deg) * 0.5
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var to_e: Vector3 = e.global_position - global_position
		to_e.y = 0.0
		var dist := to_e.length()
		if dist > data.attack_range or dist < 0.01:
			continue
		if _facing.angle_to(to_e.normalized()) <= half_arc:
			e.take_damage(data.damage)

func _nearest_enemy() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var d: float = global_position.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best

func _world() -> Node:
	return get_parent() if get_parent() else get_tree().current_scene

# ---------------------------------------------------------------------------
# Vida
func take_damage(amount: float) -> void:
	if not alive:
		return
	if _is_invulnerable():
		return   # invulnerável durante a esquiva (rolagem ou teleporte)
	current_health -= amount
	_hit_flash = 0.12
	health_changed.emit(maxf(current_health, 0.0), data.max_health)
	if current_health <= 0.0:
		_die()

func _die() -> void:
	alive = false
	velocity = Vector3.ZERO
	died.emit()

func _update_visual_feedback() -> void:
	if not _material:
		return
	# Cor do corpo: brilho de esquiva (invulnerável) > flash de dano > cor da classe.
	if _is_invulnerable():
		_material.albedo_color = Color(0.6, 0.9, 1.0)
	elif _hit_flash > 0.0:
		_material.albedo_color = Color(1, 1, 1)
	else:
		_material.albedo_color = _base_color
	# Mostra o "corte" só durante ataque corpo a corpo
	if _slash_mesh:
		_slash_mesh.visible = _attack_anim > 0.0 and data.attack_type == ClassData.AttackType.MELEE
