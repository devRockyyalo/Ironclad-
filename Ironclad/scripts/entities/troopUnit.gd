class_name troopUnit
extends Node2D

# Reusable player squad troop & Summoner minion entity supporting all 8 Build 1 roles:
# Warrior, Archer, Spearman (40% pierce), Healer, Gunman (knockback), Shield Tank (135px taunt),
# Elemental Mage (fire/frost/lightning cycle), and flying Spitter Drake (acid splash + armorBreak).

# --- Population & Tactical Constants ---
const maxActivePlayerTroops: int = 16
const guardLeashRadius: float = 200.0
const statusShaderPath: String = "res://assets/shaders/unitStatusShader.gdshader"

const mageBurnDps: float = 8.0
const mageBurnDuration: float = 3.0
const mageSlowPower: float = 0.35
const mageSlowDuration: float = 2.2
const mageChainCount: int = 2
const mageChainJumpRadius: float = 110.0

const drakeSplashRadius: float = 44.0
const drakeArmorBreakAmount: float = 0.20
const drakeArmorBreakDuration: float = 3.5

const golemSplashRadius: float = 78.0
const defaultProjectileSpeed: float = 480.0
const attackAnimDuration: float = 0.22

# --- Composed Components ---
var health: healthComponent = null
var statusEffects: statusEffectComponent = null
var sprite: AnimatedSprite2D = null
var statusMaterial: ShaderMaterial = null

# --- State Properties ---
var template: troopTemplate = null
var guardPosition: Vector2 = Vector2.ZERO
var isSummon: bool = false
var summonKind: String = ""
var lifetimeRemaining: float = -1.0
var elementCycleIndex: int = 0
var splashRadius: float = 0.0
var attackCooldown: float = 0.0
var facingDir: Vector2 = Vector2.RIGHT
var hitFlashAmount: float = 0.0
var attackAnimTimer: float = 0.0
var isMoving: bool = false
var visualArcTimer: float = 0.0
var visualArcPoints: Array[Vector2] = []

# --- Population Cap Helpers (Review Focus #4) ---

# Counts only alive non-summon player troops so Summoner imps and Golem never eat the 16-cap.
static func countActivePlayerTroops(troops: Array) -> int:
	var count: int = 0
	for item in troops:
		if item == null or not is_instance_valid(item):
			continue
		if not targetingComponent.isCandidateAlive(item):
			continue
		if "isSummon" in item and bool(item.isSummon):
			continue
		count += 1
	return count

static func canDeployMorePlayerTroops(troops: Array, cap: int = maxActivePlayerTroops) -> bool:
	return countActivePlayerTroops(troops) < cap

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

func setup(troopData: troopTemplate, guardPos: Vector2, mods: Dictionary = {}, summonFlag: bool = false, kind: String = "", lifetime: float = -1.0) -> void:
	ensureComponents()
	template = troopData
	guardPosition = guardPos
	global_position = guardPos
	isSummon = summonFlag
	summonKind = kind
	lifetimeRemaining = lifetime
	elementCycleIndex = 0
	attackCooldown = 0.0
	facingDir = Vector2.RIGHT
	hitFlashAmount = 0.0
	attackAnimTimer = 0.0
	isMoving = false
	visualArcTimer = 0.0
	visualArcPoints.clear()
	visible = true

	if kind == "golem":
		splashRadius = golemSplashRadius
	elif template != null and template.id == "drakeTroop":
		splashRadius = drakeSplashRadius
	else:
		splashRadius = 0.0

	var hpMult: float = maxf(0.1, float(mods.get("troopHpMult", 1.0)))
	var baseHp: float = template.maxHp if template != null else 100.0
	var baseArmor: float = template.armorPercent if template != null else 0.0
	health.setup(baseHp * hpMult, baseArmor)
	statusEffects.resetAll()

	applyVisualSetup()
	updateStatusShader()
	queue_redraw()

func applyVisualSetup() -> void:
	if template == null:
		sprite.sprite_frames = null
		return

	var tex: Texture2D = spriteSheetHelper.loadSpriteTexture(template.spriteSheetPath)
	var frames: SpriteFrames = spriteSheetHelper.buildSpriteFrames(tex)
	sprite.sprite_frames = frames

	# Elevate flying Drake and scale Summoner minions subtly for silhouette readability.
	if template.isFlying:
		sprite.position = Vector2(0.0, -14.0)
		z_index = 2
	else:
		sprite.position = Vector2(0.0, -4.0)
		z_index = 1

	if summonKind == "golem":
		sprite.scale = Vector2(1.25, 1.25)
	elif summonKind == "imp":
		sprite.scale = Vector2(0.85, 0.85)
	else:
		sprite.scale = Vector2.ONE

	if frames != null and frames.has_animation("idle"):
		sprite.play("idle")

