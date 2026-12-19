class_name heroUnit
extends Node2D

# Playable Hero entity supporting dual Tactical / Manual control, active skills, and ultimates
# for knightHero (Sword Wave + Aegis Overdrive), archerHero (Multishot + Arrow Flurry),
# and summonerHero (Arcane Imps cap 3 + Colossal Golem cap 1 refreshable 18s).

# --- Hero Tuning & Cap Constants (Review Focus #4) ---
const tacticalInterceptRadius: float = 150.0
const ultPerAttack: float = 4.0
const ultPerKill: float = 8.0
const ultPerSecond: float = 2.0
const passiveRegenPerSecond: float = 4.0
const maxSummonerImps: int = 3
const maxSummonerGolems: int = 1

const swordWaveRange: float = 240.0
const swordWaveHalfWidth: float = 24.0
const swordWaveDamageMult: float = 1.6

const multishotRange: float = 280.0
const multishotAnglesDeg: Array[float] = [-24.0, -12.0, 0.0, 12.0, 24.0]
const arrowFlurrySpeedMult: float = 3.0
const arrowFlurryPierceCount: int = 3
const projectileHitHalfWidth: float = 28.0
const heroProjectileSpeed: float = 560.0

const defaultTroopScenePath: String = "res://scenes/entities/troopUnit.tscn"
const summonImpSpritePath: String = "res://assets/sprites/enemies/summonImp.png"
const summonGolemSpritePath: String = "res://assets/sprites/enemies/summonGolem.png"
const statusShaderPath: String = "res://assets/shaders/unitStatusShader.gdshader"
const attackAnimDuration: float = 0.22

# --- Composed Components ---
var health: healthComponent = null
var statusEffects: statusEffectComponent = null
var sprite: AnimatedSprite2D = null
var statusMaterial: ShaderMaterial = null

# --- Hero State Properties ---
var template: heroTemplate = null
var rallyPoint: Vector2 = Vector2.ZERO
var manualMode: bool = false
var skillCooldownRemaining: float = 0.0
var ultimateCharge: float = 0.0
var ultimateActiveTimer: float = 0.0
var respawnTimer: float = 0.0
var cachedRespawnMult: float = 1.0
var isRespawning: bool = false
var activeMinions: Array[troopUnit] = []
var activeGolem: troopUnit = null
var facingDir: Vector2 = Vector2.RIGHT
var attackCooldown: float = 0.0
var hitFlashAmount: float = 0.0
var attackAnimTimer: float = 0.0
var slashVfxTimer: float = 0.0
var slashVfxDir: Vector2 = Vector2.RIGHT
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

	if sprite == null or not is_instance_valid(sprite):
		var existingSprite: Node = get_node_or_null("sprite")
		if existingSprite is AnimatedSprite2D:
			sprite = existingSprite
		else:
			sprite = AnimatedSprite2D.new()
			sprite.name = "sprite"
			sprite.position = Vector2(0.0, -6.0)
			add_child(sprite)

	if statusMaterial == null and ResourceLoader.exists(statusShaderPath):
		var shaderRes: Shader = load(statusShaderPath)
		if shaderRes != null:
			statusMaterial = ShaderMaterial.new()
			statusMaterial.shader = shaderRes
			sprite.material = statusMaterial

func setup(heroData: heroTemplate, startPos: Vector2) -> void:
	ensureComponents()
	template = heroData
	global_position = startPos
	rallyPoint = startPos
	manualMode = false
	skillCooldownRemaining = 0.0
	ultimateCharge = 0.0
	ultimateActiveTimer = 0.0
	respawnTimer = 0.0
	cachedRespawnMult = 1.0
	isRespawning = false
	activeMinions.clear()
	activeGolem = null
	facingDir = Vector2.RIGHT
	attackCooldown = 0.0
	hitFlashAmount = 0.0
	attackAnimTimer = 0.0
	slashVfxTimer = 0.0
	isMoving = false
	visible = true

	var baseHp: float = template.maxHp if template != null else 250.0
	var baseArmor: float = template.armorPercent if template != null else 0.1
	health.setup(baseHp, baseArmor)
	statusEffects.resetAll()

	if template != null:
		var tex: Texture2D = spriteSheetHelper.loadSpriteTexture(template.spriteSheetPath)
		var frames: SpriteFrames = spriteSheetHelper.buildSpriteFrames(tex)
		sprite.sprite_frames = frames
		if frames != null and frames.has_animation("idle"):
			sprite.play("idle")
	else:
		sprite.sprite_frames = null

	updateStatusShader()
	queue_redraw()

