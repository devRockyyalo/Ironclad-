class_name spellSystem
extends Node

# Manages all 8 Build 1 spells (4 drag-AoE and 4 instant-global buffs), cooldowns,
# telegraphed pending zones (Meteor 0.8s delay, Arrow Shower 3.0s rain), and spell combo hooks.

# --- Signals ---
signal spellCast(spellId: String, targetPos: Vector2)
signal spellEffectSpawned(effectDict: Dictionary)

# --- Constants ---
const minCooldownScale: float = 0.1
const arrowShowerTickInterval: float = 0.25
const frostBlastSlowPower: float = 0.45
const frostBlastSlowDuration: float = 3.5
const battleEnrageSpeedBonus: float = 0.30
const fortressDefenseFallbackThorns: float = 15.0
const blazingVolleysDuration: float = 6.0
const blessedSteelShieldAmount: float = 45.0

# --- State Properties ---
var equippedSpellIds: Array[String] = []
var cooldowns: Dictionary = {}
var pendingZones: Array[Dictionary] = []

# --- Setup & Queries ---

func setup(spellIds: Array[String]) -> void:
	equippedSpellIds.clear()
	equippedSpellIds.assign(spellIds)
	cooldowns.clear()
	pendingZones.clear()
	for spellId in equippedSpellIds:
		cooldowns[spellId] = 0.0

func getCatalog() -> Node:
	var mainLoop: MainLoop = Engine.get_main_loop()
	if mainLoop is SceneTree:
		return (mainLoop as SceneTree).root.get_node_or_null("gameCatalog")
	return get_node_or_null("/root/gameCatalog")

func getCooldownRemaining(spellId: String) -> float:
	return maxf(0.0, float(cooldowns.get(spellId, 0.0)))

func canCast(spellId: String) -> bool:
	if spellId.is_empty():
		return false
	var catalog: Node = getCatalog()
	if catalog == null or catalog.getSpell(spellId) == null:
		return false
	return getCooldownRemaining(spellId) <= 0.0001

func reduceAllCooldowns(seconds: float) -> void:
	if seconds <= 0.0:
		return
	for key in cooldowns.keys():
		var nextVal: float = maxf(0.0, float(cooldowns[key]) - seconds)
		cooldowns[key] = nextVal

# --- Spell Casting (All 8 Build 1 Spells) ---

func castSpell(spellId: String, targetPos: Vector2, battleRef: Object) -> bool:
	var catalog: Node = getCatalog()
	if catalog == null:
		return false
	var tpl: spellTemplate = catalog.getSpell(spellId)
	if tpl == null or not canCast(spellId):
		return false

	var mods: Dictionary = getBattleMods(battleRef)
	var spellDmgMult: float = maxf(0.0, float(mods.get("spellDamageMult", 1.0)))
	var cooldownMult: float = maxf(minCooldownScale, float(mods.get("spellCooldownMult", 1.0)))
	cooldowns[spellId] = maxf(0.1, tpl.cooldown * cooldownMult)

	# Execute specific spell effect by ID.
	match spellId:
		"frostBlast":
			castFrostBlast(tpl, targetPos, spellDmgMult, battleRef)
		"fireNova":
			castFireNova(tpl, targetPos, spellDmgMult, battleRef)
		"meteorSpell":
			enqueueMeteorZone(tpl, targetPos, spellDmgMult)
		"arrowShower":
			enqueueArrowShowerZone(tpl, targetPos, spellDmgMult)
		"fortressDefense":
			castFortressDefense(tpl, battleRef)
		"turretOverclock":
			castTurretOverclock(tpl, battleRef)
		"battleEnrage":
			castBattleEnrage(tpl, battleRef)
		"divineBlessing":
			castDivineBlessing(tpl, battleRef)
		_:
			return false

	# Combo hooks triggered on every spell cast.
	if hasBattleCombo(battleRef, "blazingVolleys") and battleRef != null and battleRef.has_method("activateBlazingVolleys"):
		battleRef.activateBlazingVolleys(blazingVolleysDuration)

	if tpl.targetMode == "instantGlobal" and hasBattleCombo(battleRef, "blessedSteel"):
		var troopsAndSummons: Array = getBattleTroopsAndSummons(battleRef)
		for unit in troopsAndSummons:
			if unit != null and is_instance_valid(unit) and "health" in unit and unit.health != null:
				unit.health.grantShield(blessedSteelShieldAmount)

	spellCast.emit(spellId, targetPos)
	return true

