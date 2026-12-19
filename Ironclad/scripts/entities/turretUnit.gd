class_name turretUnit
extends Node2D

# Battlement turret supporting all 8 Build 1 mechanics: single-target, splash, frost slow,
# flame burn, lightning chain, piercing anti-boss ballista, minRange mortar, and non-stacking aura banner.

const chainJumpRadius: float = 120.0
const muzzleOffset: Vector2 = Vector2(0.0, -10.0)
const recoilDuration: float = 0.12
const arcDisplayDuration: float = 0.18

# --- Core State & Components ---
var template: turretTemplate = null
var padIndex: int = -1
var fireCooldown: float = 0.0
var statusEffects: statusEffectComponent = null

# --- Visual Nodes & Animation State ---
var baseSprite: Sprite2D = null
var headSprite: Sprite2D = null
var recoilTimer: float = 0.0
var arcTimer: float = 0.0
var activeArcSegments: Array = []

# --- Lifecycle & Setup ---

func _ready() -> void:
	ensureNodes()

func ensureNodes() -> void:
	if statusEffects == null or not is_instance_valid(statusEffects):
		var existingStatus: Node = get_node_or_null("statusEffects")
		if existingStatus is statusEffectComponent:
			statusEffects = existingStatus
		else:
			statusEffects = statusEffectComponent.new()
			statusEffects.name = "statusEffects"
			add_child(statusEffects)

	if baseSprite == null or not is_instance_valid(baseSprite):
		var existingBase: Node = get_node_or_null("baseSprite")
		if existingBase is Sprite2D:
			baseSprite = existingBase
		else:
			baseSprite = Sprite2D.new()
			baseSprite.name = "baseSprite"
			baseSprite.position = Vector2(0.0, 10.0)
			baseSprite.z_index = 0
			add_child(baseSprite)

	if headSprite == null or not is_instance_valid(headSprite):
		var existingHead: Node = get_node_or_null("headSprite")
		if existingHead is Sprite2D:
			headSprite = existingHead
		else:
			headSprite = Sprite2D.new()
			headSprite.name = "headSprite"
			headSprite.position = Vector2.ZERO
			headSprite.z_index = 1
			add_child(headSprite)

func setup(turretData: turretTemplate, padIdx: int) -> void:
	ensureNodes()
	template = turretData
	padIndex = padIdx
	fireCooldown = 0.0
	recoilTimer = 0.0
	arcTimer = 0.0
	activeArcSegments.clear()
	statusEffects.resetAll()

	if template != null:
		baseSprite.texture = spriteSheetHelper.loadSpriteTexture(template.baseTexturePath)
		headSprite.texture = spriteSheetHelper.loadSpriteTexture(template.headTexturePath)
	else:
		baseSprite.texture = null
		headSprite.texture = null

	headSprite.position = Vector2.ZERO
	headSprite.flip_h = false
	queue_redraw()

# --- Aura Emission (Banner Tower) ---

# Applies non-stacking frame aura bonuses to nearby turrets and allies (excludes self).
func applyAura(turrets: Array, allies: Array) -> void:
	if template == null or not template.isAuraTower:
		return

	var auraRad: float = template.auraRadius
	for other in turrets:
		if other == null or not is_instance_valid(other) or other == self:
			continue
		if global_position.distance_to(targetingComponent.getCandidatePosition(other)) <= auraRad:
			if "statusEffects" in other and other.statusEffects != null and is_instance_valid(other.statusEffects):
				other.statusEffects.setAuraBonus("turretSpeed", template.auraTurretSpeedBonus)

	for ally in allies:
		if ally == null or not is_instance_valid(ally):
			continue
		if not targetingComponent.isCandidateAlive(ally):
			continue
		if global_position.distance_to(targetingComponent.getCandidatePosition(ally)) <= auraRad:
			if "statusEffects" in ally and ally.statusEffects != null and is_instance_valid(ally.statusEffects):
				ally.statusEffects.setAuraBonus("allyDamage", template.auraAllyDamageBonus)

# --- Combat Tick ---

