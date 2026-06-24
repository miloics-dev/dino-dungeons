class_name Enemy
extends CharacterBody3D

# Dino inimigo comum. Persegue o alvo (o herói) e ataca por contato quando perto.
# O chefe é a subclasse Boss.gd (estende este Enemy e troca visual + IA).
# O corpo é montado por código com blocos (placeholder de arte).

signal died(enemy)

const GRAVITY := 25.0

var max_health := 50.0
var current_health := 50.0
var move_speed := 3.2
var damage := 12.0
var attack_range := 1.9
var attack_cooldown := 1.0
var is_boss := false
var target: Node3D

var _attack_timer := 0.0
var _hit_flash := 0.0
var _mesh_root: Node3D
var _material: StandardMaterial3D
var _base_color := Color(0.35, 0.6, 0.25)
var _alive := true

func _ready() -> void:
	add_to_group("enemies")
	_setup_stats()
	current_health = max_health
	_build_visuals()

# Hook de stats — sobrescrito pelas subclasses (ex.: Boss). Dino comum usa os padrões.
func _setup_stats() -> void:
	pass

func _build_visuals() -> void:
	collision_layer = 1
	collision_mask = 1     # colide só com o chão; atravessa paredes (não trava na floresta)
	var s := 1.0

	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45 * s
	shape.height = 1.6 * s
	col.shape = shape
	col.position.y = 0.8 * s
	add_child(col)

	_mesh_root = Node3D.new()
	add_child(_mesh_root)

	_material = StandardMaterial3D.new()
	_material.albedo_color = _base_color

	# Corpo, cabeça (frente = -Z), cauda e duas pernas — tudo em blocos.
	_add_box(Vector3(0.9, 0.9, 1.5) * s, Vector3(0, 0.9, 0) * s)
	_add_box(Vector3(0.7, 0.7, 0.85) * s, Vector3(0, 1.1, -1.0) * s)
	_add_box(Vector3(0.4, 0.4, 1.1) * s, Vector3(0, 0.85, 1.15) * s)
	_add_box(Vector3(0.32, 0.8, 0.32) * s, Vector3(0.35, 0.4, 0.2) * s)
	_add_box(Vector3(0.32, 0.8, 0.32) * s, Vector3(-0.35, 0.4, 0.2) * s)

func _add_box(size: Vector3, pos: Vector3) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = _material
	m.position = pos
	_mesh_root.add_child(m)

func _physics_process(delta: float) -> void:
	if not _alive:
		return
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_update_flash()

	if not is_instance_valid(target):
		_apply_gravity(delta)
		move_and_slide()
		return

	var to_t: Vector3 = target.global_position - global_position
	to_t.y = 0.0
	var dist := to_t.length()
	var dir := to_t.normalized() if dist > 0.001 else Vector3.ZERO

	# Salvaguarda contra soft-lock: só teleporta se ficar MUITO longe (perdido).
	# Como os inimigos atravessam as paredes, não ficam mais presos na floresta.
	if dist > 45.0:
		_warp_near_target()
		return

	if dist > attack_range:
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		_try_attack()

	if dir.length() > 0.01:
		_mesh_root.look_at(global_position + dir, Vector3.UP)

	_apply_gravity(delta)
	move_and_slide()

func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

func _warp_near_target() -> void:
	if not is_instance_valid(target):
		return
	var a := randf() * TAU
	var d := randf_range(5.0, 8.0)
	global_position = target.global_position + Vector3(cos(a) * d, 0.2, sin(a) * d)
	velocity = Vector3.ZERO

func _try_attack() -> void:
	if _attack_timer > 0.0:
		return
	if target and target.has_method("take_damage"):
		_attack_timer = attack_cooldown
		target.take_damage(damage)

func take_damage(amount: float) -> void:
	if not _alive:
		return
	current_health -= amount
	_hit_flash = 0.1
	if current_health <= 0.0:
		_die()

func _die() -> void:
	_alive = false
	died.emit(self)
	queue_free()

func _update_flash() -> void:
	if _material:
		_material.albedo_color = Color(1, 1, 1) if _hit_flash > 0.0 else _base_color
