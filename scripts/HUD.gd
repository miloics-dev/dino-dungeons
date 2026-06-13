class_name HUD
extends CanvasLayer

# Interface 2D sobreposta ao jogo: barra de vida, classe atual, info da fase,
# mensagens centrais e a barra de vida do chefe. Tudo montado por código.

var _root: Control
var _hp_bar: ProgressBar
var _hp_label: Label
var _class_label: Label
var _info_label: Label
var _companion_label: Label
var _hint_label: Label
var _message_label: Label
var _boss_bar: ProgressBar
var _boss_label: Label
var _skill_slots: Array = []
var _skill_caption: Label
var _inventory: Control

func _ready() -> void:
	layer = 10

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0
	_hp_bar.max_value = 100
	_hp_bar.value = 100
	_hp_bar.show_percentage = false
	_hp_bar.size = Vector2(340, 26)
	_root.add_child(_hp_bar)

	_hp_label = _make_label(18, Color.WHITE)
	_root.add_child(_hp_label)

	_class_label = _make_label(18, Color(1, 0.9, 0.55))
	_root.add_child(_class_label)

	_info_label = _make_label(18, Color.WHITE)
	_root.add_child(_info_label)

	_companion_label = _make_label(17, Color(1.0, 0.8, 0.5))
	_companion_label.visible = false
	_root.add_child(_companion_label)

	_hint_label = _make_label(14, Color(0.82, 0.82, 0.88))
	_hint_label.text = "Mover: WASD/Setas   •   Atacar: Mouse esq. / J   •   Rolar: Espaço   •   Reiniciar: R"
	_root.add_child(_hint_label)

	_message_label = _make_label(44, Color.WHITE)
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message_label.visible = false
	_root.add_child(_message_label)

	_boss_label = _make_label(18, Color(1, 0.65, 0.65))
	_boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_label.visible = false
	_root.add_child(_boss_label)

	_boss_bar = ProgressBar.new()
	_boss_bar.min_value = 0
	_boss_bar.max_value = 100
	_boss_bar.value = 100
	_boss_bar.show_percentage = false
	_boss_bar.size = Vector2(440, 22)
	_boss_bar.visible = false
	_root.add_child(_boss_bar)

	# Barra de skills (4 slots travados — destravam ao subir de nível; só visual por ora)
	_skill_caption = _make_label(13, Color(0.72, 0.74, 0.82))
	_skill_caption.text = "SKILLS — destravam ao subir de nível"
	_skill_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_skill_caption)
	for i in 4:
		var slot := _make_skill_slot(str(i + 1))
		_root.add_child(slot)
		_skill_slots.append(slot)

	# Inventário (placeholder; abre/fecha com I)
	_inventory = _build_inventory()
	_root.add_child(_inventory)

	get_viewport().size_changed.connect(_layout)
	_layout()

func _make_label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	_hp_bar.position = Vector2(24, 24)
	_hp_label.position = Vector2(32, 26)
	_class_label.position = Vector2(24, 58)
	_info_label.position = Vector2(24, 84)
	_companion_label.position = Vector2(24, 110)
	_hint_label.position = Vector2(24, vp.y - 38)
	_message_label.position = Vector2(0, vp.y * 0.38)
	_message_label.size = Vector2(vp.x, 120)
	_boss_label.position = Vector2(vp.x * 0.5 - 220, 18)
	_boss_label.size = Vector2(440, 24)
	_boss_bar.position = Vector2(vp.x * 0.5 - 220, 46)

	# Barra de skills centralizada na base
	var n := _skill_slots.size()
	var total_w := n * 64.0 + (n - 1) * 10.0
	var start_x := vp.x * 0.5 - total_w * 0.5
	var bar_y := vp.y - 116.0
	for i in n:
		_skill_slots[i].position = Vector2(start_x + i * 74.0, bar_y)
	_skill_caption.position = Vector2(vp.x * 0.5 - 200, bar_y - 22)
	_skill_caption.size = Vector2(400, 18)
	_inventory.position = Vector2(vp.x * 0.5 - 220, vp.y * 0.5 - 160)

# ---------------------------------------------------------------------------
# API usada pelo Main / Player
func set_health(current: float, maximum: float) -> void:
	_hp_bar.max_value = maximum
	_hp_bar.value = current
	_hp_label.text = "VIDA  %d / %d" % [int(round(current)), int(round(maximum))]

func set_class(data: ClassData) -> void:
	var tipo := "à distância" if data.attack_type == ClassData.AttackType.RANGED else "corpo a corpo"
	var nome := GameState.hero_name if GameState.hero_name.strip_edges() != "" else "Herói"
	_class_label.text = "%s — %s (%s)" % [nome, data.display_name, tipo]

func set_info(text: String) -> void:
	_info_label.text = text

func set_companion(text: String) -> void:
	_companion_label.text = text
	_companion_label.visible = true

func show_message(text: String) -> void:
	_message_label.text = text
	_message_label.visible = true

func hide_message() -> void:
	_message_label.visible = false

func set_boss(active: bool, current: float = 0.0, maximum: float = 1.0, boss_name: String = "") -> void:
	_boss_label.visible = active
	_boss_bar.visible = active
	if active:
		_boss_label.text = boss_name
		_boss_bar.max_value = maximum
		_boss_bar.value = current

func toggle_inventory() -> void:
	_inventory.visible = not _inventory.visible

# ---------------------------------------------------------------------------
# Construção da barra de skills e do inventário (placeholders)
func _make_skill_slot(key_text: String) -> Control:
	var slot := ColorRect.new()
	slot.color = Color(0.1, 0.11, 0.16, 0.85)
	slot.custom_minimum_size = Vector2(64, 64)
	slot.size = Vector2(64, 64)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Indicador de slot travado (centro)
	var lock := _make_label(22, Color(0.5, 0.52, 0.62))
	lock.text = "—"
	lock.size = Vector2(64, 64)
	lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slot.add_child(lock)
	# Tecla do atalho (canto)
	var key := _make_label(13, Color(0.85, 0.85, 0.9))
	key.text = key_text
	key.position = Vector2(5, 2)
	slot.add_child(key)
	return slot

func _build_inventory() -> Control:
	var panel := ColorRect.new()
	panel.color = Color(0.08, 0.09, 0.14, 0.96)
	panel.size = Vector2(440, 320)
	panel.custom_minimum_size = Vector2(440, 320)
	panel.visible = false
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)
	var t := _make_label(34, Color.WHITE)
	t.text = "INVENTÁRIO"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var s := _make_label(18, Color(0.8, 0.8, 0.86))
	s.text = "Em desenvolvimento"
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(s)
	var h := _make_label(14, Color(0.7, 0.7, 0.78))
	h.text = "(I para fechar)"
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(h)
	return panel
