class_name fortressCore
extends Node2D

# Reusable layered central fortress entity shared by Battle and Fortress Hub live preview.
# Composes healthComponent and statusEffectComponent, wall overlays, facilities, and outer turret pads.

const defaultTurretScenePath: String = "res://scenes/entities/turretUnit.tscn"
const wallReinforceTexturePath: String = "res://assets/sprites/fortress/wall_reinforce.png"
const wallSpikesTexturePath: String = "res://assets/sprites/fortress/wall_spikes.png"
const statusShaderPath: String = "res://assets/shaders/unitStatusShader.gdshader"
const thornsByWallLevel: Array[float] = [0.0, 8.0, 16.0, 26.0]
const facilityDisplayScale: Vector2 = Vector2(0.78, 0.78)

# --- Composed Components ---
var health: healthComponent = null
var statusEffects: statusEffectComponent = null

# --- Fortress State Properties ---
var tierLevel: int = 1
var wallReinforceLevel: int = 0
var wallSpikesLevel: int = 0
var deployRadius: float = 205.0
var fortressCollisionRadius: float = 68.0
var slottedFacilityIds: Array[String] = []
var mountedTurrets: Array[turretUnit] = []
var highlightDeployZone: bool = false
var hitFlashAmount: float = 0.0

# --- Visual Layer Nodes ---
var visualsRoot: Node2D = null
var turretPadsRoot: Node2D = null
var keepSprite: Sprite2D = null
var wallSprite: Sprite2D = null
var wallReinforceSprite: Sprite2D = null
var wallSpikesSprite: Sprite2D = null
var facilitiesRoot: Node2D = null
var turretsRoot: Node2D = null
var sharedStatusMaterial: ShaderMaterial = null

# --- Lifecycle & Component Wiring ---

func _ready() -> void:
	ensureComponents()

func ensureComponents() -> void:
	if health == null or not is_instance_valid(health):
		var existingHealth: Node = get_node_or_null("health")
		if existingHealth is healthComponent:
			health = existingHealth
		else:
			health = healthComponent.new()
			health.name = "health"
			add_child(health)

	if statusEffects == null or not is_instance_valid(statusEffects):
		var existingStatus: Node = get_node_or_null("statusEffects")
		if existingStatus is statusEffectComponent:
			statusEffects = existingStatus
		else:
			statusEffects = statusEffectComponent.new()
			statusEffects.name = "statusEffects"
			add_child(statusEffects)

	if visualsRoot == null or not is_instance_valid(visualsRoot):
		var existingVisuals: Node = get_node_or_null("visuals")
		if existingVisuals is Node2D:
			visualsRoot = existingVisuals
		else:
			visualsRoot = Node2D.new()
			visualsRoot.name = "visuals"
			add_child(visualsRoot)

	turretPadsRoot = ensureChildNode2D(visualsRoot, "turretPadsRoot", 0)
	keepSprite = ensureChildSprite(visualsRoot, "keepSprite", 1)
	wallSprite = ensureChildSprite(visualsRoot, "wallSprite", 2)
	wallReinforceSprite = ensureChildSprite(visualsRoot, "wallReinforceSprite", 3)
	wallSpikesSprite = ensureChildSprite(visualsRoot, "wallSpikesSprite", 4)
	facilitiesRoot = ensureChildNode2D(visualsRoot, "facilitiesRoot", 5)
	turretsRoot = ensureChildNode2D(self, "turretsRoot", 6)

	if sharedStatusMaterial == null and ResourceLoader.exists(statusShaderPath):
		var shaderRes: Shader = load(statusShaderPath)
		if shaderRes != null:
			sharedStatusMaterial = ShaderMaterial.new()
			sharedStatusMaterial.shader = shaderRes
			keepSprite.material = sharedStatusMaterial
			wallSprite.material = sharedStatusMaterial
			wallReinforceSprite.material = sharedStatusMaterial
			wallSpikesSprite.material = sharedStatusMaterial

func ensureChildNode2D(parentNode: Node, childName: String, zIdx: int) -> Node2D:
	var existing: Node = parentNode.get_node_or_null(childName)
	if existing is Node2D:
		existing.z_index = zIdx
		return existing
	var created: Node2D = Node2D.new()
	created.name = childName
	created.z_index = zIdx
	parentNode.add_child(created)
	return created

func ensureChildSprite(parentNode: Node, childName: String, zIdx: int) -> Sprite2D:
	var existing: Node = parentNode.get_node_or_null(childName)
	if existing is Sprite2D:
		existing.z_index = zIdx
		return existing
	var created: Sprite2D = Sprite2D.new()
	created.name = childName
	created.z_index = zIdx
	parentNode.add_child(created)
	return created

func getCatalog() -> Node:
	var mainLoop: MainLoop = Engine.get_main_loop()
	if mainLoop is SceneTree:
		return (mainLoop as SceneTree).root.get_node_or_null("gameCatalog")
	return get_node_or_null("/root/gameCatalog")

