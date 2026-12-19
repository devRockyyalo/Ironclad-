class_name projectileUnit
extends Node2D

# Pooled projectile supporting homing shots, ground-lobbed mortar arcs, splash AoE,
# ray piercing, Blazing Volleys (+45% dmg + burn), Shatter Focus (1.6x chilled crit), and boss multipliers.

const defaultHitRadius: float = 26.0
const pierceRayHalfWidth: float = 28.0
const blazingVolleyDamageMult: float = 1.45
const blazingVolleyBurnDps: float = 8.0
const blazingVolleyBurnDuration: float = 3.0

# --- Pool & Flight State ---
var isActive: bool = false
var projectileConfig: Dictionary = {}
var startPos: Vector2 = Vector2.ZERO
var targetPos: Vector2 = Vector2.ZERO
var targetNode: Node2D = null
var moveDir: Vector2 = Vector2.RIGHT
var travelSpeed: float = 460.0
var elapsedTime: float = 0.0
var totalFlightTime: float = 0.1
var maxTravelDist: float = 400.0
var traveledDist: float = 0.0
var hitTargets: Array = []
var lastHits: Array = []
var visualHeightOffset: float = 0.0
var visualStyle: String = "arrow"

# --- Pool Lifecycle ---

func _ready() -> void:
	visible = isActive

func activate(cfg: Dictionary) -> void:
	projectileConfig = cfg.duplicate()
	isActive = true
	visible = true

	startPos = cfg.get("startPos", Vector2.ZERO)
	targetPos = cfg.get("targetPos", startPos + Vector2.RIGHT)
	var rawTarget: Variant = cfg.get("target", null)
	targetNode = rawTarget as Node2D if (rawTarget != null and is_instance_valid(rawTarget) and rawTarget is Node2D) else null
	global_position = startPos

	var deltaVec: Vector2 = targetPos - startPos
	var dist: float = maxf(1.0, deltaVec.length())
	moveDir = deltaVec.normalized() if deltaVec.length_squared() > 0.001 else Vector2.RIGHT
	travelSpeed = maxf(60.0, float(cfg.get("speed", 460.0)))
	elapsedTime = 0.0
	totalFlightTime = dist / travelSpeed
	traveledDist = 0.0
	maxTravelDist = maxf(dist + 48.0, float(cfg.get("maxRange", dist + 140.0)))
	visualHeightOffset = 0.0
	hitTargets.clear()
	lastHits.clear()
	visualStyle = mapTurretStyle(str(cfg.get("turretId", "")))
	queue_redraw()

func deactivate() -> void:
	isActive = false
	visible = false
	targetNode = null
	hitTargets.clear()
	projectileConfig.clear()
	visualHeightOffset = 0.0
	queue_redraw()

func mapTurretStyle(turretId: String) -> String:
	match turretId:
		"cannonTower":
			return "cannon"
		"frostSpire":
			return "frost"
		"flameBrazier":
			return "flame"
		"ballistaTower":
			return "ballista"
		"mortarTower":
			return "mortar"
		"acidSpit":
			return "acid"
		_:
			return "arrow"

# --- Per-Tick Flight Update ---

# Advances projectile flight and returns true when impact or max travel completes.
func tickProjectile(delta: float, enemies: Array, mods: Dictionary = {}, battleRef: Object = null) -> bool:
	if not isActive:
		return true
	if delta <= 0.0:
		return false

	var isLobbed: bool = bool(projectileConfig.get("isLobbed", false))
	var pierceCount: int = int(projectileConfig.get("pierceCount", 1))
	var splashRadius: float = float(projectileConfig.get("splashRadius", 0.0))

	if isLobbed:
		return tickLobbedFlight(delta, enemies, mods, battleRef)
	if pierceCount > 1 or bool(projectileConfig.get("useLineHit", false)):
		return tickPiercingFlight(delta, enemies, mods, pierceCount)
	return tickHomingFlight(delta, enemies, mods, splashRadius, battleRef)

func tickLobbedFlight(delta: float, enemies: Array, mods: Dictionary, battleRef: Object) -> bool:
	elapsedTime += delta
	var progress: float = clampf(elapsedTime / maxf(0.05, totalFlightTime), 0.0, 1.0)
	global_position = startPos.lerp(targetPos, progress)
	var arcPeak: float = clampf(startPos.distance_to(targetPos) * 0.28, 36.0, 90.0)
	visualHeightOffset = sin(progress * PI) * arcPeak
	queue_redraw()

	if progress >= 1.0:
		lastHits = resolveImpactAt(projectileConfig, targetPos, enemies, mods, battleRef)
		deactivate()
		return true
	return false