# --- Control & Bounds Helpers ---

func setRallyPoint(pos: Vector2) -> void:
	rallyPoint = pos

func setManualMode(enabled: bool) -> void:
	manualMode = enabled
	if enabled:
		rallyPoint = global_position

# Keeps Hero inside playable world bounds and outside the solid Fortress keep core.
func clampToArena(arenaRect: Rect2, fortressPos: Vector2, fortressBlockRadius: float) -> void:
	var xPos: float = clampf(global_position.x, arenaRect.position.x, arenaRect.end.x)
	var yPos: float = clampf(global_position.y, arenaRect.position.y, arenaRect.end.y)
	global_position = Vector2(xPos, yPos)

	if fortressBlockRadius > 0.0:
		var offset: Vector2 = global_position - fortressPos
		if offset.length() < fortressBlockRadius:
			var pushDir: Vector2 = offset.normalized() if offset.length_squared() > 0.001 else Vector2.DOWN
			global_position = fortressPos + pushDir * fortressBlockRadius
			global_position.x = clampf(global_position.x, arenaRect.position.x, arenaRect.end.x)
			global_position.y = clampf(global_position.y, arenaRect.position.y, arenaRect.end.y)

# --- Targeting Duck-Typed Contract ---

func isAlive() -> bool:
	return health != null and not health.isDead and not isRespawning

func isFlyingUnit() -> bool:
	return false

func getHpRatio() -> float:
	return health.getHpRatio() if health != null else 0.0

func getMaxHp() -> float:
	return health.maxHp if health != null else 0.0

func getTauntRadius() -> float:
	return 0.0

# --- Ultimate & Summon Tracking ---

func addUltimateCharge(rawAmount: float, ultChargeMult: float = 1.0) -> void:
	if rawAmount <= 0.0 or ultChargeMult <= 0.0:
		return
	var needed: float = template.ultimateChargeNeeded if template != null else 100.0
	ultimateCharge = clampf(ultimateCharge + (rawAmount * ultChargeMult), 0.0, needed)

func getUltimateRatio() -> float:
	var needed: float = template.ultimateChargeNeeded if template != null else 100.0
	return clampf(ultimateCharge / maxf(1.0, needed), 0.0, 1.0)

func isUltimateReady() -> bool:
	var needed: float = template.ultimateChargeNeeded if template != null else 100.0
	return isAlive() and ultimateCharge >= needed - 0.001

func getActiveMinionCount() -> int:
	var aliveList: Array[troopUnit] = []
	for imp in activeMinions:
		if imp != null and is_instance_valid(imp) and imp.isAlive():
			aliveList.append(imp)
	activeMinions = aliveList
	return activeMinions.size()

func hasActiveGolem() -> bool:
	if activeGolem != null and is_instance_valid(activeGolem) and activeGolem.isAlive():
		return true
	activeGolem = null
	return false

# --- Damage Reception & Respawn ---

func applyIncomingDamage(rawDamage: float, armorPierce: float = 0.0, mods: Dictionary = {}) -> float:
	ensureComponents()
	if not isAlive():
		return 0.0

	var bonusArmor: float = statusEffects.getBuffBonus("aegisArmor") + statusEffects.getBuffBonus("armor")
	var armorBreak: float = statusEffects.getArmorBreak()
	var dealt: float = health.applyDamage(rawDamage, armorPierce, bonusArmor, armorBreak)
	if dealt > 0.0:
		hitFlashAmount = 1.0
		updateStatusShader()
		queue_redraw()
	if health.isDead:
		startRespawn(mods)
	return dealt