# --- State Configuration ---

func configureFromState(tier: int, wallReinforceLv: int, wallSpikesLv: int, facilitySlots: Array, padTurretIds: Array, turretScene: PackedScene = null) -> void:
	ensureComponents()
	var catalog: Node = getCatalog()

	tierLevel = clampi(tier, 1, 3)
	wallReinforceLevel = clampi(wallReinforceLv, 0, 3)
	wallSpikesLevel = clampi(wallSpikesLv, 0, 3)

	var tierData: fortressTierTemplate = catalog.getFortressTier(tierLevel) if catalog != null else null
	var baseMaxHp: float = tierData.maxHp if tierData != null else 500.0
	var baseArmor: float = tierData.baseArmor if tierData != null else 0.0
	var padCount: int = tierData.turretPadCount if tierData != null else 4
	var slotCount: int = tierData.facilitySlotCount if tierData != null else 1
	deployRadius = tierData.deployRadius if tierData != null else 205.0

	var totalMaxHp: float = baseMaxHp + (100.0 * float(wallReinforceLevel))
	var totalArmor: float = baseArmor + (0.05 * float(wallReinforceLevel))
	health.setup(totalMaxHp, totalArmor)
	statusEffects.resetAll()
	hitFlashAmount = 0.0
	updateStatusShader()

	# Layered keep, tier walls, reinforce plates, and spike overlays.
	var keepPath: String = tierData.keepSpritePath if tierData != null else "res://assets/sprites/fortress/tier%d_keep.png" % tierLevel
	var wallPath: String = tierData.wallSpritePath if tierData != null else "res://assets/sprites/fortress/tier%d_wall.png" % tierLevel
	keepSprite.texture = spriteSheetHelper.loadSpriteTexture(keepPath)
	wallSprite.texture = spriteSheetHelper.loadSpriteTexture(wallPath)
	wallReinforceSprite.texture = spriteSheetHelper.loadSpriteTexture(wallReinforceTexturePath)
	wallReinforceSprite.visible = wallReinforceLevel > 0
	wallSpikesSprite.texture = spriteSheetHelper.loadSpriteTexture(wallSpikesTexturePath)
	wallSpikesSprite.visible = wallSpikesLevel > 0

	rebuildFacilities(facilitySlots, slotCount, catalog)
	rebuildTurrets(padTurretIds, padCount, turretScene, catalog)
	queue_redraw()

func rebuildFacilities(facilitySlots: Array, slotCount: int, catalog: Node) -> void:
	clearContainerChildren(facilitiesRoot)
	slottedFacilityIds.clear()

	var positions: Array[Vector2] = getFacilitySlotPositions()
	var limit: int = mini(facilitySlots.size(), mini(slotCount, positions.size()))
	for i in range(limit):
		var facId: String = str(facilitySlots[i])
		if facId.is_empty():
			continue
		slottedFacilityIds.append(facId)
		var facSprite: Sprite2D = Sprite2D.new()
		facSprite.name = "facility_%d_%s" % [i, facId]
		facSprite.position = positions[i]
		facSprite.scale = facilityDisplayScale
		var facData: facilityTemplate = catalog.getFacility(facId) if catalog != null else null
		if facData != null:
			facSprite.texture = spriteSheetHelper.loadSpriteTexture(facData.spritePath)
		facilitiesRoot.add_child(facSprite)

func rebuildTurrets(padTurretIds: Array, padCount: int, turretScene: PackedScene, catalog: Node) -> void:
	clearContainerChildren(turretsRoot)
	mountedTurrets.clear()

	var packedTurret: PackedScene = turretScene
	if packedTurret == null and ResourceLoader.exists(defaultTurretScenePath):
		packedTurret = load(defaultTurretScenePath)

	var positions: Array[Vector2] = getTurretPadPositions()
	var limit: int = mini(padTurretIds.size(), mini(padCount, positions.size()))
	for i in range(limit):
		var tId: String = str(padTurretIds[i])
		if tId.is_empty():
			continue
		var tData: turretTemplate = catalog.getTurret(tId) if catalog != null else null
		if tData == null:
			continue

		var turretInstance: turretUnit = null
		if packedTurret != null:
			turretInstance = packedTurret.instantiate() as turretUnit
		else:
			turretInstance = turretUnit.new()

		turretInstance.name = "turretPad_%d_%s" % [i, tId]
		turretInstance.position = positions[i]
		turretsRoot.add_child(turretInstance)
		turretInstance.setup(tData, i)
		mountedTurrets.append(turretInstance)

func clearContainerChildren(container: Node) -> void:
	if container == null:
		return
	var children: Array[Node] = container.get_children()
	for child in children:
		container.remove_child(child)
		if is_inside_tree():
			child.queue_free()
		else:
			child.free()

# --- Deterministic Spatial Layout ---

