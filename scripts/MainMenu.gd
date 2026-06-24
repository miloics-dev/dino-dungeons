extends Control

# Menu inicial: seleção de classe + customização cosmética do herói + preview 3D.
# As escolhas vão para GameState (classe, nome, cor, acessórios) e valem no jogo.
# Placeholders blocados; sem identidade visual/tipografia definida ainda.

var _classes: Array = []
var _class_buttons: Array[Button] = []
var _color_buttons: Array[Button] = []
var _class_info: Label
var _accessory_values := {}          # slot_id -> Label do valor atual

var _subviewport: SubViewport
var _preview_pivot: Node3D

func _ready() -> void:
	_classes = ClassData.all()
	if GameState.accessory_choices.is_empty():
		for slot in CustomizationData.accessory_slots():
			GameState.accessory_choices[slot["id"]] = 0

	# Base escura (fallback) + imagem de fundo + escurecedor para legibilidade.
	var base := ColorRect.new()
	base.color = Color(0.05, 0.05, 0.08)
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)

	var bg_tex: Texture2D = load("res://menu_inicial_background.png")
	if bg_tex:
		var bg := TextureRect.new()
		bg.texture = bg_tex
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)

	var scrim := ColorRect.new()
	scrim.color = Color(0, 0, 0, 0.42)   # escurece um pouco para o texto/cards ficarem legíveis
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for m in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(m, 28)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	margin.add_child(col)

	# Logo (topo)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/logo.001.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(0, 96)
	col.add_child(logo)

	var subtitle := _label("Escolha e personalize seu herói", 22, Color(0.82, 0.82, 0.88))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(subtitle)

	# Área principal: 3 colunas (classe | preview | customização)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(row)

	row.add_child(_build_class_column())
	row.add_child(_build_preview_column())
	row.add_child(_build_custom_column())

	# Botão iniciar
	var start := Button.new()
	start.text = "INICIAR JOGO"
	start.custom_minimum_size = Vector2(300, 56)
	start.add_theme_font_size_override("font_size", 26)
	start.pressed.connect(_on_start)
	var start_center := CenterContainer.new()
	start_center.add_child(start)
	col.add_child(start_center)

	_select_class(clampi(GameState.selected_class, 0, _classes.size() - 1))

# ---------------------------------------------------------------------------
# Colunas
func _build_class_column() -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(250, 0)
	box.add_theme_constant_override("separation", 8)
	box.add_child(_label("CLASSE", 18, Color(1, 0.9, 0.55)))
	for i in _classes.size():
		var data: ClassData = _classes[i]
		var b := Button.new()
		b.text = data.display_name
		b.custom_minimum_size = Vector2(0, 42)
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(_select_class.bind(i))
		box.add_child(b)
		_class_buttons.append(b)
	_class_info = _label("", 15, Color(0.82, 0.82, 0.88))
	_class_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_info.custom_minimum_size = Vector2(250, 0)
	box.add_child(_class_info)
	return box

func _build_preview_column() -> Control:
	var box := VBoxContainer.new()
	box.add_child(_label("PRÉVIA", 18, Color(0.72, 0.74, 0.82)))
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.custom_minimum_size = Vector2(300, 380)
	box.add_child(cont)

	_subviewport = SubViewport.new()
	_subviewport.own_world_3d = true
	_subviewport.transparent_bg = false
	_subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	cont.add_child(_subviewport)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.05, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.58)
	env.ambient_light_energy = 1.0
	we.environment = env
	_subviewport.add_child(we)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -45, 0)
	light.light_energy = 1.2
	_subviewport.add_child(light)

	var cam := Camera3D.new()
	cam.look_at_from_position(Vector3(0, 1.4, 4.0), Vector3(0, 1.0, 0), Vector3.UP)
	_subviewport.add_child(cam)

	_preview_pivot = Node3D.new()
	_subviewport.add_child(_preview_pivot)
	return box

func _build_custom_column() -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(320, 0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)

	# Nome
	box.add_child(_label("NOME", 18, Color(1, 0.9, 0.55)))
	var name_edit := LineEdit.new()
	name_edit.text = GameState.hero_name
	name_edit.placeholder_text = "Nome do herói"
	name_edit.max_length = 18
	name_edit.text_changed.connect(_on_name_changed)
	box.add_child(name_edit)

	# Cor do corpo
	box.add_child(_label("COR DO CORPO", 18, Color(1, 0.9, 0.55)))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	var colors := CustomizationData.body_colors()
	for i in colors.size():
		var entry: Dictionary = colors[i]
		var cb := Button.new()
		cb.custom_minimum_size = Vector2(40, 40)
		cb.disabled = entry.get("locked", false)
		cb.tooltip_text = entry["name"] + ("  (travado)" if entry.get("locked", false) else "")
		_paint_color_button(cb, entry, false)
		if not entry.get("locked", false):
			cb.pressed.connect(_select_color.bind(i))
		grid.add_child(cb)
		_color_buttons.append(cb)

	# Acessórios
	box.add_child(_label("ACESSÓRIOS", 18, Color(1, 0.9, 0.55)))
	for s in CustomizationData.accessory_slots().size():
		box.add_child(_build_accessory_row(s))

	return box