func tickPiercingFlight(delta: float, enemies: Array, mods: Dictionary, pierceCount: int) -> bool:
	var prevPos: Vector2 = global_position
	var step: float = travelSpeed * delta
	var nextPos: Vector2 = prevPos + moveDir * step
	var canHitFlying: bool = bool(projectileConfig.get("canHitFlying", true))

	# Collect unhit enemies intersecting this movement segment and sort front-to-back.
	var candidates: Array[Dictionary] = []
	for cand in enemies:
		if cand == null or not is_instance_valid(cand) or hitTargets.has(cand):
			continue
		if not targetingComponent.isCandidateAlive(cand):
			continue
		if not canHitFlying and targetingComponent.isCandidateFlying(cand):
			continue
		var enemyPos: Vector2 = targetingComponent.getCandidatePosition(cand)
		var closestPt: Vector2 = Geometry2D.get_closest_point_to_segment(enemyPos, prevPos, nextPos)
		if closestPt.distance_to(enemyPos) <= defaultHitRadius:
			candidates.append({"node": cand, "dist": prevPos.distance_squared_to(enemyPos)})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))

	for entry in candidates:
		if hitTargets.size() >= pierceCount:
			break
		var rawHit: Variant = entry.get("node", null)
		if rawHit == null or not is_instance_valid(rawHit) or not (rawHit is Node2D):
			continue
		var hitNode: Node2D = rawHit as Node2D
		hitTargets.append(hitNode)
		var hitInfo: Dictionary = applyHitToTarget(projectileConfig, hitNode, mods)
		lastHits.append(hitInfo)

	global_position = nextPos
	traveledDist += step
	queue_redraw()

	if hitTargets.size() >= pierceCount or traveledDist >= maxTravelDist:
		deactivate()
		return true
	return false

func tickHomingFlight(delta: float, enemies: Array, mods: Dictionary, splashRadius: float, battleRef: Object) -> bool:
	if targetNode != null and is_instance_valid(targetNode) and targetingComponent.isCandidateAlive(targetNode):
		targetPos = targetingComponent.getCandidatePosition(targetNode)

	var toTarget: Vector2 = targetPos - global_position
	var dist: float = toTarget.length()
	var step: float = travelSpeed * delta

	if dist <= step or dist <= 8.0:
		global_position = targetPos
		if splashRadius > 0.0:
			lastHits = resolveImpactAt(projectileConfig, targetPos, enemies, mods, battleRef)
		elif targetNode != null and is_instance_valid(targetNode) and targetingComponent.isCandidateAlive(targetNode):
			lastHits.append(applyHitToTarget(projectileConfig, targetNode, mods))
		else:
			# Single-target homing shot whose target already died/freed mid-flight finishes cleanly.
			lastHits = []
		deactivate()
		return true

	moveDir = toTarget.normalized()
	global_position += moveDir * step
	queue_redraw()
	return false

# --- Shared Hit & Impact Resolution ---