func getTurretPadPositions(tierOverride: int = -1) -> Array[Vector2]:
	var targetTier: int = clampi(tierLevel if tierOverride < 0 else tierOverride, 1, 3)
	var positions: Array[Vector2] = []

	if targetTier == 1:
		positions.assign([
			Vector2(-110.0, -86.0),
			Vector2(110.0, -86.0),
			Vector2(-110.0, 86.0),
			Vector2(110.0, 86.0)
		])
		return positions

	if targetTier == 2:
		positions.assign([
			Vector2(-115.0, -82.0),
			Vector2(0.0, -122.0),
			Vector2(115.0, -82.0),
			Vector2(-115.0, 82.0),
			Vector2(0.0, 122.0),
			Vector2(115.0, 82.0)
		])
		return positions

	# Tier 3: 8 evenly spaced octagonal positions on a slight 3/4 oval ring.
	var ringRadius: float = 138.0
	for i in range(8):
		var angle: float = (-PI * 0.5) + (float(i) * TAU / 8.0)
		positions.append(Vector2(cos(angle) * ringRadius * 1.05, sin(angle) * ringRadius * 0.92))
	return positions

func getFacilitySlotPositions() -> Array[Vector2]:
	var positions: Array[Vector2] = []
	positions.assign([
		Vector2(-74.0, 48.0),
		Vector2(74.0, 48.0),
		Vector2(0.0, -76.0)
	])
	return positions

func getDeployRadius() -> float:
	return deployRadius

# --- Combat & Tick Methods ---

func isAlive() -> bool:
	return health != null and not health.isDead

func getMaxHp() -> float:
	return health.maxHp if health != null else 0.0

func getHpRatio() -> float:
	return health.getHpRatio() if health != null else 0.0

func getThornsDamage() -> float:
	ensureComponents()
	var baseThorns: float = thornsByWallLevel[clampi(wallSpikesLevel, 0, 3)]
	return baseThorns + statusEffects.getBuffBonus("fortressThorns")

func applyHit(rawDamage: float, attacker: Node2D = null, isMelee: bool = true) -> float:
	ensureComponents()
	if health.isDead:
		return 0.0

	var bonusArmor: float = statusEffects.getBuffBonus("fortressArmor")
	var armorBreak: float = statusEffects.getArmorBreak()
	var dealt: float = health.applyDamage(rawDamage, 0.0, bonusArmor, armorBreak)
	if dealt > 0.0:
		hitFlashAmount = 1.0
		updateStatusShader()

	if isMelee and attacker != null and is_instance_valid(attacker):
		var thornsDmg: float = getThornsDamage()
		if thornsDmg > 0.0:
			if attacker.has_method("applyIncomingDamage"):
				attacker.applyIncomingDamage(thornsDmg)
			elif "health" in attacker and attacker.health != null and is_instance_valid(attacker.health):
				attacker.health.applyDamage(thornsDmg)

	return dealt

func setDeployZoneHighlight(active: bool) -> void:
	highlightDeployZone = active
	queue_redraw()

func tickFortress(delta: float) -> void:
	ensureComponents()
	if delta <= 0.0:
		return

	health.tick(delta)
	var burnDmg: float = statusEffects.tick(delta)
	if burnDmg > 0.0:
		health.applyDamage(burnDmg)

	if hitFlashAmount > 0.0:
		hitFlashAmount = maxf(0.0, hitFlashAmount - delta * 6.0)
		updateStatusShader()

func updateStatusShader() -> void:
	if sharedStatusMaterial == null:
		return
	sharedStatusMaterial.set_shader_parameter("hitFlash", hitFlashAmount)

# --- Custom Pixel-Art Ring & Pad Rendering ---

func _draw() -> void:
	# Subtle outer pad foundation discs under each tier turret slot.
	var pads: Array[Vector2] = getTurretPadPositions()
	for padPos in pads:
		draw_circle(padPos + Vector2(0.0, 12.0), 22.0, Color(0.18, 0.19, 0.23, 0.55))
		draw_arc(padPos + Vector2(0.0, 12.0), 22.0, 0.0, TAU, 20, Color(0.45, 0.47, 0.52, 0.45), 1.5)

	# Dashed Deploy Zone perimeter ring (brightens while dragging a troop card).
	var ringColor: Color = Color(0.38, 0.88, 1.0, 0.72) if highlightDeployZone else Color(0.86, 0.82, 0.62, 0.20)
	var ringWidth: float = 3.0 if highlightDeployZone else 1.5
	drawDashedCircle(Vector2.ZERO, deployRadius, ringColor, ringWidth, 40)

func drawDashedCircle(center: Vector2, radius: float, color: Color, width: float, dashCount: int) -> void:
	var stepAngle: float = TAU / float(dashCount)
	var dashArc: float = stepAngle * 0.56
	for i in range(dashCount):
		var startAngle: float = float(i) * stepAngle
		draw_arc(center, radius, startAngle, startAngle + dashArc, 4, color, width)