func startRespawn(mods: Dictionary = {}) -> void:
	isRespawning = true
	var baseRespawn: float = template.respawnTime if template != null else 12.0
	var respawnMult: float = maxf(0.1, float(mods.get("heroRespawnMult", cachedRespawnMult)))
	respawnTimer = maxf(0.5, baseRespawn * respawnMult)
	visible = false

# --- Main Tick Update (Dual Control + Auto-Attack) ---

func tickHero(
	delta: float,
	moveInput: Vector2,
	enemies: Array,
	mods: Dictionary = {},
	battleRef: Object = null,
	fortressPos: Vector2 = Vector2(800.0, 395.0),
	fortressBlockRadius: float = 76.0,
	arenaRect: Rect2 = Rect2(40.0, 90.0, 1520.0, 680.0)
) -> Dictionary:
	ensureComponents()
	if mods.has("heroRespawnMult"):
		cachedRespawnMult = maxf(0.1, float(mods.get("heroRespawnMult", 1.0)))
	var result: Dictionary = {"attacked": false, "target": null, "killed": false}

	# Handle downed respawn timer and revive south of fortress keep at full HP.
	if isRespawning:
		if delta > 0.0:
			respawnTimer = maxf(0.0, respawnTimer - delta)
		if respawnTimer <= 0.0:
			isRespawning = false
			health.setup(health.maxHp, health.baseArmor)
			statusEffects.resetAll()
			attackCooldown = 0.0
			global_position = fortressPos + Vector2(0.0, 95.0)
			clampToArena(arenaRect, fortressPos, fortressBlockRadius)
			rallyPoint = global_position
			visible = true
			updateStatusShader()
			queue_redraw()
		return result

	if not isAlive():
		return result

	var ultChargeMult: float = float(mods.get("heroUltChargeMult", 1.0))
	isMoving = false

	if delta > 0.0:
		health.tick(delta)
		var burnDmg: float = statusEffects.tick(delta)
		if burnDmg > 0.0:
			health.applyDamage(burnDmg)
			if health.isDead:
				startRespawn(mods)
				return result

		skillCooldownRemaining = maxf(0.0, skillCooldownRemaining - delta)
		ultimateActiveTimer = maxf(0.0, ultimateActiveTimer - delta)
		attackCooldown = maxf(0.0, attackCooldown - delta)
		addUltimateCharge(ultPerSecond * delta, ultChargeMult)
		health.heal(passiveRegenPerSecond * delta)
		updateVisualTimers(delta)

	if template == null:
		return result

	var speedBonus: float = statusEffects.getBuffBonus("aegisSpeed") + statusEffects.getBuffBonus("allySpeed") + statusEffects.getBuffBonus("moveSpeed")
	var heroSpeedMult: float = maxf(0.1, float(mods.get("heroSpeedMult", 1.0)))
	var effectiveSpeed: float = template.moveSpeed * heroSpeedMult * (1.0 + speedBonus) * statusEffects.getSpeedMultiplier()

	# Dual Control: Manual moves directly & updates rallyPoint; Tactical intercepts within 150px of rallyPoint.
	if manualMode:
		if moveInput.length_squared() > 0.0001 and not statusEffects.isImmobilized():
			var dir: Vector2 = moveInput.limit_length(1.0)
			global_position += dir * effectiveSpeed * maxf(0.0, delta)
			facingDir = dir.normalized()
			isMoving = true
		clampToArena(arenaRect, fortressPos, fortressBlockRadius)
		rallyPoint = global_position
	else:
		var interceptTarget: Node2D = targetingComponent.selectTarget(
			rallyPoint,
			enemies,
			tacticalInterceptRadius,
			0.0,
			template.canHitFlying,
			"nearest",
			false
		)
		if interceptTarget != null:
			var tgtPos: Vector2 = targetingComponent.getCandidatePosition(interceptTarget)
			var distToTgt: float = global_position.distance_to(tgtPos)
			var stopDist: float = maxf(8.0, template.attackRange - 8.0)
			updateFacing(tgtPos)
			if distToTgt > stopDist and not statusEffects.isImmobilized():
				isMoving = moveToward(tgtPos, minf(effectiveSpeed * maxf(0.0, delta), distToTgt - stopDist))
		elif global_position.distance_to(rallyPoint) > 2.0 and not statusEffects.isImmobilized():
			isMoving = moveToward(rallyPoint, effectiveSpeed * maxf(0.0, delta))
		clampToArena(arenaRect, fortressPos, fortressBlockRadius)

	# Auto-attack runs in both Tactical and Manual modes so players can kite while shooting.
	var autoTarget: Node2D = targetingComponent.selectTarget(
		global_position,
		enemies,
		template.attackRange,
		0.0,
		template.canHitFlying,
		"nearest",
		false
	)
	if autoTarget != null and attackCooldown <= 0.0 and not statusEffects.isImmobilized():
		result = performAutoAttack(autoTarget, enemies, mods, battleRef, ultChargeMult)

	updateVisualState()
	return result