# Resolves splash, piercing ray, or single-target impact for both live shots and direct unit tests.
static func resolveImpactAt(cfg: Dictionary, impactPos: Vector2, enemies: Array, mods: Dictionary = {}, _battleRef: Object = null) -> Array:
	var hits: Array = []
	var splashRadius: float = float(cfg.get("splashRadius", 0.0))
	var pierceCount: int = int(cfg.get("pierceCount", 1))
	var canHitFlying: bool = bool(cfg.get("canHitFlying", true))

	if splashRadius > 0.0:
		var splashed: Array = targetingComponent.findTargetsInRadius(impactPos, enemies, splashRadius, canHitFlying)
		for target in splashed:
			hits.append(applyHitToTarget(cfg, target, mods))
		return hits

	if pierceCount > 1 or bool(cfg.get("useLineHit", false)):
		var rayStart: Vector2 = cfg.get("startPos", Vector2.ZERO)
		var rawDir: Vector2 = impactPos - rayStart
		var rayDir: Vector2 = rawDir.normalized() if rawDir.length_squared() > 0.001 else Vector2.RIGHT
		var maxRange: float = float(cfg.get("maxRange", maxf(rawDir.length() + 140.0, 390.0)))
		var rayHits: Array[Dictionary] = []

		for cand in enemies:
			if cand == null or not is_instance_valid(cand):
				continue
			if not targetingComponent.isCandidateAlive(cand):
				continue
			if not canHitFlying and targetingComponent.isCandidateFlying(cand):
				continue
			var rel: Vector2 = targetingComponent.getCandidatePosition(cand) - rayStart
			var forward: float = rel.dot(rayDir)
			var perpDist: float = absf(rel.cross(rayDir))
			if forward >= -8.0 and forward <= maxRange and perpDist <= pierceRayHalfWidth:
				rayHits.append({"node": cand, "forward": forward})

		rayHits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["forward"]) < float(b["forward"]))
		var limit: int = mini(pierceCount, rayHits.size())
		for i in range(limit):
			hits.append(applyHitToTarget(cfg, rayHits[i]["node"], mods))
		return hits

	# Validate Variant before assigning to Node2D to avoid GDScript 4 freed-instance errors.
	var rawSingleTarget: Variant = cfg.get("target", null)
	if rawSingleTarget != null and is_instance_valid(rawSingleTarget) and rawSingleTarget is Node2D:
		var singleTarget: Node2D = rawSingleTarget as Node2D
		if targetingComponent.isCandidateAlive(singleTarget):
			if canHitFlying or not targetingComponent.isCandidateFlying(singleTarget):
				hits.append(applyHitToTarget(cfg, singleTarget, mods))
	return hits

# Applies damage (including Shatter Focus, Blazing Volleys once, and boss mult) then on-hit status effects.
static func applyHitToTarget(cfg: Dictionary, target: Node2D, mods: Dictionary = {}) -> Dictionary:
	if target == null or not is_instance_valid(target) or not targetingComponent.isCandidateAlive(target):
		return {"target": target, "damage": 0.0, "rawDamage": 0.0, "isChilledCrit": false, "blazing": false}

	var baseDmg: float = float(cfg.get("damage", 0.0))
	var baseMult: float = float(cfg.get("damageMult", 1.0))
	var blazing: bool = bool(cfg.get("blazingVolleyActive", false)) or bool(mods.get("blazingVolleyActive", false))
	var effectiveMult: float = baseMult * (blazingVolleyDamageMult if blazing else 1.0)
	var shatterActive: bool = bool(cfg.get("shatterFocusActive", false)) or bool(mods.get("shatterFocusActive", false))
	var bossMult: float = float(cfg.get("bossDamageMult", 1.0))

	var targetStatus: statusEffectComponent = null
	if "statusEffects" in target and target.statusEffects != null and is_instance_valid(target.statusEffects):
		targetStatus = target.statusEffects

	var isChilledCrit: bool = shatterActive and targetStatus != null and targetStatus.isChilledOrFrozen()
	var isBossTarget: bool = false
	if target.has_method("isBossUnit"):
		isBossTarget = bool(target.isBossUnit())
	elif "isBoss" in target:
		isBossTarget = bool(target.isBoss)

	var finalRawDmg: float = combatComponent.computeDamage(baseDmg, effectiveMult, isChilledCrit, isBossTarget, bossMult)
	var dealt: float = 0.0
	if target.has_method("applyIncomingDamage"):
		dealt = float(target.applyIncomingDamage(finalRawDmg))
	elif "health" in target and target.health != null and is_instance_valid(target.health):
		var armorBreak: float = targetStatus.getArmorBreak() if targetStatus != null else 0.0
		dealt = float(target.health.applyDamage(finalRawDmg, 0.0, 0.0, armorBreak))

	# Apply status effects after hit damage so first frost shard sets up future Shatter Focus crits.
	if targetStatus != null:
		var statusName: String = str(cfg.get("statusOnHit", ""))
		var statusPower: float = float(cfg.get("statusPower", 0.0))
		var statusDuration: float = float(cfg.get("statusDuration", 0.0))
		match statusName:
			"slow":
				targetStatus.applySlow(statusPower, statusDuration)
			"burn":
				targetStatus.applyBurn(statusPower, statusDuration)
			"freeze":
				targetStatus.applyFreeze(statusDuration, isBossTarget)
			"stun":
				targetStatus.applyStun(statusDuration, isBossTarget)
			"armorBreak":
				targetStatus.applyArmorBreak(statusPower, statusDuration)
		if blazing:
			targetStatus.applyBurn(blazingVolleyBurnDps, blazingVolleyBurnDuration)

	var killed: bool = not targetingComponent.isCandidateAlive(target)
	var rawOwnerHero: Variant = cfg.get("ownerHero", null)
	if (dealt > 0.0 or killed) and rawOwnerHero != null and is_instance_valid(rawOwnerHero) and rawOwnerHero is Object:
		var ownerHero: Object = rawOwnerHero
		if ownerHero.has_method("onProjectileHit"):
			ownerHero.onProjectileHit(dealt, killed, float(cfg.get("ultChargeMult", 1.0)), float(cfg.get("lifestealPercent", 0.0)))
	var onKillCallback: Variant = cfg.get("onKillCallback", null)
	if killed and onKillCallback is Callable and (onKillCallback as Callable).is_valid():
		(onKillCallback as Callable).call(target)

	return {
		"target": target,
		"damage": dealt,
		"rawDamage": finalRawDmg,
		"isChilledCrit": isChilledCrit,
		"blazing": blazing,
		"killed": killed
	}

