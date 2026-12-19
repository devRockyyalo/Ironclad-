class_name enemyUnit
extends Node2D

# Reusable enemy and chapter boss entity supporting all 6 Build 1 enemies:
# goblinRaider, direWolf, armoredOrc, hexArcher (ranged), harpyScout (flying ranged),
# and ironRamBoss (ramSlamSummon 120px AoE + 2 goblinRaider reinforcements).

const statusShaderPath: String = "res://assets/shaders/unitStatusShader.gdshader"
const defenderTauntScanRadius: float = 135.0
const defenderMeleeEngageRadius: float = 65.0
const barricadeBuffer: float = 38.0
const bossSlamRadius: float = 120.0
const bossSlamDamageMult: float = 1.35
const bossSummonCount: int = 2
const bossSummonEnemyId: String = "goblinRaider"
const enemyProjectileSpeed: float = 360.0
const attackAnimDuration: float = 0.22
const slamVfxDuration: float = 0.35

# --- Composed Components ---
var health: healthComponent = null
var statusEffects: statusEffectComponent = null
var navAgent: NavigationAgent2D = null
var sprite: AnimatedSprite2D = null
var statusMaterial: ShaderMaterial = null

# --- Enemy State Properties ---
var template: enemyTemplate = null
var waveScale: float = 1.0
var scaledAttackDamage: float = 10.0
var attackCooldown: float = 0.0
var bossAbilityTimer: float = 0.0
var rewardClaimed: bool = false
var facingDir: Vector2 = Vector2.LEFT
var hitFlashAmount: float = 0.0
var attackAnimTimer: float = 0.0
var slamVfxTimer: float = 0.0
var isMoving: bool = false

# --- Lifecycle & Setup ---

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

	if navAgent == null or not is_instance_valid(navAgent):
		var existingNav: Node = get_node_or_null("navAgent")
		if existingNav is NavigationAgent2D:
			navAgent = existingNav
		else:
			navAgent = NavigationAgent2D.new()
			navAgent.name = "navAgent"
			add_child(navAgent)
	navAgent.path_desired_distance = 12.0
	navAgent.target_desired_distance = 16.0
	navAgent.avoidance_enabled = false

	if sprite == null or not is_instance_valid(sprite):
		var existingSprite: Node = get_node_or_null("sprite")
		if existingSprite is AnimatedSprite2D:
			sprite = existingSprite
		else:
			sprite = AnimatedSprite2D.new()
			sprite.name = "sprite"
			add_child(sprite)

	if statusMaterial == null and ResourceLoader.exists(statusShaderPath):
		var shaderRes: Shader = load(statusShaderPath)
		if shaderRes != null:
			statusMaterial = ShaderMaterial.new()
			statusMaterial.shader = shaderRes
			sprite.material = statusMaterial

func setup(enemyData: enemyTemplate, scaleMult := 1.0, startPos := Vector2.ZERO) -> void:
	ensureComponents()
	template = enemyData
	waveScale = maxf(0.1, scaleMult)
	global_position = startPos
	attackCooldown = 0.0
	rewardClaimed = false
	facingDir = Vector2.LEFT
	hitFlashAmount = 0.0
	attackAnimTimer = 0.0
	slamVfxTimer = 0.0
	isMoving = false
	visible = true

	var baseHp: float = template.maxHp if template != null else 50.0
	var baseArmor: float = template.armorPercent if template != null else 0.0
	var baseDmg: float = template.attackDamage if template != null else 10.0

	# Scale HP linearly by waveScale and attackDamage gently at half rate.
	health.setup(baseHp * waveScale, baseArmor)
	scaledAttackDamage = maxf(0.0, baseDmg * (1.0 + (waveScale - 1.0) * 0.5))
	statusEffects.resetAll()

	if template != null and template.isBoss and template.bossAbilityCooldown > 0.0:
		bossAbilityTimer = template.bossAbilityCooldown
	else:
		bossAbilityTimer = 0.0

	applyVisualSetup()
	updateStatusShader()
	queue_redraw()