# --- Drag AoE Spell Implementations ---

func castFrostBlast(tpl: spellTemplate, targetPos: Vector2, spellDmgMult: float, battleRef: Object) -> void:
	var enemies: Array = getBattleEnemies(battleRef)
	var dmg: float = tpl.damage * spellDmgMult
	var hits: Array = targetingComponent.findTargetsInRadius(targetPos, enemies, tpl.radius, tpl.canHitFlying)
	for enemy in hits:
		applySpellDamage(enemy, dmg)
		if "statusEffects" in enemy and enemy.statusEffects != null and is_instance_valid(enemy.statusEffects):
			enemy.statusEffects.applyFreeze(tpl.statusDuration, isEnemyBoss(enemy))
			enemy.statusEffects.applySlow(frostBlastSlowPower, frostBlastSlowDuration)
	emitVisualEffect(battleRef, "frostBlast", targetPos, tpl.radius, Color(0.38, 0.85, 1.0, 0.85), 0.45)

func castFireNova(tpl: spellTemplate, targetPos: Vector2, spellDmgMult: float, battleRef: Object) -> void:
	var enemies: Array = getBattleEnemies(battleRef)
	var dmg: float = tpl.damage * spellDmgMult
	var burnDps: float = tpl.tickDamage * spellDmgMult
	var hits: Array = targetingComponent.findTargetsInRadius(targetPos, enemies, tpl.radius, tpl.canHitFlying)
	for enemy in hits:
		applySpellDamage(enemy, dmg)
		if "statusEffects" in enemy and enemy.statusEffects != null and is_instance_valid(enemy.statusEffects):
			enemy.statusEffects.applyBurn(burnDps, tpl.statusDuration)
	emitVisualEffect(battleRef, "fireNova", targetPos, tpl.radius, Color(1.0, 0.42, 0.14, 0.90), 0.45)

func enqueueMeteorZone(tpl: spellTemplate, targetPos: Vector2, spellDmgMult: float) -> void:
	var delaySec: float = maxf(0.05, tpl.telegraphDelay)
	var zone: Dictionary = {
		"kind": "meteor",
		"spellId": tpl.id,
		"pos": targetPos,
		"radius": tpl.radius,
		"delayRemaining": delaySec,
		"totalDelay": delaySec,
		"damage": tpl.damage * spellDmgMult,
		"stunDuration": tpl.statusDuration,
		"canHitFlying": tpl.canHitFlying
	}
	pendingZones.append(zone)
	spellEffectSpawned.emit(zone.duplicate())

func enqueueArrowShowerZone(tpl: spellTemplate, targetPos: Vector2, spellDmgMult: float) -> void:
	var durationSec: float = maxf(arrowShowerTickInterval, tpl.duration)
	var totalTicks: int = maxi(1, int(round(durationSec / arrowShowerTickInterval)))
	var zone: Dictionary = {
		"kind": "arrowShower",
		"spellId": tpl.id,
		"pos": targetPos,
		"radius": tpl.radius,
		"durationRemaining": durationSec,
		"totalDuration": durationSec,
		"tickInterval": arrowShowerTickInterval,
		"tickAccumulator": 0.0,
		"ticksFired": 0,
		"totalTicks": totalTicks,
		"dps": tpl.tickDamage * spellDmgMult,
		"canHitFlying": tpl.canHitFlying
	}
	pendingZones.append(zone)
	spellEffectSpawned.emit(zone.duplicate())

# --- Instant Global Buff Implementations ---