# --- Pixel-Art Rendering ---

func _draw() -> void:
	if not isActive:
		return

	var drawPos: Vector2 = Vector2(0.0, round(-visualHeightOffset))
	if visualHeightOffset > 1.0:
		draw_rect(Rect2(-5.0, -2.0, 10.0, 4.0), Color(0.05, 0.05, 0.08, 0.45))

	match visualStyle:
		"cannon":
			draw_rect(Rect2(drawPos.x - 4.0, drawPos.y - 4.0, 8.0, 8.0), Color(0.14, 0.14, 0.18, 1.0))
			draw_rect(Rect2(drawPos.x - 2.0, drawPos.y - 2.0, 3.0, 3.0), Color(0.55, 0.58, 0.65, 1.0))
		"mortar":
			draw_rect(Rect2(drawPos.x - 5.0, drawPos.y - 5.0, 10.0, 10.0), Color(0.20, 0.16, 0.16, 1.0))
			draw_rect(Rect2(drawPos.x - 3.0, drawPos.y - 3.0, 4.0, 4.0), Color(0.95, 0.55, 0.22, 1.0))
		"frost":
			draw_rect(Rect2(drawPos.x - 4.0, drawPos.y - 4.0, 8.0, 8.0), Color(0.32, 0.78, 1.0, 1.0))
			draw_rect(Rect2(drawPos.x - 2.0, drawPos.y - 2.0, 4.0, 4.0), Color(0.86, 0.98, 1.0, 1.0))
		"flame":
			draw_rect(Rect2(drawPos.x - 4.0, drawPos.y - 4.0, 8.0, 8.0), Color(0.98, 0.36, 0.08, 1.0))
			draw_rect(Rect2(drawPos.x - 2.0, drawPos.y - 2.0, 4.0, 4.0), Color(1.0, 0.85, 0.30, 1.0))
		"acid":
			draw_rect(Rect2(drawPos.x - 4.0, drawPos.y - 4.0, 8.0, 8.0), Color(0.28, 0.82, 0.24, 1.0))
			draw_rect(Rect2(drawPos.x - 2.0, drawPos.y - 2.0, 4.0, 4.0), Color(0.76, 1.0, 0.42, 1.0))
		"ballista":
			var endBolt: Vector2 = drawPos + moveDir * 11.0
			var tailBolt: Vector2 = drawPos - moveDir * 9.0
			draw_line(tailBolt, endBolt, Color(0.36, 0.24, 0.14, 1.0), 3.0)
			draw_rect(Rect2(round(endBolt.x) - 2.0, round(endBolt.y) - 2.0, 4.0, 4.0), Color(0.88, 0.92, 0.96, 1.0))
		_:
			var endArr: Vector2 = drawPos + moveDir * 7.0
			var tailArr: Vector2 = drawPos - moveDir * 5.0
			draw_line(tailArr, endArr, Color(0.82, 0.72, 0.50, 1.0), 2.0)
			draw_rect(Rect2(round(endArr.x) - 1.0, round(endArr.y) - 1.0, 3.0, 3.0), Color(0.94, 0.96, 1.0, 1.0))