func applyVisualSetup() -> void:
	if template == null:
		sprite.sprite_frames = null
		return

	var frameSize: Vector2i = Vector2i(128, 128) if template.isBoss else Vector2i(64, 64)
	var tex: Texture2D = spriteSheetHelper.loadSpriteTexture(template.spriteSheetPath)
	var frames: SpriteFrames = spriteSheetHelper.buildSpriteFrames(tex, frameSize)
	sprite.sprite_frames = frames

	if template.isFlying:
		sprite.position = Vector2(0.0, -16.0)
		z_index = 2
	elif template.isBoss:
		sprite.position = Vector2(0.0, -10.0)
		z_index = 1
	else:
		sprite.position = Vector2(0.0, -4.0)
		z_index = 1

	if frames != null and frames.has_animation("idle"):
		sprite.play("idle")

# --- Duck-Typed Targeting Contract ---

func isAlive() -> bool:
	return health != null and not health.isDead

func isFlyingUnit() -> bool:
	return template != null and template.isFlying

func isBossUnit() -> bool:
	return template != null and template.isBoss

func getHpRatio() -> float:
	return health.getHpRatio() if health != null else 0.0

func getMaxHp() -> float:
	return health.maxHp if health != null else 0.0

func getTauntRadius() -> float:
	return 0.0

# --- Damage Reception ---

func applyIncomingDamage(rawDamage: float, armorPierce := 0.0) -> float:
	ensureComponents()
	if not isAlive():
		return 0.0

	var armorBreak: float = statusEffects.getArmorBreak()
	var dealt: float = health.applyDamage(rawDamage, armorPierce, 0.0, armorBreak)
	if dealt > 0.0:
		hitFlashAmount = 1.0
		updateStatusShader()
		queue_redraw()
	if health.isDead:
		visible = false
	return dealt

# --- Main Per-Tick AI, Navigation & Combat ---

func tickEnemy(delta: float, fortress: fortressCore, defenders: Array, barricades: Array, battleRef: Object = null) -> Dictionary:
	ensureComponents()
	var result: Dictionary = {
		"attacked": false,
		"targetKind": "",
		"bossSlam": false,
		"summonedCount": 0
	}

	if not isAlive():
		return result

	isMoving = false
	if delta > 0.0:
		health.tick(delta)
		var burnDmg: float = statusEffects.tick(delta)
		if burnDmg > 0.0:
			health.applyDamage(burnDmg)
			if health.isDead:
				visible = false
				return result

		attackCooldown = maxf(0.0, attackCooldown - delta)
		if template != null and template.isBoss and bossAbilityTimer > 0.0:
			bossAbilityTimer = maxf(0.0, bossAbilityTimer - delta)
		updateVisualTimers(delta)

	if template == null:
		return result

	# Skip movement and attacks completely while frozen or stunned.
	if statusEffects.isImmobilized():
		updateVisualState()
		return result

	# Boss Special: ironRamBoss unleashes Ground Slam and summons 2 goblinRaiders on cooldown.
	if template.isBoss and template.bossAbilityId == "ramSlamSummon" and template.bossAbilityCooldown > 0.0 and bossAbilityTimer <= 0.0:
		var spawned: int = executeBossRamSlam(fortress, defenders, battleRef)
		result["bossSlam"] = true
		result["summonedCount"] = spawned
		bossAbilityTimer = template.bossAbilityCooldown

	# Priority 1: Defenders (with Shield Tank taunt override inside 135px).
	var targetInfo: Dictionary = chooseEnemyTarget(fortress, defenders, barricades)
	var targetNode: Node2D = targetInfo.get("node", null)
	var targetKind: String = str(targetInfo.get("kind", ""))
	var stopDist: float = float(targetInfo.get("stopDist", template.attackRange))

	if targetNode == null or not is_instance_valid(targetNode):
		updateVisualState()
		return result

	var goalPos: Vector2 = targetingComponent.getCandidatePosition(targetNode)
	var distToGoal: float = global_position.distance_to(goalPos)
	updateFacing(goalPos)

	if distToGoal > stopDist:
		var effectiveSpeed: float = template.moveSpeed * statusEffects.getSpeedMultiplier()
		var maxStep: float = effectiveSpeed * maxf(0.0, delta)
		moveTowardGoal(goalPos, maxStep, distToGoal - stopDist)
		updateVisualState()
		return result

	if attackCooldown <= 0.0:
		performEnemyAttack(targetNode, targetKind, goalPos, battleRef)
		result["attacked"] = true
		result["targetKind"] = targetKind

	updateVisualState()
	return result