func castFortressDefense(tpl: spellTemplate, battleRef: Object) -> void:
	if battleRef == null or not ("fortress" in battleRef):
		return
	var fort: Node2D = battleRef.fortress
	if fort == null or not is_instance_valid(fort) or not ("statusEffects" in fort) or fort.statusEffects == null:
		return
	var thornsAmt: float = tpl.damage if tpl.damage > 0.0 else fortressDefenseFallbackThorns
	fort.statusEffects.applyTimedBuff("fortressArmor", tpl.buffAmount, tpl.duration)
	fort.statusEffects.applyTimedBuff("fortressThorns", thornsAmt, tpl.duration)
	emitVisualEffect(battleRef, "fortressDefense", fort.global_position, 140.0, Color(0.95, 0.82, 0.30, 0.85), 0.55)

func castTurretOverclock(tpl: spellTemplate, battleRef: Object) -> void:
	if battleRef == null or not ("fortress" in battleRef):
		return
	var fort: Node2D = battleRef.fortress
	if fort == null or not is_instance_valid(fort) or not ("mountedTurrets" in fort):
		return
	for turret in fort.mountedTurrets:
		if turret != null and is_instance_valid(turret) and "statusEffects" in turret and turret.statusEffects != null:
			turret.statusEffects.applyTimedBuff("turretSpeed", tpl.buffAmount, tpl.duration)
	emitVisualEffect(battleRef, "turretOverclock", fort.global_position, 165.0, Color(0.38, 0.90, 1.0, 0.80), 0.50)

func castBattleEnrage(tpl: spellTemplate, battleRef: Object) -> void:
	var targets: Array = []
	if battleRef != null and "hero" in battleRef and battleRef.hero != null and is_instance_valid(battleRef.hero):
		targets.append(battleRef.hero)
	for unit in getBattleTroopsAndSummons(battleRef):
		targets.append(unit)
	for ally in targets:
		if ally != null and is_instance_valid(ally) and targetingComponent.isCandidateAlive(ally):
			if "statusEffects" in ally and ally.statusEffects != null:
				ally.statusEffects.applyTimedBuff("allyEnrage", tpl.buffAmount, tpl.duration)
				ally.statusEffects.applyTimedBuff("allySpeed", battleEnrageSpeedBonus, tpl.duration)
	if battleRef != null and "fortress" in battleRef and battleRef.fortress != null:
		emitVisualEffect(battleRef, "battleEnrage", battleRef.fortress.global_position, 210.0, Color(1.0, 0.45, 0.25, 0.78), 0.50)

func castDivineBlessing(tpl: spellTemplate, battleRef: Object) -> void:
	var troopsAndSummons: Array = getBattleTroopsAndSummons(battleRef)
	for unit in troopsAndSummons:
		if unit != null and is_instance_valid(unit) and "health" in unit and unit.health != null:
			unit.health.setInvincible(tpl.duration)
	if battleRef != null and "fortress" in battleRef and battleRef.fortress != null:
		emitVisualEffect(battleRef, "divineBlessing", battleRef.fortress.global_position, 220.0, Color(1.0, 0.94, 0.55, 0.82), 0.60)

# --- Per-Tick Cooldown & Zone Advancement ---

func tick(delta: float, battleRef: Object) -> void:
	if delta <= 0.0:
		return

	# Advance all active spell cooldown timers.
	for spellId in cooldowns.keys():
		var rem: float = float(cooldowns[spellId])
		if rem > 0.0:
			cooldowns[spellId] = maxf(0.0, rem - delta)

	# Advance pending Meteor telegraphs and Arrow Shower rain zones.
	var survivingZones: Array[Dictionary] = []
	for zone in pendingZones:
		var kind: String = str(zone.get("kind", ""))
		if kind == "meteor":
			zone["delayRemaining"] = maxf(0.0, float(zone["delayRemaining"]) - delta)
			if float(zone["delayRemaining"]) <= 0.0001:
				detonateMeteorZone(zone, battleRef)
			else:
				survivingZones.append(zone)
		elif kind == "arrowShower":
			tickArrowShowerZone(zone, delta, battleRef)
			if int(zone["ticksFired"]) < int(zone["totalTicks"]) and float(zone["durationRemaining"]) > 0.0001:
				survivingZones.append(zone)
	pendingZones = survivingZones

