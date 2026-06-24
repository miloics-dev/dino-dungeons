extends SceneTree

# Utilitário de dev: imprime o tamanho nativo (AABB) de alguns modelos do Kenney,
# para calibrar a escala na floresta. Rodar:
#   godot --headless --path <proj> --script res://tools/measure_models.gd

func _initialize() -> void:
	var files := [
		"tree_default.glb", "tree_pineTallA.glb", "tree_oak.glb", "tree_fat.glb",
		"tree_palmTall.glb", "plant_bush.glb", "rock_largeA.glb",
	]
	for f in files:
		var ps: PackedScene = load("res://assets/nature/" + f)
		if ps == null:
			print(f, " -> NAO CARREGOU")
			continue
		var inst: Node = ps.instantiate()
		var mi := _first_mesh(inst)
		if mi and mi.mesh:
			var s: Vector3 = mi.mesh.get_aabb().size
			print("%-24s altura ~%.2f   (%.2f x %.2f x %.2f)" % [f, s.y, s.x, s.y, s.z])
		else:
			print(f, " -> sem MeshInstance3D")
		inst.free()
	quit()

func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _first_mesh(c)
		if r:
			return r
	return null
