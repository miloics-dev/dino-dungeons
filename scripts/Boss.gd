class_name Boss
extends Enemy

# Primeiro chefe: TYRANNOSAURUS REX vermelho vivo, maior que os dinos comuns.
# Mecânica: INVESTIDA seguida de MORDIDA.
#   APPROACH  -> caminha devagar até ficar no alcance
#   TELEGRAPH -> empina pra trás travando a direção (janela para o jogador desviar)
#   CHARGE    -> investe rápido em linha reta
#   BITE      -> ao alcançar (ou no fim da investida), abocanha (dano alto)
#   RECOVER   -> pausa vulnerável (hora de atacar o chefe)
# Reaproveita vida/dano/morte/grupo de Enemy; troca o visual e a IA.

enum BState { APPROACH, TELEGRAPH, CHARGE, BITE, RECOVER }

const APPROACH_SPEED := 4.2
const CHARGE_TRIGGER_RANGE := 9.0
const TELEGRAPH_TIME := 0.65
const CHARGE_SPEED := 17.0
const CHARGE_TIME := 0.6
const BITE_RANGE := 4.2
const BITE_DAMAGE := 34.0
const BITE_TIME := 0.35
const RECOVER_TIME := 1.2

var _facing: Node3D            # yaw (olhar) — separado para o look_at não mexer na pose
var _jaw: Node3D               # mandíbula inferior (anima a mordida)
var _bstate: int = BState.APPROACH
var _bt := 0.0                 # tempo no estado atual
var _charge_dir := Vector3.ZERO

func _setup_stats() -> void:
	is_boss = true
	max_health = 700.0
	_base_color = Color(0.9, 0.12, 0.12)   # vermelho vivo

func _build_visuals() -> void:
	collision_layer = 1
	collision_mask = 1 | 2   # respeita as paredes: a investida para na borda da arena
	# Colisão: cápsula grande do T-rex.
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 1.4
	shape.height = 4.2
	col.shape = shape
	col.position.y = 2.1
	add_child(col)

	_facing = Node3D.new()
	add_child(_facing)
	_mesh_root = Node3D.new()
	_facing.add_child(_mesh_root)

	_material = StandardMaterial3D.new()
	_material.albedo_color = _base_color
	_material.emission_enabled = true
	_material.emission = _base_color
	_material.emission_energy_multiplier = 0.0

	# Pernas traseiras grandes + pés.
	_part(_mesh_root, Vector3(0.75, 2.3, 0.95), Vector3(0.7, 1.15, 0.35), _material)
	_part(_mesh_root, Vector3(0.75, 2.3, 0.95), Vector3(-0.7, 1.15, 0.35), _material)
	_part(_mesh_root, Vector3(0.85, 0.35, 1.3), Vector3(0.7, 0.17, -0.1), _material)
	_part(_mesh_root, Vector3(0.85, 0.35, 1.3), Vector3(-0.7, 0.17, -0.1), _material)
	# Torso (comprido em Z, frente = -Z).
	_part(_mesh_root, Vector3(1.5, 1.5, 3.0), Vector3(0, 2.6, 0.2), _material)
	# Cauda (3 blocos afinando para +Z).
	_part(_mesh_root, Vector3(1.0, 1.0, 1.4), Vector3(0, 2.5, 2.1), _material)
	_part(_mesh_root, Vector3(0.7, 0.7, 1.4), Vector3(0, 2.3, 3.2), _material)
	_part(_mesh_root, Vector3(0.45, 0.45, 1.3), Vector3(0, 2.1, 4.2), _material)
	# Bracinhos característicos.
	_part(_mesh_root, Vector3(0.2, 0.6, 0.22), Vector3(0.55, 2.35, -1.3), _material)
	_part(_mesh_root, Vector3(0.2, 0.6, 0.22), Vector3(-0.55, 2.35, -1.3), _material)
	# Pescoço, cabeça grande e focinho superior.
	_part(_mesh_root, Vector3(0.85, 1.0, 0.9), Vector3(0, 3.0, -1.5), _material)
	_part(_mesh_root, Vector3(1.05, 1.0, 1.5), Vector3(0, 3.15, -2.4), _material)
	_part(_mesh_root, Vector3(0.95, 0.45, 1.25), Vector3(0, 2.95, -2.95), _material)

	# Mandíbula inferior (pivô na articulação) — fecha na mordida.
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, 2.75, -2.0)
	_mesh_root.add_child(_jaw)
	_part(_jaw, Vector3(0.9, 0.4, 1.3), Vector3(0, -0.12, -0.7), _material)

	# Olhos amarelos ameaçadores (não piscam no flash de dano).
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(1.0, 0.85, 0.1)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1.0, 0.8, 0.1)
	eye_mat.emission_energy_multiplier = 2.0
	_part(_mesh_root, Vector3(0.2, 0.22, 0.14), Vector3(0.38, 3.35, -2.95), eye_mat)
	_part(_mesh_root, Vector3(0.2, 0.22, 0.14), Vector3(-0.38, 3.35, -2.95), eye_mat)

