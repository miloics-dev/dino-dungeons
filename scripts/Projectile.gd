class_name Projectile
extends Area3D

# Projétil das classes à distância (Arqueiro e Mago).
# Voa em linha reta, some ao acertar um inimigo ou parede, e tem tempo de vida.

var velocity := Vector3.ZERO
var damage := 10.0

var _life := 3.0
var _pending_pos := Vector3.ZERO
var _pending_color := Color.WHITE

static func create(pos: Vector3, vel: Vector3, dmg: float, color: Color) -> Projectile:
	var p := Projectile.new()
	p.velocity = vel
	p.damage = dmg
	p._pending_pos = pos
	p._pending_color = color
	return p

func _ready() -> void:
	position = _pending_pos
	collision_mask = 1 | 2   # detecta inimigos (camada 1) e paredes (camada 2)

	var mesh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	mesh.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _pending_color
	mat.emission_enabled = true
	mat.emission = _pending_color
	mesh.material_override = mat
	add_child(mesh)

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.22
	col.shape = shape
	add_child(col)

	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	global_position += velocity * delta
	_life -= delta
	if _life <= 0.0:
		queue_free()

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("enemies"):
		if body.has_method("take_damage"):
			body.take_damage(damage)
		queue_free()
	elif body is StaticBody3D:
		# Bateu numa parede
		queue_free()
	# Ignora o próprio herói (não é StaticBody3D nem está no grupo "enemies")