func performAutoAttack(target: Node2D, enemies: Array, mods: Dictionary, battleRef: Object, ultChargeMult: float) -> Dictionary:
	var targetPos: Vector2 = targetingComponent.getCandidatePosition(target)
	updateFacing(targetPos)

	var isFlurry: bool = (template.ultimateId == "arrowFlurry" and ultimateActiveTimer > 0.0)
	var atkSpeedBonus: float = statusEffects.getBuffBonus("attackSpeed") + statusEffects.getBuffBonus("aegisSpeed") + statusEffects.getBuffBonus("allySpeed")
	var rateMult: float = (arrowFlurrySpeedMult if isFlurry else 1.0) * (1.0 + atkSpeedBonus)
	attackCooldown = combatComponent.computeAttackInterval(template.attackRate, rateMult)
	attackAnimTimer = attackAnimDuration

	var dmgMult: float = getHeroDamageMult(mods)
	var shatterActive: bool = bool(mods.get("shatterFocusActive", false))
	var lifestealPct: float = template.lifestealPercent + statusEffects.getBuffBonus("aegisLifesteal")
	var killedAny: bool = false

	# Arrow Flurry fires piercing bolts (up to 3 targets) at 3.0x speed.
	if isFlurry:
		var rayMax: float = template.attackRange + 30.0
		if battleRef != null and battleRef.has_method("spawnProjectile"):
			battleRef.spawnProjectile({
				"startPos": global_position,
				"targetPos": targetPos,
				"target": target,
				"turretId": "archerTower",
				"damage": template.attackDamage,
				"damageMult": dmgMult,
				"speed": heroProjectileSpeed,
				"splashRadius": 0.0,
				"pierceCount": arrowFlurryPierceCount,
				"maxRange": rayMax,
				"canHitFlying": true,
				"shatterFocusActive": shatterActive,
				"ownerHero": self,
				"ultChargeMult": ultChargeMult,
				"lifestealPercent": lifestealPct
			})
			addUltimateCharge(ultPerAttack, ultChargeMult)
			return {"attacked": true, "target": target, "killed": false}

		var rayHits: Array = findLineTargets(global_position, facingDir, rayMax, projectileHitHalfWidth, enemies, true)
		var limit: int = mini(arrowFlurryPierceCount, rayHits.size())
		var totalDealt: float = 0.0
		for i in range(limit):
			var strike: Dictionary = applyHeroDamage(rayHits[i], template.attackDamage, dmgMult, shatterActive)
			totalDealt += float(strike["damage"])
			if bool(strike["killed"]):
				killedAny = true
				addUltimateCharge(ultPerKill, ultChargeMult)
		applyHeroLifesteal(totalDealt, lifestealPct)
		addUltimateCharge(ultPerAttack, ultChargeMult)
		return {"attacked": true, "target": target, "killed": killedAny}

	# Standard single-target Hero attack with lifesteal and Ultimate charge awards.
	var hit: Dictionary = applyHeroDamage(target, template.attackDamage, dmgMult, shatterActive)
	applyHeroLifesteal(float(hit["damage"]), lifestealPct)
	killedAny = bool(hit["killed"])
	addUltimateCharge(ultPerAttack + (ultPerKill if killedAny else 0.0), ultChargeMult)
	return {"attacked": true, "target": target, "killed": killedAny}