func _part(parent: Node3D, size: Vector3, pos: Vector3, mat: StandardMaterial3D) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = pos
	parent.add_child(m)

func _physics_process(delta: float) -> void:
	if not _alive:
		return
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_update_flash()
	_bt += delta

	if not is_instance_valid(target):
		_apply_gravity(delta)
		move_and_slide()
		_update_pose(delta)
		return

	match _bstate:
		BState.APPROACH:
			_state_approach()
		BState.TELEGRAPH:
			_state_telegraph()
		BState.CHARGE:
			_state_charge()
		BState.BITE:
			_state_bite()
		BState.RECOVER:
			_state_recover()

	_apply_gravity(delta)
	move_and_slide()
	_update_pose(delta)

func _enter(state: int) -> void:
	_bstate = state
	_bt = 0.0
	match state:
		BState.TELEGRAPH:
			_set_glow(0.9)
		BState.CHARGE:
			_set_glow(1.8)
		BState.BITE:
			_set_glow(0.6)
			_bite_attack()
		_:
			_set_glow(0.0)

func _state_approach() -> void:
	var to_t := _to_target_flat()
	var dist := to_t.length()
	var dir := to_t.normalized() if dist > 0.01 else Vector3.ZERO
	if dir != Vector3.ZERO:
		_face(dir)
	velocity.x = dir.x * APPROACH_SPEED
	velocity.z = dir.z * APPROACH_SPEED
	if dist <= CHARGE_TRIGGER_RANGE:
		_enter(BState.TELEGRAPH)

func _state_telegraph() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	var to_t := _to_target_flat()
	if to_t.length() > 0.01:
		_charge_dir = to_t.normalized()
		_face(_charge_dir)
	if _bt >= TELEGRAPH_TIME:
		_enter(BState.CHARGE)

func _state_charge() -> void:
	velocity.x = _charge_dir.x * CHARGE_SPEED
	velocity.z = _charge_dir.z * CHARGE_SPEED
	if _to_target_flat().length() <= BITE_RANGE or _bt >= CHARGE_TIME:
		_enter(BState.BITE)

func _state_bite() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if _bt >= BITE_TIME:
		_enter(BState.RECOVER)

func _state_recover() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if _bt >= RECOVER_TIME:
		_enter(BState.APPROACH)

func _bite_attack() -> void:
	if not (is_instance_valid(target) and _to_target_flat().length() <= BITE_RANGE and target.has_method("take_damage")):
		return
	if not _has_line_of_sight_to_target():
		return   # não morde através de paredes/postes/árvores
	target.take_damage(BITE_DAMAGE)

# Linha de visada: garante que não há geometria sólida entre o chefe e o alvo.
func _has_line_of_sight_to_target() -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0, 2.0, 0),
		target.global_position + Vector3(0, 1.0, 0))
	var ex: Array[RID] = [get_rid()]
	if target is CollisionObject3D:
		ex.append((target as CollisionObject3D).get_rid())
	q.exclude = ex
	return space.intersect_ray(q).is_empty()

func _to_target_flat() -> Vector3:
	if not is_instance_valid(target):
		return Vector3.ZERO
	var v: Vector3 = target.global_position - global_position
	v.y = 0.0
	return v

func _face(dir: Vector3) -> void:
	if dir.length() > 0.01:
		_facing.look_at(global_position + dir, Vector3.UP)

func _set_glow(v: float) -> void:
	if _material:
		_material.emission_energy_multiplier = v

func _update_pose(delta: float) -> void:
	var pitch := 0.0
	var jaw := 0.12
	match _bstate:
		BState.TELEGRAPH:
			pitch = -0.28   # empina pra trás (wind-up)
			jaw = 0.55
		BState.CHARGE:
			pitch = 0.2     # mergulha pra frente
			jaw = 0.7
		BState.BITE:
			pitch = 0.12
			jaw = 0.0       # fecha = mordida
		BState.RECOVER:
			pitch = -0.05
			jaw = 0.1
	var k := 1.0 - pow(0.001, delta)
	if _mesh_root:
		_mesh_root.rotation.x = lerpf(_mesh_root.rotation.x, pitch, k)
	if _jaw:
		_jaw.rotation.x = lerpf(_jaw.rotation.x, jaw, k)