# --- Targeting Duck-Typed Contract ---

func isAlive() -> bool:
	return health != null and not health.isDead

func isFlyingUnit() -> bool:
	return template != null and template.isFlying

func getHpRatio() -> float:
	return health.getHpRatio() if health != null else 0.0

func getMaxHp() -> float:
	return health.maxHp if health != null else 0.0

func getTauntRadius() -> float:
	return template.aggroRadius if template != null else 0.0

# --- Damage Reception ---

func applyIncomingDamage(rawDamage: float, armorPierce: float = 0.0) -> float:
	ensureComponents()
	if not isAlive():
		return 0.0

	var bonusArmor: float = statusEffects.getBuffBonus("armor")
	var armorBreak: float = statusEffects.getArmorBreak()
	var dealt: float = health.applyDamage(rawDamage, armorPierce, bonusArmor, armorBreak)
	if dealt > 0.0:
		hitFlashAmount = 1.0
		updateStatusShader()
		queue_redraw()
	if health.isDead:
		visible = false
	return dealt

# --- Per-Tick AI & Combat ---

func tickTroop(delta: float, enemies: Array, allies: Array, mods: Dictionary = {}, battleRef: Object = null) -> Dictionary:
	ensureComponents()
	var result: Dictionary = {
		"attacked": false,
		"healed": 0.0,
		"target": null,
		"killed": false,
		"element": "",
		"hits": []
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

		# Timed summons (Colossal Golem 18.0s) expire cleanly regardless of invincibility.
		if lifetimeRemaining > 0.0:
			lifetimeRemaining = maxf(0.0, lifetimeRemaining - delta)
			if lifetimeRemaining <= 0.0:
				expireSummon()
				return result

		attackCooldown = maxf(0.0, attackCooldown - delta)
		updateVisualTimers(delta)

	if template == null:
		return result

	if statusEffects.isImmobilized():
		updateVisualState()
		return result

	var speedBonus: float = statusEffects.getBuffBonus("allySpeed") + statusEffects.getBuffBonus("moveSpeed")
	var effectiveSpeed: float = template.moveSpeed * (1.0 + speedBonus) * statusEffects.getSpeedMultiplier()

	# Healer mode prioritizes the lowest-HP damaged ally inside the 200px guard leash.
	if template.attackMode == "heal":
		result = tickHealerBehavior(delta, effectiveSpeed, allies, mods)
		updateVisualState()
		return result

	result = tickCombatBehavior(delta, effectiveSpeed, enemies, mods, battleRef)
	updateVisualState()
	return result

func tickHealerBehavior(delta: float, moveSpeed: float, allies: Array, mods: Dictionary) -> Dictionary:
	var result: Dictionary = {"attacked": false, "healed": 0.0, "target": null, "killed": false, "element": "holy", "hits": []}
	var healTarget: Node2D = targetingComponent.selectTarget(guardPosition, allies, guardLeashRadius, 0.0, true, "lowestAllyHp", false)
	var needsHeal: bool = healTarget != null and targetingComponent.getCandidateHpRatio(healTarget) < 0.999

	if not needsHeal:
		isMoving = moveToward(guardPosition, moveSpeed * maxf(0.0, delta))
		return result

	var targetPos: Vector2 = targetingComponent.getCandidatePosition(healTarget)
	var dist: float = global_position.distance_to(targetPos)
	updateFacing(targetPos)

	if dist > template.attackRange:
		var stepLimit: float = minf(moveSpeed * maxf(0.0, delta), dist - maxf(8.0, template.attackRange - 4.0))
		isMoving = moveToward(targetPos, stepLimit)
		return result

	if attackCooldown > 0.0:
		return result

	var dmgMult: float = float(mods.get("troopDamageMult", 1.0))
	var healAmount: float = template.healAmount * dmgMult
	var healedVal: float = applyHealToAlly(healTarget, healAmount)
	attackCooldown = combatComponent.computeAttackInterval(template.attackRate, getAttackRateMult())
	attackAnimTimer = attackAnimDuration
	result["healed"] = healedVal
	result["target"] = healTarget
	return result

func tickCombatBehavior(delta: float, moveSpeed: float, enemies: Array, mods: Dictionary, battleRef: Object) -> Dictionary:
	var result: Dictionary = {"attacked": false, "healed": 0.0, "target": null, "killed": false, "element": template.damageElement, "hits": []}
	var target: Node2D = targetingComponent.selectTarget(
		guardPosition,
		enemies,
		guardLeashRadius,
		0.0,
		template.canHitFlying,
		template.targetPriority,
		false
	)

	if target == null:
		isMoving = moveToward(guardPosition, moveSpeed * maxf(0.0, delta))
		return result

	var targetPos: Vector2 = targetingComponent.getCandidatePosition(target)
	var dist: float = global_position.distance_to(targetPos)
	updateFacing(targetPos)

	if dist > template.attackRange:
		var stopMargin: float = maxf(4.0, template.attackRange - 4.0)
		var stepLimit: float = minf(moveSpeed * maxf(0.0, delta), dist - stopMargin)
		isMoving = moveToward(targetPos, stepLimit)
		return result

	if attackCooldown > 0.0:
		return result

	attackCooldown = combatComponent.computeAttackInterval(template.attackRate, getAttackRateMult())
	attackAnimTimer = attackAnimDuration
	result["attacked"] = true
	result["target"] = target

	var dmgMult: float = getDamageMultiplier(mods)
	var shatterActive: bool = bool(mods.get("shatterFocusActive", false))

	# Elemental Mage cycles fire (burn) -> frost (slow) -> lightning (2-target chain).
	if template.statusOnHit == "elementCycle":
		var cycle: Dictionary = combatComponent.computeElementCycleNext(elementCycleIndex)
		elementCycleIndex = int(cycle["nextIndex"])
		var elem: String = str(cycle["element"])
		result["element"] = elem
		result["hits"] = executeMageShot(elem, target, enemies, dmgMult, shatterActive, battleRef)
		result["killed"] = anyHitKilled(result["hits"])
		return result

	# Ranged projectile delegation for standard Archer, Imp, and Drake attacks when live pool exists.
	var canDelegateProjectile: bool = (
		battleRef != null
		and battleRef.has_method("spawnProjectile")
		and template.attackMode == "ranged"
		and template.knockbackForce <= 0.0
	)
	if canDelegateProjectile:
		var statusId: String = "armorBreak" if template.statusOnHit == "armorBreak" else ""
		var statusPwr: float = drakeArmorBreakAmount if statusId == "armorBreak" else 0.0
		var statusDur: float = drakeArmorBreakDuration if statusId == "armorBreak" else 0.0
		var projCfg: Dictionary = buildProjectileConfig(target, dmgMult, shatterActive, statusId, statusPwr, statusDur)
		battleRef.spawnProjectile(projCfg)
		result["hits"] = [{"target": target, "spawned": true}]
		return result

	# Splash AoE melee/acid attacks (Colossal Golem 78px slam & Spitter Drake 44px acid).
	if splashRadius > 0.0:
		var splashed: Array = targetingComponent.findTargetsInRadius(targetPos, enemies, splashRadius, template.canHitFlying)
		var hits: Array = []
		for foe in splashed:
			var hitEntry: Dictionary = applyDirectStrike(foe, dmgMult, shatterActive)
			if template.statusOnHit == "armorBreak":
				applyStatusOnEnemy(foe, "armorBreak", drakeArmorBreakAmount, drakeArmorBreakDuration)
			hits.append(hitEntry)
		result["hits"] = hits
		result["killed"] = anyHitKilled(hits)
		return result

	# Single-target strike (Warrior, Archer, Spearman 40% pierce, Gunman knockback, Tank).
	var singleHit: Dictionary = applyDirectStrike(target, dmgMult, shatterActive)
	if template.knockbackForce > 0.0 and is_instance_valid(target):
		applyKnockback(target, template.knockbackForce)
	result["hits"] = [singleHit]
	result["killed"] = bool(singleHit.get("killed", false))
	return result

# --- Combat Helpers ---

func getDamageMultiplier(mods: Dictionary) -> float:
	var baseMult: float = float(mods.get("troopDamageMult", 1.0))
	var buffBonus: float = statusEffects.getBuffBonus("allyDamage") + statusEffects.getBuffBonus("allyEnrage")
	return maxf(0.0, baseMult * (1.0 + buffBonus))

func getAttackRateMult() -> float:
	return maxf(0.1, 1.0 + statusEffects.getBuffBonus("attackSpeed") + statusEffects.getBuffBonus("allySpeed"))

func executeMageShot(elem: String, target: Node2D, enemies: Array, dmgMult: float, shatterActive: bool, battleRef: Object) -> Array:
	var hits: Array = []
	if elem == "lightning":
		var chainTargets: Array = targetingComponent.findChainTargets(target, enemies, mageChainCount, mageChainJumpRadius, template.canHitFlying)
		visualArcPoints.clear()
		visualArcPoints.append(Vector2.ZERO)
		for chainNode in chainTargets:
			visualArcPoints.append(targetingComponent.getCandidatePosition(chainNode) - global_position)
			hits.append(applyDirectStrike(chainNode, dmgMult, shatterActive))
		visualArcTimer = 0.16
		queue_redraw()
		return hits

	var statusId: String = "burn" if elem == "fire" else "slow"
	var power: float = mageBurnDps if elem == "fire" else mageSlowPower
	var duration: float = mageBurnDuration if elem == "fire" else mageSlowDuration

	if battleRef != null and battleRef.has_method("spawnProjectile"):
		battleRef.spawnProjectile(buildProjectileConfig(target, dmgMult, shatterActive, statusId, power, duration))
		hits.append({"target": target, "spawned": true})
		return hits

	var hitEntry: Dictionary = applyDirectStrike(target, dmgMult, shatterActive)
	applyStatusOnEnemy(target, statusId, power, duration)
	hits.append(hitEntry)
	return hits

func buildProjectileConfig(target: Node2D, dmgMult: float, shatterActive: bool, statusId: String, power: float, duration: float) -> Dictionary:
	var visualId: String = "archerTower"
	if statusId == "slow":
		visualId = "frostSpire"
	elif statusId == "burn":
		visualId = "flameBrazier"
	elif statusId == "armorBreak":
		visualId = "acidSpit"
	return {
		"startPos": global_position + Vector2(0.0, -8.0),
		"targetPos": targetingComponent.getCandidatePosition(target),
		"target": target,
		"turretId": visualId,
		"damage": template.attackDamage,
		"damageMult": dmgMult,
		"speed": defaultProjectileSpeed,
		"splashRadius": splashRadius,
		"pierceCount": 1,
		"maxRange": template.attackRange + 40.0,
		"canHitFlying": template.canHitFlying,
		"statusOnHit": statusId,
		"statusPower": power,
		"statusDuration": duration,
		"shatterFocusActive": shatterActive
	}

func applyDirectStrike(target: Node2D, dmgMult: float, shatterActive: bool) -> Dictionary:
	if target == null or not is_instance_valid(target) or not targetingComponent.isCandidateAlive(target):
		return {"target": target, "damage": 0.0, "killed": false}

	var targetStatus: statusEffectComponent = getEntityStatus(target)
	var isChilledCrit: bool = shatterActive and targetStatus != null and targetStatus.isChilledOrFrozen()
	var isBossTarget: bool = isEntityBoss(target)
	var rawDmg: float = combatComponent.computeDamage(template.attackDamage, dmgMult, isChilledCrit, isBossTarget, 1.0)
	var armorPierce: float = template.armorPiercePercent

	var dealt: float = 0.0
	if target.has_method("applyIncomingDamage") and target.get_method_argument_count("applyIncomingDamage") >= 2:
		dealt = float(target.applyIncomingDamage(rawDmg, armorPierce))
	elif "health" in target and target.health != null and is_instance_valid(target.health):
		var armorBreak: float = targetStatus.getArmorBreak() if targetStatus != null else 0.0
		dealt = float(target.health.applyDamage(rawDmg, armorPierce, 0.0, armorBreak))
	elif target.has_method("applyIncomingDamage"):
		dealt = float(target.applyIncomingDamage(rawDmg))

	var killed: bool = not targetingComponent.isCandidateAlive(target)
	return {"target": target, "damage": dealt, "killed": killed}

func applyStatusOnEnemy(target: Node2D, statusId: String, power: float, duration: float) -> void:
	var targetStatus: statusEffectComponent = getEntityStatus(target)
	if targetStatus == null:
		return
	match statusId:
		"burn":
			targetStatus.applyBurn(power, duration)
		"slow":
			targetStatus.applySlow(power, duration)
		"armorBreak":
			targetStatus.applyArmorBreak(power, duration)

func applyKnockback(target: Node2D, forcePx: float) -> void:
	if target == null or not is_instance_valid(target) or not targetingComponent.isCandidateAlive(target):
		return
	var targetPos: Vector2 = targetingComponent.getCandidatePosition(target)
	var offset: Vector2 = targetPos - global_position
	var pushDir: Vector2 = offset.normalized() if offset.length_squared() > 0.001 else facingDir
	var nextPos: Vector2 = targetPos + pushDir * forcePx
	nextPos.x = clampf(nextPos.x, 16.0, 1584.0)
	nextPos.y = clampf(nextPos.y, 16.0, 884.0)
	target.global_position = nextPos

func applyHealToAlly(ally: Node2D, amount: float) -> float:
	if ally == null or not is_instance_valid(ally) or amount <= 0.0:
		return 0.0
	if "health" in ally and ally.health != null and is_instance_valid(ally.health):
		return float(ally.health.heal(amount))
	if ally.has_method("heal"):
		return float(ally.heal(amount))
	return 0.0

func expireSummon() -> void:
	health.currentHp = 0.0
	health.isDead = true
	health.died.emit()
	visible = false

# --- Utility Helpers ---

func getEntityStatus(entity: Node2D) -> statusEffectComponent:
	if "statusEffects" in entity and entity.statusEffects != null and is_instance_valid(entity.statusEffects):
		return entity.statusEffects
	return null

func isEntityBoss(entity: Node2D) -> bool:
	if entity.has_method("isBossUnit"):
		return bool(entity.isBossUnit())
	if "isBoss" in entity:
		return bool(entity.isBoss)
	return false

func anyHitKilled(hits: Array) -> bool:
	for entry in hits:
		if bool(entry.get("killed", false)):
			return true
	return false

func moveToward(targetPos: Vector2, maxStep: float) -> bool:
	if maxStep <= 0.0:
		return false
	var offset: Vector2 = targetPos - global_position
	var dist: float = offset.length()
	if dist <= 0.001:
		return false
	var dir: Vector2 = offset / dist
	global_position += dir * minf(maxStep, dist)
	facingDir = dir
	return true

func updateFacing(targetPos: Vector2) -> void:
	var offset: Vector2 = targetPos - global_position
	if offset.length_squared() > 0.001:
		facingDir = offset.normalized()

# --- Visuals & Shader Sync ---

func updateVisualTimers(delta: float) -> void:
	if hitFlashAmount > 0.0:
		hitFlashAmount = maxf(0.0, hitFlashAmount - delta * 6.0)
	if attackAnimTimer > 0.0:
		attackAnimTimer = maxf(0.0, attackAnimTimer - delta)
	if visualArcTimer > 0.0:
		visualArcTimer = maxf(0.0, visualArcTimer - delta)
		if visualArcTimer <= 0.0:
			visualArcPoints.clear()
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
	var blessingVal: float = 1.0 if health.isInvincible() else 0.0
	statusMaterial.set_shader_parameter("hitFlash", hitFlashAmount)
	statusMaterial.set_shader_parameter("freezeAmount", freezeVal)
	statusMaterial.set_shader_parameter("burnAmount", burnVal)
	statusMaterial.set_shader_parameter("blessingAmount", blessingVal)

func _draw() -> void:
	if not isAlive():
		return

	# Ground contact shadow (shifted lower for flying Drake).
	var shadowY: float = 14.0 if isFlyingUnit() else 12.0
	var shadowW: float = 24.0 if summonKind == "golem" else 16.0
	draw_rect(Rect2(-shadowW * 0.5, shadowY, shadowW, 5.0), Color(0.05, 0.06, 0.10, 0.42))

	# Subtle taunt indicator ring under Shield Tank and Colossal Golem.
	var tauntRad: float = getTauntRadius()
	if tauntRad > 0.0:
		draw_arc(Vector2(0.0, 10.0), 18.0, 0.0, TAU, 20, Color(0.95, 0.78, 0.30, 0.40), 1.5)

	# Lightning mini-chain visual for Elemental Mage.
	if visualArcTimer > 0.0 and visualArcPoints.size() >= 2:
		var alpha: float = clampf(visualArcTimer / 0.16, 0.0, 1.0)
		for i in range(visualArcPoints.size() - 1):
			draw_line(visualArcPoints[i], visualArcPoints[i + 1], Color(0.45, 0.90, 1.0, alpha), 2.5)

	# Diegetic compact health bar shown only when damaged.
	var hpRatio: float = health.getHpRatio()
	if hpRatio < 0.999:
		var barW: float = 34.0 if summonKind == "golem" else 24.0
		var barY: float = -34.0 if isFlyingUnit() else -28.0
		draw_rect(Rect2(-barW * 0.5, barY, barW, 4.0), Color(0.08, 0.08, 0.12, 0.85))
		draw_rect(Rect2(-barW * 0.5 + 1.0, barY + 1.0, (barW - 2.0) * hpRatio, 2.0), Color(0.28, 0.88, 0.44, 1.0))