func _build_accessory_row(slot_index: int) -> Control:
	var slot: Dictionary = CustomizationData.accessory_slots()[slot_index]
	var rowc := HBoxContainer.new()
	rowc.add_theme_constant_override("separation", 8)

	var name_lbl := _label(slot["name"], 16, Color.WHITE)
	name_lbl.custom_minimum_size = Vector2(80, 0)
	rowc.add_child(name_lbl)

	var prev := Button.new()
	prev.text = "◀"
	prev.custom_minimum_size = Vector2(36, 32)
	prev.pressed.connect(_cycle_accessory.bind(slot_index, -1))
	rowc.add_child(prev)

	var value := _label("", 15, Color(0.85, 0.9, 0.85))
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.custom_minimum_size = Vector2(110, 0)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rowc.add_child(value)
	_accessory_values[slot["id"]] = value

	var next := Button.new()
	next.text = "▶"
	next.custom_minimum_size = Vector2(36, 32)
	next.pressed.connect(_cycle_accessory.bind(slot_index, 1))
	rowc.add_child(next)

	_refresh_accessory_label(slot_index)
	return rowc

# ---------------------------------------------------------------------------
# Lógica
func _select_class(index: int) -> void:
	GameState.selected_class = index
	var data: ClassData = _classes[index]
	for i in _class_buttons.size():
		_style_button(_class_buttons[i], i == index)
	var tipo := "À distância" if data.attack_type == ClassData.AttackType.RANGED else "Corpo a corpo"
	_class_info.text = "%s — %s\nVida %d · Vel %.1f · Dano %d\n\n%s" % [
		data.display_name, tipo, int(data.max_health), data.move_speed, int(data.damage), data.description]
	_rebuild_preview()

func _select_color(index: int) -> void:
	GameState.body_color_index = index
	var colors := CustomizationData.body_colors()
	for i in _color_buttons.size():
		_paint_color_button(_color_buttons[i], colors[i], i == index)
	_rebuild_preview()

func _cycle_accessory(slot_index: int, dir: int) -> void:
	var slot: Dictionary = CustomizationData.accessory_slots()[slot_index]
	var opts: Array = slot["options"]
	var n := opts.size()
	var idx := int(GameState.accessory_choices.get(slot["id"], 0))
	for _i in n:                               # avança pulando opções travadas
		idx = (idx + dir + n) % n
		if not opts[idx].get("locked", false):
			break
	GameState.accessory_choices[slot["id"]] = idx
	_refresh_accessory_label(slot_index)
	_rebuild_preview()

func _refresh_accessory_label(slot_index: int) -> void:
	var slot: Dictionary = CustomizationData.accessory_slots()[slot_index]
	var opts: Array = slot["options"]
	var idx := clampi(int(GameState.accessory_choices.get(slot["id"], 0)), 0, opts.size() - 1)
	var locked := 0
	for o in opts:
		if o.get("locked", false):
			locked += 1
	var extra := "   (+%d 🔒)" % locked if locked > 0 else ""
	_accessory_values[slot["id"]].text = String(opts[idx]["name"]) + extra

func _on_name_changed(text: String) -> void:
	GameState.hero_name = text if text.strip_edges() != "" else "Herói"

func _rebuild_preview() -> void:
	if not _preview_pivot:
		return
	for c in _preview_pivot.get_children():
		c.queue_free()
	var hero := CustomizationData.build_preview_hero(
		_classes[GameState.selected_class], GameState.body_color_index, GameState.accessory_choices)
	_preview_pivot.add_child(hero)

func _process(delta: float) -> void:
	if _preview_pivot:
		_preview_pivot.rotation.y += delta * 0.5

func _on_start() -> void:
	get_tree().change_scene_to_file("res://scenes/Main.tscn")

# ---------------------------------------------------------------------------
# Helpers de estilo
func _style_button(b: Button, selected: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.22, 0.24, 0.32) if selected else Color(0.13, 0.14, 0.19)
	sb.set_border_width_all(2 if selected else 1)
	sb.border_color = Color(1, 0.85, 0.3) if selected else Color(0.3, 0.32, 0.4)
	sb.set_corner_radius_all(6)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)

func _paint_color_button(b: Button, entry: Dictionary, selected: bool) -> void:
	var col: Variant = entry["color"]
	var sb := StyleBoxFlat.new()
	sb.bg_color = col if col != null else Color(0.4, 0.4, 0.45)
	if entry.get("locked", false):
		sb.bg_color = sb.bg_color.darkened(0.55)
	sb.set_border_width_all(3 if selected else 1)
	sb.border_color = Color(1, 1, 1) if selected else Color(0.2, 0.2, 0.25)
	sb.set_corner_radius_all(6)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, sb)

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
