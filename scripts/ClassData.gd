class_name ClassData
extends RefCounted

# Definições das 4 classes jogáveis.
# Cada classe tem stats próprios e um "tipo de ataque": corpo a corpo ou à distância.
# Trocar de classe em jogo: teclas 1, 2, 3 e 4.

enum AttackType { MELEE, RANGED }

var id: String
var display_name: String
var description: String
var color: Color
var max_health: float
var move_speed: float
var attack_type: int        # AttackType.MELEE ou AttackType.RANGED
var damage: float
var attack_range: float     # alcance do golpe (corpo a corpo)
var attack_arc_deg: float   # abertura do golpe em graus (corpo a corpo)
var attack_cooldown: float  # tempo entre ataques (segundos)
var projectile_speed: float # velocidade do projétil (à distância)
var teleport_dodge := false # esquiva: false = rolagem no chão; true = teleporte (mago)

# Ordem das classes = ordem das teclas 1-4 (pedido do jogo):
# 1 Arqueiro, 2 Lanceiro, 3 Guerreiro, 4 Mago
static func all() -> Array:
	return [archer(), lancer(), warrior(), mage()]

static func by_index(index: int) -> ClassData:
	var list := all()
	return list[clampi(index, 0, list.size() - 1)]

static func archer() -> ClassData:
	var c := ClassData.new()
	c.id = "arqueiro"
	c.display_name = "Arqueiro"
	c.description = "Atira flechas rápidas à distância e mira sozinho no dino mais próximo. Ágil e frágil — mantenha distância e desvie."
	c.color = Color(0.35, 0.75, 0.4)
	c.max_health = 90.0
	c.move_speed = 7.0
	c.attack_type = AttackType.RANGED
	c.damage = 22.0
	c.attack_cooldown = 0.35
	c.projectile_speed = 26.0
	return c

static func lancer() -> ClassData:
	var c := ClassData.new()
	c.id = "lanceiro"
	c.display_name = "Lanceiro"
	c.description = "Estocadas de longo alcance corpo a corpo. Equilibrado: fura inimigos à frente sem precisar chegar perto demais."
	c.color = Color(0.35, 0.6, 0.95)
	c.max_health = 120.0
	c.move_speed = 6.2
	c.attack_type = AttackType.MELEE
	c.damage = 30.0
	c.attack_range = 3.4          # lança = bom alcance
	c.attack_arc_deg = 60.0       # golpe estreito (estocada)
	c.attack_cooldown = 0.55
	return c

static func warrior() -> ClassData:
	var c := ClassData.new()
	c.id = "guerreiro"
	c.display_name = "Guerreiro"
	c.description = "Tanque corpo a corpo com golpe largo que acerta vários de uma vez. Muita vida, mas alcance curto."
	c.color = Color(0.9, 0.25, 0.25)
	c.max_health = 150.0
	c.move_speed = 5.8
	c.attack_type = AttackType.MELEE
	c.damage = 38.0
	c.attack_range = 2.4          # espada = alcance curto
	c.attack_arc_deg = 130.0      # golpe largo (corta vários)
	c.attack_cooldown = 0.5
	return c

static func mage() -> ClassData:
	var c := ClassData.new()
	c.id = "mago"
	c.display_name = "Mago"
	c.description = "Tiros mágicos fortes e lentos. Dano altíssimo à distância, mas pouca vida — não dá pra errar muito."
	c.color = Color(0.7, 0.4, 0.95)
	c.max_health = 80.0
	c.move_speed = 6.0
	c.attack_type = AttackType.RANGED
	c.damage = 46.0               # tiro forte...
	c.attack_cooldown = 0.7       # ...mas lento
	c.projectile_speed = 18.0
	c.teleport_dodge = true       # mago teleporta (piscada espectral) em vez de rolar
	return c
