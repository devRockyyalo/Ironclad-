class_name facilitySystem
extends Node

# Aggregates passive modifiers and runs periodic timers for all 5 slotted Fortress facilities:
# Barracks, Blacksmith Forge, Arcane Obelisk, Apothecary Shrine, and Hero Hall.

const minRateScale: float = 0.1

var activeFacilities: Dictionary = {}
var periodicTimers: Dictionary = {}
var cachedModifiers: Dictionary = {}

# --- Catalog Lookup ---

func getFacilityTemplate(facId: String) -> facilityTemplate:
	var mainLoop: MainLoop = Engine.get_main_loop()
	var catalog: Node = null
	if mainLoop is SceneTree:
		catalog = (mainLoop as SceneTree).root.get_node_or_null("gameCatalog")
	if catalog == null:
		catalog = get_node_or_null("/root/gameCatalog")
	if catalog == null:
		return null
	return catalog.getFacility(facId)

# --- Setup & Passive Modifiers ---

func setup(slottedIds: Array, facilityLevels: Dictionary) -> void:
	activeFacilities.clear()
	periodicTimers.clear()

	for rawId in slottedIds:
		var facId: String = str(rawId)
		if facId.is_empty() or activeFacilities.has(facId):
			continue
		var tpl: facilityTemplate = getFacilityTemplate(facId)
		if tpl == null:
			continue
		var lv: int = clampi(int(facilityLevels.get(facId, 1)), 1, tpl.maxLevel)
		activeFacilities[facId] = lv
		periodicTimers[facId] = 0.0

	cachedModifiers = computePassiveModifiers()

func computePassiveModifiers() -> Dictionary:
	var troopHpBonus: float = 0.0
	var troopDamageBonus: float = 0.0
	var turretDamageBonus: float = 0.0
	var turretFireRateBonus: float = 0.0
	var energyRegenBonus: float = 0.0
	var spellCooldownReduction: float = 0.0
	var heroUltChargeBonus: float = 0.0
	var heroRespawnReduction: float = 0.0
	var fortressHealPulse: float = 0.0
	var allyHealPulse: float = 0.0

	for facId in activeFacilities.keys():
		var tpl: facilityTemplate = getFacilityTemplate(str(facId))
		if tpl == null or tpl.levelModifiers.is_empty():
			continue
		var lvIdx: int = clampi(int(activeFacilities[facId]) - 1, 0, tpl.levelModifiers.size() - 1)
		var mod: Dictionary = tpl.levelModifiers[lvIdx]
		troopHpBonus += float(mod.get("troopHpBonus", 0.0))
		troopDamageBonus += float(mod.get("troopDamageBonus", 0.0))
		turretDamageBonus += float(mod.get("turretDamageBonus", 0.0))
		turretFireRateBonus += float(mod.get("turretFireRateBonus", 0.0))
		energyRegenBonus += float(mod.get("energyRegenBonus", 0.0))
		spellCooldownReduction += float(mod.get("spellCooldownReduction", 0.0))
		heroUltChargeBonus += float(mod.get("heroUltChargeBonus", 0.0))
		heroRespawnReduction += float(mod.get("heroRespawnReduction", 0.0))
		fortressHealPulse += float(mod.get("fortressHeal", 0.0))
		allyHealPulse += float(mod.get("allyHeal", 0.0))

	return {
		"troopHpMult": 1.0 + troopHpBonus,
		"troopDamageMult": 1.0 + troopDamageBonus,
		"turretDamageMult": 1.0 + turretDamageBonus,
		"turretFireRateMult": 1.0 + turretFireRateBonus,
		"energyRegenMult": 1.0 + energyRegenBonus,
		"spellCooldownMult": maxf(minRateScale, 1.0 - spellCooldownReduction),
		"heroUltChargeMult": 1.0 + heroUltChargeBonus,
		"heroRespawnMult": maxf(minRateScale, 1.0 - heroRespawnReduction),
		"fortressHealPulse": fortressHealPulse,
		"allyHealPulse": allyHealPulse
	}

func getPassiveModifiers() -> Dictionary:
	if cachedModifiers.is_empty():
		cachedModifiers = computePassiveModifiers()
	return cachedModifiers.duplicate()

# --- Periodic Facility Actions ---

func tick(delta: float, fortress: fortressCore, allies: Array, battleRef: Object = null) -> Dictionary:
	var result: Dictionary = {
		"spawnFreeWarrior": false,
		"fortressHealed": 0.0,
		"alliesHealedCount": 0
	}
	if delta <= 0.0:
		return result

	for facId in activeFacilities.keys():
		var idText: String = str(facId)
		var tpl: facilityTemplate = getFacilityTemplate(idText)
		if tpl == null or tpl.periodicActionId.is_empty() or tpl.periodicIntervalByLevel.is_empty():
			continue

		var lvIdx: int = clampi(int(activeFacilities[facId]) - 1, 0, tpl.periodicIntervalByLevel.size() - 1)
		var interval: float = maxf(0.1, float(tpl.periodicIntervalByLevel[lvIdx]))
		var elapsed: float = float(periodicTimers.get(idText, 0.0)) + delta

		if tpl.periodicActionId == "spawnWarrior":
			elapsed = handleBarracksTick(elapsed, interval, battleRef, result)
		elif tpl.periodicActionId == "healPulse":
			elapsed = handleShrineTick(elapsed, interval, fortress, allies, result)

		periodicTimers[idText] = elapsed

	return result

func handleBarracksTick(elapsed: float, interval: float, battleRef: Object, result: Dictionary) -> float:
	if elapsed < interval:
		return elapsed

	var canSpawn: bool = true
	if battleRef != null and battleRef.has_method("canSpawnPlayerTroop"):
		canSpawn = bool(battleRef.canSpawnPlayerTroop())

	# Defer cleanly at cap without firing or accumulating burst debt.
	if not canSpawn:
		return interval

	if battleRef != null and battleRef.has_method("spawnFacilityWarrior"):
		battleRef.spawnFacilityWarrior()
	result["spawnFreeWarrior"] = true
	return minf(elapsed - interval, interval * 0.5)

func handleShrineTick(elapsed: float, interval: float, fortress: fortressCore, allies: Array, result: Dictionary) -> float:
	if elapsed < interval:
		return elapsed

	var fortHeal: float = float(cachedModifiers.get("fortressHealPulse", 0.0))
	var allyHeal: float = float(cachedModifiers.get("allyHealPulse", 0.0))

	if fortress != null and is_instance_valid(fortress) and fortress.health != null and not fortress.health.isDead:
		result["fortressHealed"] = float(result["fortressHealed"]) + fortress.health.heal(fortHeal)
		var center: Vector2 = fortress.global_position
		var deployRad: float = fortress.getDeployRadius()

		for ally in allies:
			if ally == null or not is_instance_valid(ally):
				continue
			if not targetingComponent.isCandidateAlive(ally):
				continue
			if center.distance_to(targetingComponent.getCandidatePosition(ally)) > deployRad:
				continue
			if "health" in ally and ally.health != null and is_instance_valid(ally.health):
				var healedAmt: float = ally.health.heal(allyHeal)
				if healedAmt > 0.0:
					result["alliesHealedCount"] = int(result["alliesHealedCount"]) + 1

	return minf(elapsed - interval, interval * 0.5)
