class_name Companion
extends Node3D

# Filhote de dino — companheiro HÍBRIDO EVOLUTIVO.
# Fica preso na jaula do 1º chefe; ao ser libertado, segue o herói e evolui com ele.
# Esta é a FUNDAÇÃO: seguir + sistema de estágios/XP. As habilidades de cada
# estágio (coleta -> combate/suporte) entram em etapas futuras nos pontos marcados.

signal evolved(level: int)

enum State { CAGED, FOLLOWING }

const XP_PER_LEVEL := 100
const FOLLOW_STANDOFF := 1.7    # distância que mantém do herói
const MAX_FOLLOW_SPEED := 9.5

# Estágios de evolução. Por enquanto mudam tamanho/cor; cada um ganhará
# habilidades próprias depois (ex.: coleta no Filhote, combate no Jovem, etc.).
var STAGES := [
	{ "name": "Filhote", "scale": 0.6, "color": Color(1.0, 0.78, 0.32) },
	{ "name": "Jovem", "scale": 0.85, "color": Color(1.0, 0.62, 0.26) },
	{ "name": "Adulto", "scale": 1.1, "color": Color(0.96, 0.46, 0.2) },
]

var state: int = State.CAGED
var level := 1
var xp := 0
var target: Node3D              # o herói a seguir

var _facing: Node3D             # giramos este para "olhar" (sem afetar a escala)
var _mesh_root: Node3D          # leva a escala do estágio + o saltito
var _material: StandardMaterial3D
var _bob_time := 0.0

func _ready() -> void:
	_build_visuals()
	_apply_stage()

func _build_visuals() -> void:
	_facing = Node3D.new()
	add_child(_facing)
	_mesh_root = Node3D.new()
	_facing.add_child(_mesh_root)

	_material = StandardMaterial3D.new()
	_material.emission_enabled = true

	# Corpo, cabeça grande (fofa, frente = -Z), focinho, cauda e perninhas.
	_add_box(Vector3(0.7, 0.6, 0.95), Vector3(0, 0.55, 0), _material)
	_add_box(Vector3(0.62, 0.6, 0.6), Vector3(0, 0.85, -0.6), _material)
	_add_box(Vector3(0.36, 0.3, 0.25), Vector3(0, 0.74, -0.95), _material)
	_add_box(Vector3(0.26, 0.26, 0.5), Vector3(0, 0.55, 0.66), _material)
	_add_box(Vector3(0.22, 0.4, 0.22), Vector3(0.24, 0.2, 0.12), _material)
	_add_box(Vector3(0.22, 0.4, 0.22), Vector3(-0.24, 0.2, 0.12), _material)

	# Olhos brilhantes + pupilas (dão a cara "fofa").
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(1, 1, 1)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1, 1, 1)
	_add_box(Vector3(0.17, 0.18, 0.1), Vector3(0.18, 0.96, -0.86), eye_mat)
	_add_box(Vector3(0.17, 0.18, 0.1), Vector3(-0.18, 0.96, -0.86), eye_mat)
	var pup_mat := StandardMaterial3D.new()
	pup_mat.albedo_color = Color(0.05, 0.05, 0.08)
	_add_box(Vector3(0.07, 0.08, 0.08), Vector3(0.18, 0.95, -0.92), pup_mat)
	_add_box(Vector3(0.07, 0.08, 0.08), Vector3(-0.18, 0.95, -0.92), pup_mat)

func _add_box(size: Vector3, pos: Vector3, mat: StandardMaterial3D) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = pos
	_mesh_root.add_child(m)

func _process(delta: float) -> void:
	_bob_time += delta

	if state == State.FOLLOWING and is_instance_valid(target):
		var to_hero := target.global_position - global_position
		to_hero.y = 0.0
		var dist := to_hero.length()
		if dist > FOLLOW_STANDOFF:
			var speed := clampf((dist - FOLLOW_STANDOFF) * 4.0, 0.0, MAX_FOLLOW_SPEED)
			global_position += to_hero.normalized() * speed * delta
		if to_hero.length() > 0.05:
			_facing.look_at(global_position + to_hero, Vector3.UP)

	# Saltita — mais animado quando solto, discreto quando preso.
	var amp := 0.18 if state == State.FOLLOWING else 0.06
	var spd := 6.0 if state == State.FOLLOWING else 3.0
	_mesh_root.position.y = absf(sin(_bob_time * spd)) * amp

# Chamado quando a jaula abre.
func free_from_cage() -> void:
	state = State.FOLLOWING

# Ganha experiência (ex.: ao herói derrotar inimigos). Evolui ao acumular.
func gain_xp(amount: int) -> void:
	if state != State.FOLLOWING:
		return
	xp += amount
	while xp >= XP_PER_LEVEL and level < STAGES.size():
		xp -= XP_PER_LEVEL
		level += 1
		_apply_stage()
		evolved.emit(level)

func stage_name() -> String:
	return STAGES[clampi(level - 1, 0, STAGES.size() - 1)]["name"]

func _apply_stage() -> void:
	var st: Dictionary = STAGES[clampi(level - 1, 0, STAGES.size() - 1)]
	if _mesh_root:
		_mesh_root.scale = Vector3.ONE * float(st["scale"])
	if _material:
		var col: Color = st["color"]
		_material.albedo_color = col
		_material.emission = col * 0.4
