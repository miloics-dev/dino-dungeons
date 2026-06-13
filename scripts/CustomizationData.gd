class_name CustomizationData
extends RefCounted

# Opções cosméticas do herói (placeholders blocados; arte real entra depois).
# Data-driven e SÓ visual — não afeta stats. Inclui itens travados (desbloqueáveis),
# preparando o terreno para um sistema de skins/acessórios completo.

# Cores/tons do corpo. "color": null => usa a cor da classe. "locked" => desbloqueável.
static func body_colors() -> Array:
	return [
		{ "name": "Padrão da classe", "color": null, "locked": false },
		{ "name": "Âmbar", "color": Color(0.95, 0.7, 0.2), "locked": false },
		{ "name": "Esmeralda", "color": Color(0.2, 0.8, 0.45), "locked": false },
		{ "name": "Safira", "color": Color(0.3, 0.5, 0.95), "locked": false },
		{ "name": "Carmesim", "color": Color(0.9, 0.2, 0.3), "locked": false },
		{ "name": "Espectral", "color": Color(0.6, 0.4, 1.0), "locked": true },
		{ "name": "Dourado", "color": Color(1.0, 0.85, 0.25), "locked": true },
	]

# Slots de acessório. Cada opção descreve como construir o placeholder.
static func accessory_slots() -> Array:
	return [
		{ "id": "head", "name": "Cabeça", "options": [
			{ "name": "Nenhum", "locked": false, "kind": "none" },
			{ "name": "Chapéu", "locked": false, "kind": "box", "size": Vector3(0.74, 0.22, 0.74), "pos": Vector3(0, 1.92, 0), "color": Color(0.32, 0.24, 0.18) },
			{ "name": "Elmo", "locked": false, "kind": "box", "size": Vector3(0.66, 0.5, 0.66), "pos": Vector3(0, 1.95, 0), "color": Color(0.6, 0.62, 0.7) },
			{ "name": "Coroa", "locked": true, "kind": "box", "size": Vector3(0.66, 0.28, 0.66), "pos": Vector3(0, 2.02, 0), "color": Color(1.0, 0.85, 0.2) },
		]},
		{ "id": "back", "name": "Costas", "options": [
			{ "name": "Nenhum", "locked": false, "kind": "none" },
			{ "name": "Capa", "locked": false, "kind": "box", "size": Vector3(0.72, 1.0, 0.12), "pos": Vector3(0, 1.0, 0.42), "color": Color(0.55, 0.12, 0.16) },
			{ "name": "Mochila", "locked": false, "kind": "box", "size": Vector3(0.5, 0.6, 0.34), "pos": Vector3(0, 1.05, 0.44), "color": Color(0.36, 0.28, 0.2) },
			{ "name": "Asas", "locked": true, "kind": "box", "size": Vector3(1.5, 0.7, 0.1), "pos": Vector3(0, 1.2, 0.4), "color": Color(0.8, 0.85, 1.0) },
		]},
		{ "id": "offhand", "name": "Mão", "options": [
			{ "name": "Nenhum", "locked": false, "kind": "none" },
			{ "name": "Escudo", "locked": false, "kind": "box", "size": Vector3(0.16, 0.8, 0.6), "pos": Vector3(0.62, 1.0, 0), "color": Color(0.55, 0.4, 0.22) },
			{ "name": "Lanterna", "locked": false, "kind": "glow", "pos": Vector3(0.62, 1.15, 0), "color": Color(1.0, 0.7, 0.2) },
		]},
	]

# Cor do corpo resolvida (a escolhida, ou a da classe se "padrão"/travada).
static func resolve_body_color(class_data: ClassData, color_index: int) -> Color:
	var colors := body_colors()
	var ci := clampi(color_index, 0, colors.size() - 1)
	var e: Dictionary = colors[ci]
	if e["color"] != null and not e.get("locked", false):
		return e["color"]
	return class_data.color if class_data else Color.WHITE

# Constrói os acessórios escolhidos sob o mesh_root do herói. Pula os travados.
static func build_accessories(mesh_root: Node3D, accessory_choices: Dictionary) -> void:
	for slot in accessory_slots():
		var opts: Array = slot["options"]
		var idx := clampi(int(accessory_choices.get(slot["id"], 0)), 0, opts.size() - 1)
		var opt: Dictionary = opts[idx]
		if opt.get("locked", false):
			continue
		_build_one(mesh_root, opt)

static func _build_one(parent: Node3D, opt: Dictionary) -> void:
	match String(opt.get("kind", "none")):
		"box":
			var m := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = opt["size"]
			m.mesh = bm
			var mat := StandardMaterial3D.new()
			mat.albedo_color = opt["color"]
			m.material_override = mat
			m.position = opt["pos"]
			parent.add_child(m)
		"glow":
			var m := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.16
			sm.height = 0.32
			m.mesh = sm
			var mat := StandardMaterial3D.new()
			mat.albedo_color = opt["color"]
			mat.emission_enabled = true
			mat.emission = opt["color"]
			mat.emission_energy_multiplier = 2.5
			m.material_override = mat
			m.position = opt["pos"]
			parent.add_child(m)
			var light := OmniLight3D.new()
			light.light_color = opt["color"]
			light.omni_range = 3.0
			light.position = opt["pos"]
			parent.add_child(light)

# Monta um herói só para PRÉ-VISUALIZAÇÃO (cápsula + nariz + acessórios; sem física).
static func build_preview_hero(class_data: ClassData, color_index: int, accessory_choices: Dictionary) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = resolve_body_color(class_data, color_index)

	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.5
	cap.height = 1.8
	body.mesh = cap
	body.material_override = mat
	body.position.y = 0.9
	root.add_child(body)

	var nose := MeshInstance3D.new()
	var nb := BoxMesh.new()
	nb.size = Vector3(0.34, 0.34, 0.55)
	nose.mesh = nb
	nose.material_override = mat
	nose.position = Vector3(0, 1.15, -0.55)
	root.add_child(nose)

	build_accessories(root, accessory_choices)
	return root