# --- Target Selection (Defenders -> Barricades -> Fortress) ---

func chooseEnemyTarget(fortress: fortressCore, defenders: Array, barricades: Array) -> Dictionary:
	# 1. Check defenders with taunt override scan up to 135px (or attackRange if ranged).
	var scanRadius: float = maxf(defenderTauntScanRadius, template.attackRange)
	var defender: Node2D = targetingComponent.selectTarget(
		global_position,
		defenders,
		scanRadius,
		0.0,
		template.canHitFlying,
		"nearest",
		true
	)
	if defender != null:
		var distToDef: float = global_position.distance_to(targetingComponent.getCandidatePosition(defender))
		var tauntRad: float = targetingComponent.getCandidateTauntRadius(defender)
		var engageLimit: float = maxf(defenderMeleeEngageRadius, template.attackRange)
		if (tauntRad > 0.0 and distToDef <= tauntRad) or distToDef <= engageLimit:
			return {"node": defender, "kind": "defender", "stopDist": template.attackRange}

	# 2. Ground enemies stop at blocking alive barricades; flying harpyScout bypasses them.
	if not isFlyingUnit():
		var blockingBar: Node2D = findBlockingBarricade(fortress, barricades)
		if blockingBar != null:
			var barStop: float = barricadeUnit.blockRadius + template.collisionRadius + template.attackRange
			return {"node": blockingBar, "kind": "barricade", "stopDist": barStop}

	# 3. Fallback target: central Fortress keep.
	if fortress != null and is_instance_valid(fortress) and fortress.isAlive():
		var fortStop: float = fortress.fortressCollisionRadius + template.collisionRadius + template.attackRange
		return {"node": fortress, "kind": "fortress", "stopDist": fortStop}

	return {"node": null, "kind": "", "stopDist": 0.0}

func findBlockingBarricade(fortress: fortressCore, barricades: Array) -> Node2D:
	var bestBar: Node2D = null
	var bestDist: float = INF
	var enemyToFort: float = global_position.distance_to(fortress.global_position) if (fortress != null and is_instance_valid(fortress)) else INF
	var detectDist: float = barricadeUnit.blockRadius + template.collisionRadius + barricadeBuffer

	for cand in barricades:
		if cand == null or not is_instance_valid(cand):
			continue
		if not targetingComponent.isCandidateAlive(cand):
			continue
		var barPos: Vector2 = targetingComponent.getCandidatePosition(cand)
		var dist: float = global_position.distance_to(barPos)
		if dist > detectDist:
			continue
		var barToFort: float = barPos.distance_to(fortress.global_position) if (fortress != null and is_instance_valid(fortress)) else 0.0
		var isCloserOrDirect: bool = (barToFort <= enemyToFort + 10.0) or (dist <= barricadeUnit.blockRadius + template.collisionRadius + 8.0)
		if isCloserOrDirect and dist < bestDist:
			bestBar = cand
			bestDist = dist
	return bestBar

# --- Navigation & Steering ---

