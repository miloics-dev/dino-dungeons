class_name PauseMenu
extends CanvasLayer

# Menu de pausa (ESC): pausa o jogo e oferece continuar, salvar (placeholder),
# configurações (placeholder) e voltar ao menu inicial.
# process_mode = ALWAYS para funcionar mesmo com a árvore pausada.

var _root: Control
var _menu_box: PanelContainer
var _settings_box: PanelContainer
var _feedback: Label
var _open := false
var _feedback_token := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	_build_ui()
	_apply_open(false)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			if _open and _settings_box.visible:
				_show_settings(false)
			else:
				_apply_open(not _open)
			get_viewport().set_input_as_handled()

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	# Caixa do menu principal
	var menu_center := _full_center()
	_root.add_child(menu_center)
	_menu_box = _make_box("PAUSA")
	menu_center.add_child(_menu_box)
	var mv: VBoxContainer = _menu_box.get_child(0).get_child(0)
	_add_button(mv, "Continuar", _on_continue)
	_add_button(mv, "Salvar progresso", _on_save)
	_add_button(mv, "Configurações", _show_settings.bind(true))
	_add_button(mv, "Voltar ao menu inicial", _on_quit_to_menu)
	_feedback = _info("")
	_feedback.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	_feedback.visible = false
	mv.add_child(_feedback)

	# Caixa de configurações (placeholder)
	var set_center := _full_center()
	_root.add_child(set_center)
	_settings_box = _make_box("CONFIGURAÇÕES")
	set_center.add_child(_settings_box)
	var sv: VBoxContainer = _settings_box.get_child(0).get_child(0)
	sv.add_child(_info("(em desenvolvimento)"))
	sv.add_child(_info("Atalhos das skills: 1   2   3   4"))
	sv.add_child(_info("(remapeamento, áudio e vídeo em breve)"))
	_add_button(sv, "Voltar", _show_settings.bind(false))
	_settings_box.visible = false

func _full_center() -> CenterContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _make_box(title: String) -> PanelContainer:
	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	for m in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(m, 26)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(360, 0)
	vb.add_theme_constant_override("separation", 12)
	margin.add_child(vb)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 34)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	return panel

func _add_button(parent: Node, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	parent.add_child(b)

func _info(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color(0.82, 0.82, 0.88))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _apply_open(open: bool) -> void:
	_open = open
	_root.visible = open
	get_tree().paused = open
	if open:
		_menu_box.visible = true
		_settings_box.visible = false

func _show_settings(on: bool) -> void:
	_settings_box.visible = on
	_menu_box.visible = not on

func _on_continue() -> void:
	_apply_open(false)

func _on_quit_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")

func _on_save() -> void:
	# Salvamento placeholder: grava o mínimo. Save/load completo é um passo futuro.
	var data := { "selected_class": GameState.selected_class, "version": 1 }
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()
	_flash_feedback("Progresso salvo!  (salvamento completo em breve)")

func _flash_feedback(text: String) -> void:
	_feedback.text = text
	_feedback.visible = true
	_feedback_token += 1
	var my := _feedback_token
	await get_tree().create_timer(2.0).timeout
	if _feedback_token == my and is_instance_valid(_feedback):
		_feedback.visible = false