# --- Active Basic Skills (All 3 Heroes) ---

func tryCastBasicSkill(enemies: Array, mods: Dictionary = {}, battleRef: Object = null) -> Dictionary:
	ensureComponents()
	var skillId: String = template.activeSkillId if template != null else ""
	var failed: Dictionary = {"cast": false, "skillId": skillId, "hits": [], "spawned": null}

	if not isAlive() or template == null or skillCooldownRemaining > 0.0:
		return failed

	var dmgMult: float = getHeroDamageMult(mods)
	var shatterActive: bool = bool(mods.get("shatterFocusActive", false))
	var ultChargeMult: float = float(mods.get("heroUltChargeMult", 1.0))
	var lifestealPct: float = template.lifestealPercent + statusEffects.getBuffBonus("aegisLifesteal")

	# 1. Iron Knight: Sword Wave piercing arc (48px wide, 240px range, 1.6x dmg).
	if skillId == "swordWave":
		var waveDir: Vector2 = resolveSkillDirection(enemies, swordWaveRange, swordWaveHalfWidth, template.canHitFlying)
		facingDir = waveDir
		slashVfxDir = waveDir
		slashVfxTimer = 0.25
		attackAnimTimer = 0.25
		skillCooldownRemaining = template.activeSkillCooldown

		var targets: Array = findLineTargets(global_position, waveDir, swordWaveRange, swordWaveHalfWidth, enemies, template.canHitFlying)
		var hits: Array = []
		var totalDealt: float = 0.0
		for foe in targets:
			var strike: Dictionary = applyHeroDamage(foe, template.attackDamage * swordWaveDamageMult, dmgMult, shatterActive)
			totalDealt += float(strike["damage"])
			if bool(strike["killed"]):
				addUltimateCharge(ultPerKill, ultChargeMult)
			hits.append(strike)

		applyHeroLifesteal(totalDealt, lifestealPct)
		if hits.size() > 0:
			triggerHeroSkillCombo(battleRef)
		queue_redraw()
		return {"cast": true, "skillId": skillId, "hits": hits, "spawned": null}

	# 2. Ranger Archer: Multishot 5-arrow spread cone hitting ground and flying enemies.
	if skillId == "multishot":
		var baseDir: Vector2 = resolveSkillDirection(enemies, multishotRange, projectileHitHalfWidth, true)
		facingDir = baseDir
		attackAnimTimer = 0.25
		skillCooldownRemaining = template.activeSkillCooldown

		var hits: Array = []
		for angleDeg in multishotAnglesDeg:
			var arrowDir: Vector2 = baseDir.rotated(deg_to_rad(angleDeg)).normalized()
			if battleRef != null and battleRef.has_method("spawnProjectile"):
				battleRef.spawnProjectile({
					"startPos": global_position,
					"targetPos": global_position + arrowDir * multishotRange,
					"target": null,
					"turretId": "archerTower",
					"damage": template.attackDamage,
					"damageMult": dmgMult,
					"speed": heroProjectileSpeed,
					"splashRadius": 0.0,
					"pierceCount": 1,
					"useLineHit": true,
					"maxRange": multishotRange,
					"canHitFlying": true,
					"shatterFocusActive": shatterActive,
					"ownerHero": self,
					"ultChargeMult": ultChargeMult,
					"lifestealPercent": lifestealPct
				})
			else:
				var lineMatches: Array = findLineTargets(global_position, arrowDir, multishotRange, projectileHitHalfWidth, enemies, true)
				if not lineMatches.is_empty():
					var strike: Dictionary = applyHeroDamage(lineMatches[0], template.attackDamage, dmgMult, shatterActive)
					strike["angleDeg"] = angleDeg
					if bool(strike["killed"]):
						addUltimateCharge(ultPerKill, ultChargeMult)
					hits.append(strike)

		triggerHeroSkillCombo(battleRef)
		return {"cast": true, "skillId": skillId, "hits": hits, "spawned": null, "arrowsFired": multishotAnglesDeg.size()}

	# 3. Runic Summoner: Summon Arcane Imp (strict cap 3; preserves ready CD when capped).
	if skillId == "summonMinion":
		if getActiveMinionCount() >= maxSummonerImps:
			return failed

		skillCooldownRemaining = template.activeSkillCooldown
		attackAnimTimer = 0.25
		var impTemplate: troopTemplate = buildImpTemplate()
		var spawnOffset: Vector2 = Vector2(28.0, 0.0).rotated(float(activeMinions.size()) * 2.1)
		var minion: troopUnit = instantiateTroopUnit()
		minion.setup(impTemplate, global_position + spawnOffset, {}, true, "imp", -1.0)
		activeMinions.append(minion)
		if battleRef != null and battleRef.has_method("registerSummonUnit"):
			battleRef.registerSummonUnit(minion)
		triggerHeroSkillCombo(battleRef)
		return {"cast": true, "skillId": skillId, "hits": [], "spawned": minion}

	return failed