func moveTowardGoal(goalPos: Vector2, maxStep: float, directRemaining: float) -> void:
	if maxStep <= 0.0:
		return

	var steerTarget: Vector2 = goalPos
	var usingNavWaypoint: bool = false

	# Ground enemies query NavigationAgent2D when inside a scene tree with baked regions.
	if not isFlyingUnit() and is_inside_tree() and navAgent != null and is_instance_valid(navAgent):
		var mapRid: RID = navAgent.get_navigation_map()
		if mapRid.is_valid() and NavigationServer2D.map_get_regions(mapRid).size() > 0:
			navAgent.target_position = goalPos
			if not navAgent.is_navigation_finished():
				var nextPt: Vector2 = navAgent.get_next_path_position()
				if nextPt.distance_squared_to(global_position) > 1.0:
					steerTarget = nextPt
					usingNavWaypoint = steerTarget.distance_to(goalPos) > 4.0

	var offset: Vector2 = steerTarget - global_position
	var dist: float = offset.length()
	if dist <= 0.001:
		return

	var allowedStep: float = minf(maxStep, dist) if usingNavWaypoint else minf(maxStep, maxf(0.0, directRemaining))
	if allowedStep <= 0.0:
		return

	var dir: Vector2 = offset / dist
	global_position += dir * allowedStep
	facingDir = dir
	isMoving = true

# --- Attack & Boss Special Execution ---

func performEnemyAttack(targetNode: Node2D, targetKind: String, goalPos: Vector2, battleRef: Object) -> void:
	attackCooldown = combatComponent.computeAttackInterval(template.attackRate, 1.0)
	attackAnimTimer = attackAnimDuration

	var isRangedEnemy: bool = (template.attackMode == "ranged" or template.id == "harpyScout")
	if isRangedEnemy and battleRef != null and battleRef.has_method("spawnEnemyProjectile"):
		battleRef.spawnEnemyProjectile({
			"startPos": global_position + Vector2(0.0, -8.0),
			"targetPos": goalPos,
			"target": targetNode,
			"targetKind": targetKind,
			"damage": scaledAttackDamage,
			"speed": enemyProjectileSpeed,
			"isMelee": false,
			"attacker": self,
			"enemyId": template.id
		})
		return

	var isMeleeHit: bool = not isRangedEnemy
	applyDamageToTarget(targetNode, targetKind, scaledAttackDamage, isMeleeHit)

func applyDamageToTarget(targetNode: Node2D, targetKind: String, dmg: float, isMeleeHit: bool) -> void:
	if targetNode == null or not is_instance_valid(targetNode):
		return
	if targetKind == "fortress" and targetNode.has_method("applyHit"):
		targetNode.applyHit(dmg, self, isMeleeHit)
	elif targetNode.has_method("applyIncomingDamage"):
		targetNode.applyIncomingDamage(dmg)
	elif "health" in targetNode and targetNode.health != null and is_instance_valid(targetNode.health):
		targetNode.health.applyDamage(dmg)

func executeBossRamSlam(fortress: fortressCore, defenders: Array, battleRef: Object) -> int:
	var slamDamage: float = scaledAttackDamage * bossSlamDamageMult
	slamVfxTimer = slamVfxDuration
	attackAnimTimer = attackAnimDuration

	# Ground Slam AoE (120px) damages nearby defenders and Fortress if inside slam reach.
	var nearDefenders: Array = targetingComponent.findTargetsInRadius(global_position, defenders, bossSlamRadius, true)
	for def in nearDefenders:
		applyDamageToTarget(def, "defender", slamDamage, false)

	if fortress != null and is_instance_valid(fortress) and fortress.isAlive():
		if global_position.distance_to(fortress.global_position) <= bossSlamRadius + fortress.fortressCollisionRadius:
			fortress.applyHit(slamDamage, self, false)

	# Summon 2 goblinRaider reinforcements flanking the boss.
	var summoned: int = 0
	if battleRef != null and battleRef.has_method("spawnReinforcementEnemy"):
		var offsets: Array[Vector2] = [Vector2(-38.0, 24.0), Vector2(38.0, 24.0)]
		for i in range(bossSummonCount):
			var spawnPos: Vector2 = global_position + offsets[i % offsets.size()]
			battleRef.spawnReinforcementEnemy(bossSummonEnemyId, spawnPos)
			summoned += 1

	queue_redraw()
	return summoned