func detonateMeteorZone(zone: Dictionary, battleRef: Object) -> void:
	var pos: Vector2 = zone["pos"]
	var rad: float = float(zone["radius"])
	var dmg: float = float(zone["damage"])
	var stunSec: float = float(zone["stunDuration"])
	var canHitFlying: bool = bool(zone.get("canHitFlying", false))
	var enemies: Array = getBattleEnemies(battleRef)

	var hits: Array = targetingComponent.findTargetsInRadius(pos, enemies, rad, canHitFlying)
	for enemy in hits:
		applySpellDamage(enemy, dmg)
		if "statusEffects" in enemy and enemy.statusEffects != null and is_instance_valid(enemy.statusEffects):
			enemy.statusEffects.applyStun(stunSec, isEnemyBoss(enemy))

	emitVisualEffect(battleRef, "meteorImpact", pos, rad, Color(1.0, 0.34, 0.10, 0.95), 0.55)

func tickArrowShowerZone(zone: Dictionary, delta: float, battleRef: Object) -> void:
	var pos: Vector2 = zone["pos"]
	var rad: float = float(zone["radius"])
	var interval: float = float(zone["tickInterval"])
	var tickDmg: float = float(zone["dps"]) * interval
	var canHitFlying: bool = bool(zone.get("canHitFlying", true))
	var totalTicks: int = int(zone["totalTicks"])

	zone["durationRemaining"] = maxf(0.0, float(zone["durationRemaining"]) - delta)
	zone["tickAccumulator"] = float(zone["tickAccumulator"]) + delta

	var enemies: Array = getBattleEnemies(battleRef)
	while int(zone["ticksFired"]) < totalTicks and float(zone["tickAccumulator"]) >= interval - 0.0001:
		var hits: Array = targetingComponent.findTargetsInRadius(pos, enemies, rad, canHitFlying)
		for enemy in hits:
			applySpellDamage(enemy, tickDmg)
		zone["tickAccumulator"] = float(zone["tickAccumulator"]) - interval
		zone["ticksFired"] = int(zone["ticksFired"]) + 1

# --- Safe Battle Adapter Helpers ---

func applySpellDamage(enemy: Node2D, dmg: float) -> void:
	if enemy == null or not is_instance_valid(enemy) or dmg <= 0.0:
		return
	if enemy.has_method("applyIncomingDamage"):
		enemy.applyIncomingDamage(dmg)
	elif "health" in enemy and enemy.health != null and is_instance_valid(enemy.health):
		enemy.health.applyDamage(dmg)

func isEnemyBoss(enemy: Node2D) -> bool:
	if enemy.has_method("isBossUnit"):
		return bool(enemy.isBossUnit())
	if "isBoss" in enemy:
		return bool(enemy.isBoss)
	return false

func getBattleMods(battleRef: Object) -> Dictionary:
	if battleRef != null and battleRef.has_method("getCombinedMods"):
		return battleRef.getCombinedMods()
	return {}

func hasBattleCombo(battleRef: Object, synergyId: String) -> bool:
	if battleRef != null and battleRef.has_method("hasCombo"):
		return bool(battleRef.hasCombo(synergyId))
	return false

func getBattleEnemies(battleRef: Object) -> Array:
	if battleRef != null and "enemies" in battleRef:
		return battleRef.enemies
	return []

func getBattleTroopsAndSummons(battleRef: Object) -> Array:
	var list: Array = []
	if battleRef == null:
		return list
	if battleRef.has_method("getAllActiveTroopsAndSummons"):
		return battleRef.getAllActiveTroopsAndSummons()
	if "playerTroops" in battleRef:
		for unit in battleRef.playerTroops:
			if targetingComponent.isCandidateAlive(unit):
				list.append(unit)
	if "summons" in battleRef:
		for unit in battleRef.summons:
			if targetingComponent.isCandidateAlive(unit):
				list.append(unit)
	return list

func emitVisualEffect(battleRef: Object, effectKind: String, pos: Vector2, radius: float, color: Color, duration: float) -> void:
	var info: Dictionary = {
		"kind": effectKind,
		"pos": pos,
		"radius": radius,
		"color": color,
		"duration": duration
	}
	if battleRef != null and battleRef.has_method("spawnVfxRing"):
		battleRef.spawnVfxRing(pos, radius, color, duration)
	spellEffectSpawned.emit(info)