func tickTurret(delta: float, enemies: Array, mods: Dictionary = {}, battleRef: Object = null) -> Dictionary:
	ensureNodes()
	var result: Dictionary = {"fired": false, "target": null, "hits": []}

	if delta > 0.0:
		statusEffects.tick(delta)
		updateVisualTimers(delta)

	if template == null or template.isAuraTower:
		return result

	if delta > 0.0:
		fireCooldown = maxf(0.0, fireCooldown - delta)
	if fireCooldown > 0.0:
		return result

	var target: Node2D = targetingComponent.selectTarget(
		global_position,
		enemies,
		template.range,
		template.minRange,
		template.canHitFlying,
		"nearest",
		false
	)
	if target == null:
		return result

	var rateMult: float = float(mods.get("turretFireRateMult", 1.0)) * (1.0 + statusEffects.getBuffBonus("turretSpeed"))
	fireCooldown = combatComponent.computeAttackInterval(template.fireRate, rateMult)

	# Face active target horizontally and trigger short recoil bounce.
	headSprite.flip_h = targetingComponent.getCandidatePosition(target).x < global_position.x
	recoilTimer = recoilDuration
	headSprite.position = Vector2(0.0, 3.0)

	var cfg: Dictionary = buildShotConfig(target, mods)
	result["fired"] = true
	result["target"] = target

	# Instant chain lightning (Lightning Coil).
	if template.chainCount > 0:
		var chainTargets: Array = targetingComponent.findChainTargets(
			target,
			enemies,
			template.chainCount,
			chainJumpRadius,
			template.canHitFlying
		)
		var hits: Array = []
		activeArcSegments.clear()
		var prevWorld: Vector2 = global_position + muzzleOffset
		for chainNode in chainTargets:
			var nextWorld: Vector2 = targetingComponent.getCandidatePosition(chainNode)
			activeArcSegments.append([prevWorld - global_position, nextWorld - global_position])
			prevWorld = nextWorld
			hits.append(projectileUnit.applyHitToTarget(cfg, chainNode, mods))
		arcTimer = arcDisplayDuration
		result["hits"] = hits
		queue_redraw()
		return result

	# Pooled projectile delegation when battleController provides spawnProjectile(cfg).
	if battleRef != null and battleRef.has_method("spawnProjectile"):
		battleRef.spawnProjectile(cfg)
		result["hits"] = [{"target": target, "spawned": true}]
		return result

	# Direct resolution fallback for headless tests without a projectile pool.
	result["hits"] = projectileUnit.resolveImpactAt(cfg, target.global_position, enemies, mods, battleRef)
	return result

func buildShotConfig(target: Node2D, mods: Dictionary) -> Dictionary:
	return {
		"startPos": global_position + muzzleOffset,
		"targetPos": targetingComponent.getCandidatePosition(target),
		"target": target,
		"turretId": template.id,
		"damage": template.damage,
		"damageMult": float(mods.get("turretDamageMult", 1.0)),
		"speed": template.projectileSpeed,
		"splashRadius": template.splashRadius,
		"pierceCount": template.pierceCount,
		"maxRange": template.range,
		"bossDamageMult": template.bossDamageMult,
		"canHitFlying": template.canHitFlying,
		"statusOnHit": template.statusOnHit,
		"statusPower": template.statusPower,
		"statusDuration": template.statusDuration,
		"blazingVolleyActive": bool(mods.get("blazingVolleyActive", false)),
		"shatterFocusActive": bool(mods.get("shatterFocusActive", false)),
		"isLobbed": template.id == "mortarTower"
	}

# --- Visual Effects ---

func updateVisualTimers(delta: float) -> void:
	if recoilTimer > 0.0:
		recoilTimer = maxf(0.0, recoilTimer - delta)
		var bounce: float = (recoilTimer / recoilDuration) * 3.0
		headSprite.position = Vector2(0.0, round(bounce))

	if arcTimer > 0.0:
		arcTimer = maxf(0.0, arcTimer - delta)
		if arcTimer <= 0.0:
			activeArcSegments.clear()
		queue_redraw()

func _draw() -> void:
	# Subtle golden ring underneath Banner Towers showing aura coverage.
	if template != null and template.isAuraTower and template.auraRadius > 0.0:
		draw_arc(Vector2.ZERO, template.auraRadius, 0.0, TAU, 40, Color(1.0, 0.84, 0.32, 0.22), 2.0)

	# Crisp jagged lightning arc lines for Lightning Coil hits.
	if arcTimer > 0.0 and not activeArcSegments.is_empty():
		var alpha: float = clampf(arcTimer / arcDisplayDuration, 0.0, 1.0)
		for seg in activeArcSegments:
			var fromPt: Vector2 = seg[0]
			var toPt: Vector2 = seg[1]
			var midPt: Vector2 = (fromPt + toPt) * 0.5 + Vector2(0.0, -6.0)
			draw_line(fromPt, midPt, Color(0.45, 0.88, 1.0, alpha), 3.0)
			draw_line(midPt, toPt, Color(0.45, 0.88, 1.0, alpha), 3.0)
			draw_line(fromPt, midPt, Color(0.92, 0.99, 1.0, alpha), 1.5)
			draw_line(midPt, toPt, Color(0.92, 0.99, 1.0, alpha), 1.5)