# --- Visuals & Shader Sync ---

func updateFacing(targetPos: Vector2) -> void:
	var offset: Vector2 = targetPos - global_position
	if offset.length_squared() > 0.001:
		facingDir = offset.normalized()

func updateVisualTimers(delta: float) -> void:
	if hitFlashAmount > 0.0:
		hitFlashAmount = maxf(0.0, hitFlashAmount - delta * 6.0)
	if attackAnimTimer > 0.0:
		attackAnimTimer = maxf(0.0, attackAnimTimer - delta)
	if slamVfxTimer > 0.0:
		slamVfxTimer = maxf(0.0, slamVfxTimer - delta)
		queue_redraw()
	updateStatusShader()

func updateVisualState() -> void:
	if sprite == null or not is_instance_valid(sprite):
		return
	sprite.flip_h = facingDir.x < -0.05
	if sprite.sprite_frames == null:
		return
	var desiredAnim: String = "attack" if attackAnimTimer > 0.0 else ("move" if isMoving else "idle")
	if sprite.sprite_frames.has_animation(desiredAnim) and sprite.animation != desiredAnim:
		sprite.play(desiredAnim)
	queue_redraw()

func updateStatusShader() -> void:
	if statusMaterial == null:
		return
	var freezeVal: float = 1.0 if statusEffects.isFrozen() else (0.5 if statusEffects.isChilledOrFrozen() else 0.0)
	var burnVal: float = 1.0 if statusEffects.isBurning() else 0.0
	statusMaterial.set_shader_parameter("hitFlash", hitFlashAmount)
	statusMaterial.set_shader_parameter("freezeAmount", freezeVal)
	statusMaterial.set_shader_parameter("burnAmount", burnVal)
	statusMaterial.set_shader_parameter("blessingAmount", 0.0)

func _draw() -> void:
	if not isAlive():
		return

	# Contact ground shadow (shifted lower for flying harpyScout, larger for ironRamBoss).
	var isBossFlag: bool = isBossUnit()
	var shadowY: float = 16.0 if isFlyingUnit() else (20.0 if isBossFlag else 12.0)
	var shadowW: float = 48.0 if isBossFlag else 18.0
	draw_rect(Rect2(-shadowW * 0.5, shadowY, shadowW, 6.0), Color(0.05, 0.05, 0.08, 0.45))

	# Boss Ground Slam expanding shockwave ring.
	if slamVfxTimer > 0.0:
		var progress: float = 1.0 - clampf(slamVfxTimer / slamVfxDuration, 0.0, 1.0)
		var alpha: float = clampf(1.0 - progress, 0.0, 1.0)
		draw_arc(Vector2.ZERO, bossSlamRadius * (0.35 + 0.65 * progress), 0.0, TAU, 32, Color(1.0, 0.42, 0.16, alpha * 0.85), 5.0)

	# Compact pixel HP bar (always shown on boss, shown on regular enemies once damaged).
	var hpRatio: float = health.getHpRatio()
	if isBossFlag or hpRatio < 0.999:
		var barW: float = 64.0 if isBossFlag else 24.0
		var barY: float = -54.0 if isBossFlag else (-36.0 if isFlyingUnit() else -28.0)
		draw_rect(Rect2(-barW * 0.5, barY, barW, 5.0), Color(0.08, 0.08, 0.12, 0.88))
		draw_rect(Rect2(-barW * 0.5 + 1.0, barY + 1.0, (barW - 2.0) * hpRatio, 3.0), Color(0.92, 0.24, 0.22, 1.0))
