class_name barricadeUnit
extends Node2D

# Frontier wooden barricade that blocks ground enemies until broken.
# Non-repairable mid-run; hides cleanly when HP reaches zero.

const defaultBarricadeHp: float = 150.0
const blockRadius: float = 34.0
const spritePath: String = "res://assets/sprites/world/barricade.png"

# --- Composed Components ---
var health: healthComponent = null
var sprite: Sprite2D = null
var isBroken: bool = false
var initialized: bool = false

# --- Lifecycle & Setup ---

func _ready() -> void:
	ensureComponents()
	if not initialized:
		resetBarricade()

func ensureComponents() -> void:
	if health == null or not is_instance_valid(health):
		var existingHealth: Node = get_node_or_null("health")
		if existingHealth is healthComponent:
			health = existingHealth
		else:
			health = healthComponent.new()
			health.name = "health"
			add_child(health)

	if sprite == null or not is_instance_valid(sprite):
		var existingSprite: Node = get_node_or_null("sprite")
		if existingSprite is Sprite2D:
			sprite = existingSprite
		else:
			sprite = Sprite2D.new()
			sprite.name = "sprite"
			sprite.position = Vector2(0.0, -4.0)
			add_child(sprite)

	if sprite.texture == null:
		sprite.texture = spriteSheetHelper.loadSpriteTexture(spritePath)

# Restores barricade to full health and visibility at battle start or reset.
func resetBarricade() -> void:
	ensureComponents()
	health.setup(defaultBarricadeHp, 0.0)
	isBroken = false
	initialized = true
	visible = true
	queue_redraw()

# --- Duck-Typed Combat Helpers ---

func isAlive() -> bool:
	return not isBroken and health != null and not health.isDead

func getHpRatio() -> float:
	return health.getHpRatio() if health != null else 0.0

func applyIncomingDamage(rawDamage: float) -> float:
	ensureComponents()
	if not isAlive():
		return 0.0

	var dealt: float = health.applyDamage(rawDamage)
	if health.isDead:
		isBroken = true
		visible = false
	queue_redraw()
	return dealt

# --- Diegetic Rendering ---

func _draw() -> void:
	if not isAlive():
		return

	# Ground contact shadow beneath the stakes.
	draw_rect(Rect2(-24.0, 10.0, 48.0, 6.0), Color(0.06, 0.06, 0.09, 0.42))

	# Compact pixel HP bar shown only once damaged.
	var hpRatio: float = health.getHpRatio()
	if hpRatio < 0.999:
		var barW: float = 38.0
		var barY: float = -34.0
		draw_rect(Rect2(-barW * 0.5, barY, barW, 5.0), Color(0.08, 0.08, 0.12, 0.88))
		draw_rect(Rect2(-barW * 0.5 + 1.0, barY + 1.0, (barW - 2.0) * hpRatio, 3.0), Color(0.88, 0.62, 0.24, 1.0))