# --- Ultimate Abilities (All 3 Heroes) ---

func tryCastUltimate(_enemies: Array, _mods: Dictionary = {}, battleRef: Object = null) -> Dictionary:
	ensureComponents()
	var ultId: String = template.ultimateId if template != null else ""
	var failed: Dictionary = {"cast": false, "ultimateId": ultId, "spawned": null}

	if not isUltimateReady() or template == null:
		return failed

	ultimateCharge = 0.0
	ultimateActiveTimer = template.ultimateDuration

	# 1. Iron Knight: Aegis Overdrive (8.0s stat surge + lifesteal).
	if ultId == "aegisOverdrive":
		statusEffects.applyTimedBuff("aegisDamage", 0.45, template.ultimateDuration)
		statusEffects.applyTimedBuff("aegisSpeed", 0.35, template.ultimateDuration)
		statusEffects.applyTimedBuff("aegisArmor", 0.30, template.ultimateDuration)
		statusEffects.applyTimedBuff("aegisLifesteal", 0.25, template.ultimateDuration)
		updateStatusShader()
		queue_redraw()
		return {"cast": true, "ultimateId": ultId, "spawned": null}

	# 2. Ranger Archer: Arrow Flurry (3.5s 3.0x speed + piercing barrage).
	if ultId == "arrowFlurry":
		queue_redraw()
		return {"cast": true, "ultimateId": ultId, "spawned": null}

	# 3. Runic Summoner: Colossal Golem (cap 1; heals & resets 18.0s timer if already alive).
	if ultId == "colossalGolem":
		if hasActiveGolem():
			activeGolem.health.heal(activeGolem.health.maxHp)
			activeGolem.lifetimeRemaining = template.ultimateDuration
			return {"cast": true, "ultimateId": ultId, "spawned": activeGolem}

		var golemTemplate: troopTemplate = buildGolemTemplate()
		var golem: troopUnit = instantiateTroopUnit()
		golem.setup(golemTemplate, global_position + facingDir * 36.0, {}, true, "golem", template.ultimateDuration)
		activeGolem = golem
		if battleRef != null and battleRef.has_method("registerSummonUnit"):
			battleRef.registerSummonUnit(golem)
		return {"cast": true, "ultimateId": ultId, "spawned": golem}

	return failed

# --- Summon Template Builders ---

func instantiateTroopUnit() -> troopUnit:
	if ResourceLoader.exists(defaultTroopScenePath):
		var packed: PackedScene = load(defaultTroopScenePath)
		if packed != null:
			return packed.instantiate() as troopUnit
	return troopUnit.new()

