class_name GameState
extends RefCounted

# Estado global simples que sobrevive à troca de cenas (menu -> jogo).
# Variável estática: não precisa de instância nem de autoload.
# Guarda a classe e a customização (cosmética) escolhidas no menu inicial.
static var selected_class := 0
static var hero_name := "Herói"
static var body_color_index := 0          # índice em CustomizationData.body_colors()
static var accessory_choices := {}        # slot_id -> índice da opção (CustomizationData)