func buildImpTemplate() -> troopTemplate:
	var item: troopTemplate = troopTemplate.new()
	item.id = "summonImp"
	item.displayName = "Arcane Imp"
	item.spriteSheetPath = summonImpSpritePath
	item.maxHp = 95.0
	item.armorPercent = 0.0
	item.moveSpeed = 125.0
	item.attackDamage = 16.0
	item.attackRate = 1.4
	item.attackRange = 135.0
	item.attackMode = "ranged"
	item.damageElement = "holy"
	item.canHitFlying = true
	item.collisionRadius = 12.0
	return item

func buildGolemTemplate() -> troopTemplate:
	var item: troopTemplate = troopTemplate.new()
	item.id = "summonGolem"
	item.displayName = "Colossal Golem"
	item.spriteSheetPath = summonGolemSpritePath
	item.maxHp = 520.0
	item.armorPercent = 0.35
	item.moveSpeed = 82.0
	item.attackDamage = 42.0
	item.attackRate = 0.75
	item.attackRange = 54.0
	item.attackMode = "melee"
	item.damageElement = "physical"
	item.canHitFlying = false
	item.aggroRadius = 120.0
	item.collisionRadius = 24.0
	return item

# --- Combat Math & Targeting Helpers ---

func getHeroDamageMult(mods: Dictionary = {}) -> float:
	var baseMult: float = float(mods.get("heroDamageMult", 1.0))
	var bonus: float = statusEffects.getBuffBonus("allyDamage") + statusEffects.getBuffBonus("allyEnrage") + statusEffects.getBuffBonus("aegisDamage")
	return maxf(0.0, baseMult * (1.0 + bonus))

# Callback invoked by pooled projectileUnit shots so Hero ranged/flurry hits grant lifesteal and kill charge.
func onProjectileHit(dealtDmg: float, killed: bool, ultChargeMult: float = 1.0, lifestealPct: float = 0.0) -> void:
	if not isAlive():
		return
	applyHeroLifesteal(dealtDmg, lifestealPct)
	if killed:
		addUltimateCharge(ultPerKill, ultChargeMult)

func applyHeroDamage(target: Node2D, baseDmg: float, dmgMult: float, shatterActive: bool) -> Dictionary:
	if target == null or not is_instance_valid(target) or not targetingComponent.isCandidateAlive(target):
		return {"target": target, "damage": 0.0, "killed": false}

	var targetStatus: statusEffectComponent = null
	if "statusEffects" in target and target.statusEffects != null and is_instance_valid(target.statusEffects):
		targetStatus = target.statusEffects
	var isChilledCrit: bool = shatterActive and targetStatus != null and targetStatus.isChilledOrFrozen()
	var isBossTarget: bool = bool(target.isBossUnit()) if target.has_method("isBossUnit") else (bool(target.isBoss) if "isBoss" in target else false)
	var rawDmg: float = combatComponent.computeDamage(baseDmg, dmgMult, isChilledCrit, isBossTarget, 1.0)

	var dealt: float = 0.0
	if target.has_method("applyIncomingDamage") and target.get_method_argument_count("applyIncomingDamage") >= 2:
		dealt = float(target.applyIncomingDamage(rawDmg, 0.0))
	elif target.has_method("applyIncomingDamage"):
		dealt = float(target.applyIncomingDamage(rawDmg))
	elif "health" in target and target.health != null and is_instance_valid(target.health):
		var armorBreak: float = targetStatus.getArmorBreak() if targetStatus != null else 0.0
		dealt = float(target.health.applyDamage(rawDmg, 0.0, 0.0, armorBreak))

	return {"target": target, "damage": dealt, "killed": not targetingComponent.isCandidateAlive(target)}

func applyHeroLifesteal(dealtDmg: float, lifestealPct: float) -> void:
	var healAmt: float = combatComponent.computeLifesteal(dealtDmg, lifestealPct)
	if healAmt > 0.0:
		health.heal(healAmt)

func resolveSkillDirection(enemies: Array, maxRange: float, halfWidth: float, canHitFlying: bool) -> Vector2:
	var defaultDir: Vector2 = facingDir.normalized() if facingDir.length_squared() > 0.001 else Vector2.RIGHT
	var forwardHits: Array = findLineTargets(global_position, defaultDir, maxRange, halfWidth, enemies, canHitFlying)
	if not forwardHits.is_empty():
		return defaultDir
	var nearest: Node2D = targetingComponent.selectTarget(global_position, enemies, maxRange, 0.0, canHitFlying, "nearest", false)
	if nearest != null:
		var offset: Vector2 = targetingComponent.getCandidatePosition(nearest) - global_position
		if offset.length_squared() > 0.001:
			return offset.normalized()
	return defaultDir

func findLineTargets(origin: Vector2, dir: Vector2, maxRange: float, halfWidth: float, enemies: Array, canHitFlying: bool) -> Array:
	var normDir: Vector2 = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	var matches: Array[Dictionary] = []
	for cand in enemies:
		if cand == null or not is_instance_valid(cand):
			continue
		if not targetingComponent.isCandidateAlive(cand):
			continue
		if not canHitFlying and targetingComponent.isCandidateFlying(cand):
			continue
		var rel: Vector2 = targetingComponent.getCandidatePosition(cand) - origin
		var forward: float = rel.dot(normDir)
		var perpDist: float = absf(rel.cross(normDir))
		if forward >= 0.0 and forward <= maxRange and perpDist <= halfWidth:
			matches.append({"node": cand, "forward": forward})

	matches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["forward"]) < float(b["forward"]))
	var ordered: Array = []
	for entry in matches:
		ordered.append(entry["node"])
	return ordered

func triggerHeroSkillCombo(battleRef: Object) -> void:
	if battleRef != null and battleRef.has_method("onHeroSkillHit"):
		battleRef.onHeroSkillHit()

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
	if slashVfxTimer > 0.0:
		slashVfxTimer = maxf(0.0, slashVfxTimer - delta)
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
	var isAegis: bool = template != null and template.ultimateId == "aegisOverdrive" and ultimateActiveTimer > 0.0
	var blessingVal: float = 1.0 if (health.isInvincible() or isAegis) else 0.0
	statusMaterial.set_shader_parameter("hitFlash", hitFlashAmount)
	statusMaterial.set_shader_parameter("freezeAmount", freezeVal)
	statusMaterial.set_shader_parameter("burnAmount", burnVal)
	statusMaterial.set_shader_parameter("blessingAmount", blessingVal)

func _draw() -> void:
	if not isAlive():
		return

	# Ground shadow beneath hero boots.
	draw_rect(Rect2(-11.0, 12.0, 22.0, 6.0), Color(0.05, 0.06, 0.10, 0.48))

	# Golden aura halo while an Ultimate is active.
	if ultimateActiveTimer > 0.0:
		draw_arc(Vector2(0.0, 10.0), 24.0, 0.0, TAU, 24, Color(1.0, 0.85, 0.30, 0.65), 2.5)

	# Sword Wave piercing energy slash arc.
	if slashVfxTimer > 0.0:
		var alpha: float = clampf(slashVfxTimer / 0.25, 0.0, 1.0)
		var endPt: Vector2 = slashVfxDir * swordWaveRange
		draw_line(Vector2.ZERO, endPt, Color(0.55, 0.90, 1.0, alpha * 0.72), 14.0)
		draw_line(Vector2.ZERO, endPt, Color(0.95, 1.0, 1.0, alpha), 4.0)

	# Compact Hero HP bar when injured.
	var hpRatio: float = health.getHpRatio()
	if hpRatio < 0.999:
		draw_rect(Rect2(-16.0, -34.0, 32.0, 5.0), Color(0.08, 0.08, 0.12, 0.85))
		draw_rect(Rect2(-15.0, -33.0, 30.0 * hpRatio, 3.0), Color(0.96, 0.78, 0.24, 1.0))
