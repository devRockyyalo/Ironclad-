class_name battleManager
extends Node2D

# Central playable siege orchestrator for Ironclad Build 1.
# Owns world layers, Fortress/Hero/Troops/Summons/Enemies/Barricades, pooled projectiles,
# XP gems, VFX rings, Energy economy, all 6 Combo hooks, wave victory/defeat, and Gold payouts.

# --- Signals ---
signal hudStateChanged(snapshot: Dictionary)
signal levelUpRequested(choices: Array)
signal battleEnded(result: Dictionary)
signal waveAnnounced(waveNum: int, totalWaves: int, isBossWave: bool)
signal floatingTextSpawned(pos: Vector2, text: String, color: Color)

# --- Scene & Bound Constants ---
const fortressScenePath: String = "res://scenes/entities/fortressCore.tscn"
const heroScenePath: String = "res://scenes/entities/heroUnit.tscn"
const troopScenePath: String = "res://scenes/entities/troopUnit.tscn"
const enemyScenePath: String = "res://scenes/entities/enemyUnit.tscn"
const barricadeScenePath: String = "res://scenes/entities/barricadeUnit.tscn"
const projectileScenePath: String = "res://scenes/entities/projectileUnit.tscn"

const defaultArenaRect: Rect2 = Rect2(0.0, 0.0, 1600.0, 900.0)
const reinforcementBounds: Rect2 = Rect2(16.0, 16.0, 1568.0, 868.0)
const initialProjectilePoolSize: int = 48
const startingEnergy: float = 65.0
const xpGemPopDelay: float = 0.35
const xpGemBaseSpeed: float = 420.0
const xpGemAccel: float = 520.0
const xpGemCollectRadius: float = 28.0
const vanguardHealAmount: float = 45.0
const vanguardShockwaveRadius: float = 95.0
const vanguardShockwaveDamage: float = 40.0
const siegeThornsEnergyGain: float = 12.0
const siegeThornsInternalCd: float = 2.0
const overchargedCooldownCut: float = 1.0

# --- Core Run State ---
var battleState: String = "idle"
var speedScale: float = 1.0
var energy: float = startingEnergy
var maxEnergy: float = 100.0
var baseEnergyRegen: float = 7.5
var kills: int = 0
var killGoldCollected: int = 0
var blazingVolleyTimer: float = 0.0
var siegeThornsCooldown: float = 0.0
var levelData: levelTemplate = null
var activeSaveRef: Object = null
var pendingUpgradeChoices: Array[upgradeCardTemplate] = []
var externalManualInput: Vector2 = Vector2.ZERO

# --- World Entities & Collections ---
var activeMap: arenaMapBase = null
var fortress: fortressCore = null
var hero: heroUnit = null
var playerTroops: Array[troopUnit] = []
var summons: Array[troopUnit] = []
var enemies: Array[enemyUnit] = []
var barricades: Array[barricadeUnit] = []
var projectilePool: Array[projectileUnit] = []
var enemyProjectiles: Array[Dictionary] = []
var xpGems: Array[Dictionary] = []
var vfxRings: Array[Dictionary] = []

# --- Sub-Systems ---
var facilitySys: facilitySystem = null
var waveSys: waveSpawner = null
var spellSys: spellSystem = null
var upgradeSys: upgradeSystem = null

# --- Organized Layer Nodes ---
var mapLayer: Node2D = null
var barricadeLayer: Node2D = null
var fortressLayer: Node2D = null
var unitLayer: Node2D = null
var enemyLayer: Node2D = null
var projectileLayer: Node2D = null
var fxLayer: Node2D = null
var layersReady: bool = false

# --- Lifecycle ---

func _ready() -> void:
	ensureInfrastructure()

func _process(delta: float) -> void:
	if battleState == "playing":
		tickBattle(delta, externalManualInput)

func ensureInfrastructure() -> void:
	if not layersReady:
		mapLayer = ensureLayer("mapLayer", 0)
		barricadeLayer = ensureLayer("barricadeLayer", 1)
		fortressLayer = ensureLayer("fortressLayer", 2)
		unitLayer = ensureLayer("unitLayer", 3)
		enemyLayer = ensureLayer("enemyLayer", 4)
		projectileLayer = ensureLayer("projectileLayer", 5)
		fxLayer = ensureLayer("fxLayer", 6)
		if not fxLayer.draw.is_connected(Callable(self, "drawFxOverlay")):
			fxLayer.draw.connect(Callable(self, "drawFxOverlay"))
		layersReady = true

	if facilitySys == null or not is_instance_valid(facilitySys):
		facilitySys = facilitySystem.new()
		facilitySys.name = "facilitySys"
		add_child(facilitySys)
	if waveSys == null or not is_instance_valid(waveSys):
		waveSys = waveSpawner.new()
		waveSys.name = "waveSys"
		add_child(waveSys)
	if spellSys == null or not is_instance_valid(spellSys):
		spellSys = spellSystem.new()
		spellSys.name = "spellSys"
		add_child(spellSys)
	if upgradeSys == null or not is_instance_valid(upgradeSys):
		upgradeSys = upgradeSystem.new()
		upgradeSys.name = "upgradeSys"
		add_child(upgradeSys)

func ensureLayer(layerName: String, zIdx: int) -> Node2D:
	var existing: Node = get_node_or_null(layerName)
	if existing is Node2D:
		existing.z_index = zIdx
		return existing
	var layer: Node2D = Node2D.new()
	layer.name = layerName
	layer.z_index = zIdx
	add_child(layer)
	return layer

# --- Battle Startup & Reset ---

func startBattle(levelId: String, saveRef: Object = null, mapOverride: arenaMapBase = null) -> void:
	ensureInfrastructure()
	clearBattleWorld()

	var catalog: Node = getCatalog()
	levelData = catalog.getLevel(levelId) if catalog != null else null
	activeSaveRef = resolveSaveRef(saveRef)

	# 1. Load arena map or attach test override.
	activeMap = instantiateBattleMap(mapOverride)
	mapLayer.add_child(activeMap)
	var arenaBounds: Rect2 = activeMap.arenaRect if activeMap != null else defaultArenaRect
	var fortPos: Vector2 = activeMap.fortressSpawnPos if activeMap != null else Vector2(800.0, 395.0)

	# 2. Spawn frontier barricades on map markers.
	if activeMap != null:
		for barPos in activeMap.getBarricadeSpawnPositions():
			var bar: barricadeUnit = instantiateBarricade()
			bar.position = barPos
			barricadeLayer.add_child(bar)
			bar.resetBarricade()
			barricades.append(bar)

	# 3. Build central Fortress from save state and hook Siege Thorns damage signal.
	fortress = instantiateFortress()
	fortress.position = fortPos
	fortressLayer.add_child(fortress)
	var tierVal: int = int(readSaveField("fortressTier", 1))
	var wallReinf: int = int(readSaveField("wallReinforceLevel", 0))
	var wallSpikes: int = int(readSaveField("wallSpikesLevel", 0))
	var facSlots: Array = readSaveField("slottedFacilities", ["barracksFacility"])
	var facLevels: Dictionary = readSaveField("facilityLevels", {"barracksFacility": 1})
	var padIds: Array = readSaveField("turretPads", ["archerTower", "cannonTower", "archerTower", "cannonTower"])
	fortress.configureFromState(tierVal, wallReinf, wallSpikes, facSlots, padIds)
	if fortress.health != null and not fortress.health.damaged.is_connected(Callable(self, "onFortressDamaged")):
		fortress.health.damaged.connect(Callable(self, "onFortressDamaged"))

	# 4. Spawn equipped Hero south of Fortress inside walkable deploy ring.
	var heroId: String = str(readSaveField("equippedHero", "knightHero"))
	var heroTpl: heroTemplate = catalog.getHero(heroId) if catalog != null else null
	if heroTpl == null and catalog != null:
		heroTpl = catalog.getHero("knightHero")
	hero = instantiateHero()
	unitLayer.add_child(hero)
	var heroStart: Vector2 = clampDeployPoint(fortPos + Vector2(0.0, 105.0))
	hero.setup(heroTpl, heroStart)
	hero.setManualMode(bool(readSaveField("defaultManualHero", false)))

	# 5. Pre-allocate pooled projectiles.
	preallocateProjectilePool(initialProjectilePoolSize)

	# 6. Configure all sub-systems and reset run economy.
	var equippedSpellsArr: Array[String] = []
	var rawSpells: Array = readSaveField("equippedSpells", ["fireNova", "fortressDefense"])
	for sId in rawSpells:
		equippedSpellsArr.append(str(sId))

	facilitySys.setup(facSlots, facLevels)
	spellSys.setup(equippedSpellsArr)
	upgradeSys.setup()
	waveSys.setup(levelData, arenaBounds)

	energy = startingEnergy
	maxEnergy = 100.0
	speedScale = 1.0
	kills = 0
	killGoldCollected = 0
	blazingVolleyTimer = 0.0
	siegeThornsCooldown = 0.0
	pendingUpgradeChoices.clear()
	externalManualInput = Vector2.ZERO
	battleState = "playing"

	if levelData != null and not levelData.waves.is_empty():
		waveAnnounced.emit(1, levelData.waves.size(), not levelData.waves[0].bossId.is_empty())
	hudStateChanged.emit(getHudSnapshot())

func clearBattleWorld() -> void:
	if fortress != null and is_instance_valid(fortress) and fortress.health != null:
		var sigCall: Callable = Callable(self, "onFortressDamaged")
		if fortress.health.damaged.is_connected(sigCall):
			fortress.health.damaged.disconnect(sigCall)

	for proj in projectilePool:
		if proj != null and is_instance_valid(proj):
			proj.deactivate()

	for layer in [mapLayer, barricadeLayer, fortressLayer, unitLayer, enemyLayer, projectileLayer]:
		clearNodeChildren(layer)

	activeMap = null
	fortress = null
	hero = null
	playerTroops.clear()
	summons.clear()
	enemies.clear()
	barricades.clear()
	projectilePool.clear()
	enemyProjectiles.clear()
	xpGems.clear()
	vfxRings.clear()

func clearNodeChildren(container: Node) -> void:
	if container == null or not is_instance_valid(container):
		return
	var kids: Array[Node] = container.get_children()
	for child in kids:
		container.remove_child(child)
		if is_inside_tree():
			child.queue_free()
		else:
			child.free()

# --- Main Fixed-Order Simulation Tick ---

func tickBattle(rawDelta: float, manualMoveInput := Vector2.ZERO) -> void:
	if battleState != "playing":
		return
	var dt: float = maxf(0.0, rawDelta) * speedScale
	if dt <= 0.0:
		return

	# 1. Tick run timers, Energy regen, and Fortress.
	blazingVolleyTimer = maxf(0.0, blazingVolleyTimer - dt)
	siegeThornsCooldown = maxf(0.0, siegeThornsCooldown - dt)
	var mods: Dictionary = getCombinedMods()
	energy = minf(maxEnergy, energy + baseEnergyRegen * float(mods.get("energyRegenMult", 1.0)) * dt)

	if fortress != null and is_instance_valid(fortress):
		fortress.tickFortress(dt)

	# 2. Aura Refresh Order (Task 5 contract): clear all frame auras BEFORE applying emitters.
	var allAllies: Array = getAllActiveAllies()
	var mountedTurrets: Array = fortress.mountedTurrets if (fortress != null and is_instance_valid(fortress)) else []
	clearAllFrameAuras(mountedTurrets, allAllies)
	for turret in mountedTurrets:
		if turret != null and is_instance_valid(turret):
			turret.applyAura(mountedTurrets, allAllies)

	# 3. Tick facilities, waves, and active spells/pending zones.
	facilitySys.tick(dt, fortress, allAllies, self)
	if waveSys != null:
		var waveInfo: Dictionary = waveSys.tick(dt, countAliveEnemies(), Callable(self, "spawnWaveEnemy"))
		if bool(waveInfo.get("waveChanged", false)):
			var wNum: int = int(waveInfo.get("waveNumber", 1))
			var wTotal: int = int(waveInfo.get("totalWaves", 1))
			var isBoss: bool = false
			if levelData != null and wNum >= 1 and wNum <= levelData.waves.size():
				isBoss = not levelData.waves[wNum - 1].bossId.is_empty()
			waveAnnounced.emit(wNum, wTotal, isBoss)
	spellSys.tick(dt, self)

	# Rebuild ally list so any Barracks Warrior spawned this tick acts immediately.
	allAllies = getAllActiveAllies()

	# 4. Tick turrets, Hero, Troops, Summons, and Enemies.
	var fortPos: Vector2 = fortress.global_position if fortress != null else Vector2(800.0, 395.0)
	var heroBlockRad: float = (fortress.fortressCollisionRadius + 8.0) if fortress != null else 76.0
	var arenaBounds: Rect2 = activeMap.arenaRect if activeMap != null else defaultArenaRect

	for turret in mountedTurrets:
		if turret != null and is_instance_valid(turret):
			turret.tickTurret(dt, enemies, mods, self)

	if hero != null and is_instance_valid(hero):
		hero.tickHero(dt, manualMoveInput, enemies, mods, self, fortPos, heroBlockRad, arenaBounds)

	for troop in playerTroops:
		if troop != null and is_instance_valid(troop) and troop.isAlive():
			troop.tickTroop(dt, enemies, allAllies, mods, self)

	for summon in summons:
		if summon != null and is_instance_valid(summon) and summon.isAlive():
			summon.tickTroop(dt, enemies, allAllies, mods, self)

	for enemy in enemies:
		if enemy != null and is_instance_valid(enemy) and enemy.isAlive():
			enemy.tickEnemy(dt, fortress, allAllies, barricades, self)

	# 5. Tick pooled player projectiles and lightweight ranged enemy projectiles.
	for proj in projectilePool:
		if proj != null and is_instance_valid(proj) and proj.isActive:
			proj.tickProjectile(dt, enemies, mods, self)
	tickEnemyProjectiles(dt)

	# 6. Collect dead enemy rewards and prune dead/expired units.
	collectRewardsAndPruneUnits()

	# 7. Evaluate defeat before ticking XP gems so level-up never fires on a defeat tick.
	if fortress != null and fortress.health != null and fortress.health.isDead:
		finalizeBattle(false)
		return

	# 8. Tick auto-magnetizing XP gems and VFX rings, then evaluate wave victory.
	tickXpGems(dt, fortPos)
	tickVfxRings(dt)
	if fxLayer != null and is_instance_valid(fxLayer):
		fxLayer.queue_redraw()

	if battleState == "playing" and waveSys != null and waveSys.isAllWavesCleared(countAliveEnemies()):
		finalizeBattle(true)
		return

	hudStateChanged.emit(getHudSnapshot())

func clearAllFrameAuras(mountedTurrets: Array, allAllies: Array) -> void:
	for turret in mountedTurrets:
		if turret != null and is_instance_valid(turret) and "statusEffects" in turret and turret.statusEffects != null:
			turret.statusEffects.clearFrameAuras()
	for ally in allAllies:
		if ally != null and is_instance_valid(ally) and "statusEffects" in ally and ally.statusEffects != null:
			ally.statusEffects.clearFrameAuras()

# --- Player Commands & Public API ---

func deployTroop(troopId: String, worldPos: Vector2) -> bool:
	if battleState != "playing":
		return false
	var catalog: Node = getCatalog()
	var tpl: troopTemplate = catalog.getTroop(troopId) if catalog != null else null
	if tpl == null:
		return false
	if energy < float(tpl.energyCost) or not canSpawnPlayerTroop():
		return false

	var baseSpot: Vector2 = clampDeployPoint(worldPos)
	var mods: Dictionary = getCombinedMods()
	var spawnCount: int = maxi(1, tpl.squadCount)
	var spawnedAny: bool = false

	energy -= float(tpl.energyCost)
	for i in range(spawnCount):
		if not canSpawnPlayerTroop():
			break
		var offset: Vector2 = Vector2.ZERO
		if spawnCount > 1:
			var angle: float = float(i) * TAU / float(spawnCount)
			offset = Vector2(cos(angle) * 16.0, sin(angle) * 10.0)
		var unitSpot: Vector2 = clampDeployPoint(baseSpot + offset)
		var unit: troopUnit = instantiateTroop()
		unitLayer.add_child(unit)
		unit.setup(tpl, unitSpot, mods, false, "", -1.0)
		playerTroops.append(unit)
		spawnedAny = true

	if not spawnedAny:
		energy = minf(maxEnergy, energy + float(tpl.energyCost))
		return false

	# Combo #3: vanguardRally heals Hero +45 HP and blasts 95px shockwave for 40 dmg.
	if hasCombo("vanguardRally") and hero != null and is_instance_valid(hero) and hero.isAlive():
		hero.health.heal(vanguardHealAmount)
		var shocked: Array = targetingComponent.findTargetsInRadius(hero.global_position, enemies, vanguardShockwaveRadius, true)
		for foe in shocked:
			if foe != null and is_instance_valid(foe):
				foe.applyIncomingDamage(vanguardShockwaveDamage)
		spawnVfxRing(hero.global_position, vanguardShockwaveRadius, Color(0.98, 0.80, 0.30, 0.90), 0.45)

	hudStateChanged.emit(getHudSnapshot())
	return true

func castSpellAt(spellId: String, worldPos: Vector2) -> bool:
	if battleState != "playing":
		return false
	var castOk: bool = spellSys.castSpell(spellId, worldPos, self)
	if castOk:
		hudStateChanged.emit(getHudSnapshot())
	return castOk

func commandHeroRally(worldPos: Vector2) -> void:
	if battleState != "playing" or hero == null or not is_instance_valid(hero):
		return
	hero.setManualMode(false)
	var arenaBounds: Rect2 = activeMap.arenaRect if activeMap != null else defaultArenaRect
	var safeRect: Rect2 = arenaBounds.grow(-24.0)
	var clampedPos: Vector2 = Vector2(
		clampf(worldPos.x, safeRect.position.x, safeRect.end.x),
		clampf(worldPos.y, safeRect.position.y, safeRect.end.y)
	)
	if fortress != null and is_instance_valid(fortress):
		var fortPos: Vector2 = fortress.global_position
		var minRallyDist: float = fortress.fortressCollisionRadius + 8.0
		var offset: Vector2 = clampedPos - fortPos
		if offset.length() < minRallyDist:
			var pushDir: Vector2 = offset.normalized() if offset.length_squared() > 0.001 else Vector2.DOWN
			clampedPos = fortPos + pushDir * minRallyDist
			clampedPos.x = clampf(clampedPos.x, safeRect.position.x, safeRect.end.x)
			clampedPos.y = clampf(clampedPos.y, safeRect.position.y, safeRect.end.y)
		if activeMap != null and not activeMap.isPointWalkable(clampedPos):
			clampedPos = activeMap.clampToWalkableDeployZone(clampedPos, fortPos, maxf(fortress.getDeployRadius(), clampedPos.distance_to(fortPos)), minRallyDist)
	hero.setRallyPoint(clampedPos)
	hudStateChanged.emit(getHudSnapshot())

func setHeroManualMode(enabled: bool) -> void:
	if hero != null and is_instance_valid(hero):
		hero.setManualMode(enabled)
	hudStateChanged.emit(getHudSnapshot())

func setManualMoveInput(moveVec: Vector2) -> void:
	externalManualInput = moveVec

func triggerHeroBasicSkill() -> bool:
	if battleState != "playing" or hero == null or not is_instance_valid(hero):
		return false
	var res: Dictionary = hero.tryCastBasicSkill(enemies, getCombinedMods(), self)
	var ok: bool = bool(res.get("cast", false))
	if ok:
		hudStateChanged.emit(getHudSnapshot())
	return ok

func triggerHeroUltimate() -> bool:
	if battleState != "playing" or hero == null or not is_instance_valid(hero):
		return false
	var res: Dictionary = hero.tryCastUltimate(enemies, getCombinedMods(), self)
	var ok: bool = bool(res.get("cast", false))
	if ok:
		hudStateChanged.emit(getHudSnapshot())
	return ok

func chooseUpgrade(card: upgradeCardTemplate) -> void:
	if card != null:
		upgradeSys.applyUpgrade(card, self)
	pendingUpgradeChoices.clear()
	if battleState == "levelup":
		battleState = "playing"
	hudStateChanged.emit(getHudSnapshot())

func toggleSpeedScale() -> float:
	speedScale = 2.0 if speedScale < 1.5 else 1.0
	hudStateChanged.emit(getHudSnapshot())
	return speedScale

func setPaused(paused: bool) -> void:
	if paused and battleState == "playing":
		battleState = "paused"
	elif not paused and battleState == "paused":
		battleState = "playing"
	hudStateChanged.emit(getHudSnapshot())

# --- Cross-Task Callbacks (Tasks 5, 6, 7 & Spells) ---

func spawnProjectile(cfg: Dictionary) -> projectileUnit:
	var selected: projectileUnit = null
	for proj in projectilePool:
		if proj != null and is_instance_valid(proj) and not proj.isActive:
			selected = proj
			break
	if selected == null:
		selected = instantiateProjectile()
		projectileLayer.add_child(selected)
		projectilePool.append(selected)
	selected.activate(cfg)
	return selected

func spawnEnemyProjectile(cfg: Dictionary) -> void:
	var startPos: Vector2 = cfg.get("startPos", Vector2.ZERO)
	var targetPos: Vector2 = cfg.get("targetPos", startPos)
	enemyProjectiles.append({
		"pos": startPos,
		"targetPos": targetPos,
		"target": cfg.get("target", null),
		"targetKind": str(cfg.get("targetKind", "fortress")),
		"damage": float(cfg.get("damage", 10.0)),
		"speed": maxf(80.0, float(cfg.get("speed", 360.0))),
		"isMelee": false,
		"attacker": cfg.get("attacker", null),
		"enemyId": str(cfg.get("enemyId", ""))
	})

func spawnReinforcementEnemy(enemyId: String, worldPos: Vector2) -> void:
	var clampedPos: Vector2 = Vector2(
		clampf(worldPos.x, reinforcementBounds.position.x, reinforcementBounds.end.x),
		clampf(worldPos.y, reinforcementBounds.position.y, reinforcementBounds.end.y)
	)
	var waveScale: float = 1.0
	if waveSys != null:
		waveScale = 1.0 + float(waveSys.currentWaveIndex) * waveSpawner.scaleStepPerWave
	spawnWaveEnemy(enemyId, clampedPos, waveScale, false)

func spawnWaveEnemy(enemyId: String, worldPos: Vector2, waveScale: float, _isBoss: bool) -> void:
	var catalog: Node = getCatalog()
	var tpl: enemyTemplate = catalog.getEnemy(enemyId) if catalog != null else null
	if tpl == null:
		return
	var enemy: enemyUnit = instantiateEnemy()
	enemyLayer.add_child(enemy)
	enemy.setup(tpl, waveScale, worldPos)
	enemies.append(enemy)

func registerSummonUnit(unit: troopUnit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	if unit.get_parent() == null:
		unitLayer.add_child(unit)
	elif unit.get_parent() != unitLayer:
		unit.get_parent().remove_child(unit)
		unitLayer.add_child(unit)
	if not summons.has(unit):
		summons.append(unit)

func onHeroSkillHit() -> void:
	if hasCombo("overchargedSummons") and spellSys != null:
		spellSys.reduceAllCooldowns(overchargedCooldownCut)

func canSpawnPlayerTroop() -> bool:
	return troopUnit.canDeployMorePlayerTroops(playerTroops, troopUnit.maxActivePlayerTroops)

func spawnFacilityWarrior() -> void:
	if not canSpawnPlayerTroop():
		return
	var catalog: Node = getCatalog()
	var tpl: troopTemplate = catalog.getTroop("warriorTroop") if catalog != null else null
	if tpl == null:
		return
	var fortPos: Vector2 = fortress.global_position if fortress != null else Vector2(800.0, 395.0)
	var spawnSpot: Vector2 = clampDeployPoint(fortPos + Vector2(0.0, 128.0))
	var unit: troopUnit = instantiateTroop()
	unitLayer.add_child(unit)
	unit.setup(tpl, spawnSpot, getCombinedMods(), false, "", -1.0)
	playerTroops.append(unit)

func activateBlazingVolleys(durationSec: float) -> void:
	blazingVolleyTimer = maxf(blazingVolleyTimer, durationSec)

func onFortressDamaged(amount: float, _remainingHp: float) -> void:
	if amount <= 0.0:
		return
	if hasCombo("siegeThorns") and siegeThornsCooldown <= 0.0:
		energy = minf(maxEnergy, energy + siegeThornsEnergyGain)
		siegeThornsCooldown = siegeThornsInternalCd

func spawnVfxRing(pos: Vector2, radius: float, color: Color, duration: float = 0.45) -> void:
	vfxRings.append({
		"pos": pos,
		"radius": maxf(8.0, radius),
		"color": color,
		"age": 0.0,
		"duration": maxf(0.1, duration)
	})

# --- Enemy Projectiles, Rewards, XP Gems & VFX Ticks ---

func tickEnemyProjectiles(dt: float) -> void:
	var activeShots: Array[Dictionary] = []
	for shot in enemyProjectiles:
		# Validate Variant references before typing so freed troops/enemies never crash mid-flight.
		var rawTarget: Variant = shot.get("target", null)
		var targetNode: Node2D = rawTarget as Node2D if (rawTarget != null and is_instance_valid(rawTarget) and rawTarget is Node2D) else null
		var targetPos: Vector2 = shot["targetPos"]
		if targetNode != null and targetingComponent.isCandidateAlive(targetNode):
			targetPos = targetingComponent.getCandidatePosition(targetNode)
			shot["targetPos"] = targetPos

		var curPos: Vector2 = shot["pos"]
		var offset: Vector2 = targetPos - curPos
		var dist: float = offset.length()
		var step: float = float(shot["speed"]) * dt

		if dist <= step or dist <= 8.0:
			var rawAttacker: Variant = shot.get("attacker", null)
			var attackerNode: Node2D = rawAttacker as Node2D if (rawAttacker != null and is_instance_valid(rawAttacker) and rawAttacker is Node2D) else null
			applyEnemyProjectileHit(targetNode, str(shot["targetKind"]), float(shot["damage"]), attackerNode)
		else:
			shot["pos"] = curPos + offset.normalized() * step
			activeShots.append(shot)
	enemyProjectiles = activeShots

func applyEnemyProjectileHit(targetNode: Node2D, targetKind: String, dmg: float, attacker: Node2D) -> void:
	if targetNode == null or not is_instance_valid(targetNode):
		return
	if not targetingComponent.isCandidateAlive(targetNode):
		return
	if targetKind == "fortress" and targetNode.has_method("applyHit"):
		# Ranged enemy projectiles are strictly non-melee so Wall Spikes thorns do not reflect.
		targetNode.applyHit(dmg, attacker, false)
	elif targetNode.has_method("applyIncomingDamage"):
		targetNode.applyIncomingDamage(dmg)
	elif "health" in targetNode and targetNode.health != null:
		targetNode.health.applyDamage(dmg)

func collectRewardsAndPruneUnits() -> void:
	var aliveEnemies: Array[enemyUnit] = []
	for enemy in enemies:
		if enemy == null or not is_instance_valid(enemy):
			continue
		if enemy.isAlive():
			aliveEnemies.append(enemy)
			continue
		if not enemy.rewardClaimed:
			enemy.rewardClaimed = true
			kills += 1
			if enemy.template != null:
				energy = minf(maxEnergy, energy + enemy.template.energyDrop)
				killGoldCollected += enemy.template.goldDrop
				xpGems.append({
					"pos": enemy.global_position,
					"startPos": enemy.global_position,
					"xp": enemy.template.xpDrop,
					"age": 0.0,
					"popDelay": xpGemPopDelay,
					"speed": xpGemBaseSpeed
				})
				floatingTextSpawned.emit(enemy.global_position + Vector2(0.0, -24.0), "+%dg" % enemy.template.goldDrop, Color(1.0, 0.86, 0.30, 1.0))
		removeAndFreeNode(enemy)
	enemies = aliveEnemies

	var aliveTroops: Array[troopUnit] = []
	for troop in playerTroops:
		if troop != null and is_instance_valid(troop) and troop.isAlive():
			aliveTroops.append(troop)
		elif troop != null and is_instance_valid(troop):
			removeAndFreeNode(troop)
	playerTroops = aliveTroops

	var aliveSummons: Array[troopUnit] = []
	for summon in summons:
		if summon != null and is_instance_valid(summon) and summon.isAlive():
			aliveSummons.append(summon)
		elif summon != null and is_instance_valid(summon):
			removeAndFreeNode(summon)
	summons = aliveSummons

func tickXpGems(dt: float, fortPos: Vector2) -> void:
	var remainingGems: Array[Dictionary] = []
	for gem in xpGems:
		# Leave queued gems untouched once a collected gem pauses gameplay for level-up.
		if battleState != "playing":
			remainingGems.append(gem)
			continue
		gem["age"] = float(gem["age"]) + dt
		var ageVal: float = float(gem["age"])
		var popDelay: float = float(gem["popDelay"])
		if ageVal < popDelay:
			var t: float = ageVal / maxf(0.05, popDelay)
			var startPt: Vector2 = gem["startPos"]
			gem["pos"] = startPt + Vector2(0.0, -sin(t * PI) * 18.0)
			remainingGems.append(gem)
			continue

		var speedVal: float = minf(780.0, float(gem["speed"]) + xpGemAccel * dt)
		gem["speed"] = speedVal
		var curPos: Vector2 = gem["pos"]
		var offset: Vector2 = fortPos - curPos
		var dist: float = offset.length()
		var step: float = speedVal * dt

		if dist <= xpGemCollectRadius or step >= dist:
			awardXp(float(gem["xp"]))
		else:
			gem["pos"] = curPos + offset.normalized() * step
			remainingGems.append(gem)
	xpGems = remainingGems

func awardXp(amount: float) -> void:
	if upgradeSys.addXp(amount):
		var choices: Array[upgradeCardTemplate] = upgradeSys.rollThreeChoices()
		if not choices.is_empty():
			pendingUpgradeChoices = choices
			battleState = "levelup"
			levelUpRequested.emit(choices)

func tickVfxRings(dt: float) -> void:
	var activeRings: Array[Dictionary] = []
	for ring in vfxRings:
		ring["age"] = float(ring["age"]) + dt
		if float(ring["age"]) < float(ring["duration"]):
			activeRings.append(ring)
	vfxRings = activeRings

# --- End-of-Run Settlement & Gold Payout ---

func getWaveProgressRatio() -> float:
	if waveSys == null or levelData == null or levelData.waves.is_empty():
		return 0.0
	if waveSys.allWavesSpawned:
		return 1.0
	var totalWaves: float = float(levelData.waves.size())
	var idx: int = clampi(waveSys.currentWaveIndex, 0, levelData.waves.size() - 1)
	var wave: waveConfigTemplate = levelData.waves[idx]
	var totalSpawns: float = maxf(1.0, float(wave.spawnCount) + (0.0 if wave.bossId.is_empty() else 1.0))
	var spawned: float = float(waveSys.spawnedInWave) + (1.0 if waveSys.bossSpawnedInWave else 0.0)
	return clampf((float(idx) + clampf(spawned / totalSpawns, 0.0, 1.0)) / totalWaves, 0.0, 1.0)

func computeEndGoldPayout(won: bool, alreadyCleared: bool) -> int:
	if levelData == null:
		return killGoldCollected
	if won:
		return killGoldCollected + (levelData.replayGold if alreadyCleared else levelData.firstClearGold)
	var partialWaveGold: int = int(round(float(levelData.replayGold) * 0.25 * getWaveProgressRatio()))
	return killGoldCollected + partialWaveGold

func finalizeBattle(won: bool) -> void:
	if battleState == "victory" or battleState == "defeat":
		return
	var lvlId: String = levelData.id if levelData != null else ""
	var clearedList: Array = readSaveField("clearedLevels", [])
	var alreadyCleared: bool = not lvlId.is_empty() and clearedList.has(lvlId)
	var isTutorialLevel: bool = levelData != null and levelData.isTutorial
	var tutorialAlreadyDone: bool = bool(readSaveField("tutorialCompleted", false))
	# Avoid double-paying tutorial Gold when tutorialOverlay already granted 80 starter Gold.
	var useReplayGold: bool = alreadyCleared or (isTutorialLevel and tutorialAlreadyDone)
	var totalGold: int = computeEndGoldPayout(won, useReplayGold)

	if activeSaveRef != null:
		if totalGold > 0 and activeSaveRef.has_method("addGold"):
			activeSaveRef.addGold(totalGold)
		if won and not lvlId.is_empty() and activeSaveRef.has_method("markLevelCleared"):
			activeSaveRef.markLevelCleared(lvlId)
		if won and isTutorialLevel and not tutorialAlreadyDone and activeSaveRef.has_method("markTutorialDone"):
			activeSaveRef.markTutorialDone()

	battleState = "victory" if won else "defeat"
	var result: Dictionary = {
		"won": won,
		"levelId": lvlId,
		"alreadyCleared": alreadyCleared,
		"killGold": killGoldCollected,
		"completionGold": totalGold - killGoldCollected,
		"totalGoldEarned": totalGold,
		"kills": kills,
		"level": upgradeSys.level,
		"wavesCleared": (levelData.waves.size() if (won and levelData != null) else waveSys.currentWaveIndex),
		"totalWaves": levelData.waves.size() if levelData != null else 0,
		"fortressHpRatio": fortress.getHpRatio() if fortress != null else 0.0,
		"waveProgressRatio": getWaveProgressRatio()
	}
	battleEnded.emit(result)
	hudStateChanged.emit(getHudSnapshot())

# --- Modifier Merge & HUD Snapshot ---

func hasCombo(synergyId: String) -> bool:
	return upgradeSys != null and upgradeSys.hasCombo(synergyId)

func getCombinedMods() -> Dictionary:
	var facMods: Dictionary = facilitySys.getPassiveModifiers() if facilitySys != null else {}
	var upgMods: Dictionary = upgradeSys.getMods() if upgradeSys != null else {}
	return {
		"turretFireRateMult": float(facMods.get("turretFireRateMult", 1.0)) * float(upgMods.get("turretFireRateMult", 1.0)),
		"turretDamageMult": float(facMods.get("turretDamageMult", 1.0)) * float(upgMods.get("turretDamageMult", 1.0)),
		"troopHpMult": float(facMods.get("troopHpMult", 1.0)) * float(upgMods.get("troopHpMult", 1.0)),
		"troopDamageMult": float(facMods.get("troopDamageMult", 1.0)) * float(upgMods.get("troopDamageMult", 1.0)),
		"heroDamageMult": float(upgMods.get("heroDamageMult", 1.0)),
		"heroSpeedMult": float(upgMods.get("heroSpeedMult", 1.0)),
		"spellDamageMult": float(upgMods.get("spellDamageMult", 1.0)),
		"spellCooldownMult": maxf(0.1, float(facMods.get("spellCooldownMult", 1.0)) * float(upgMods.get("spellCooldownMult", 1.0))),
		"energyRegenMult": float(facMods.get("energyRegenMult", 1.0)) * float(upgMods.get("energyRegenMult", 1.0)),
		"heroUltChargeMult": float(facMods.get("heroUltChargeMult", 1.0)) * float(upgMods.get("heroUltChargeMult", 1.0)),
		"heroRespawnMult": float(facMods.get("heroRespawnMult", 1.0)),
		"blazingVolleyActive": blazingVolleyTimer > 0.0,
		"shatterFocusActive": hasCombo("shatterFocus")
	}

func getHudSnapshot() -> Dictionary:
	var totalWaves: int = levelData.waves.size() if levelData != null else 0
	var curWaveNum: int = clampi(waveSys.currentWaveIndex + 1, 1, maxi(1, totalWaves)) if waveSys != null else 1
	var isBossWave: bool = false
	if levelData != null and curWaveNum >= 1 and curWaveNum <= totalWaves:
		isBossWave = not levelData.waves[curWaveNum - 1].bossId.is_empty()

	var spellCds: Dictionary = {}
	if spellSys != null:
		for sId in spellSys.equippedSpellIds:
			spellCds[sId] = spellSys.getCooldownRemaining(sId)

	var activeBoss: enemyUnit = findActiveBoss()
	var mods: Dictionary = getCombinedMods()

	return {
		"battleState": battleState,
		"speedScale": speedScale,
		"levelId": levelData.id if levelData != null else "",
		"levelName": levelData.displayName if levelData != null else "",
		"waveNumber": curWaveNum if totalWaves > 0 else 0,
		"totalWaves": totalWaves,
		"waveProgressRatio": getWaveProgressRatio(),
		"isBossWave": isBossWave,
		"fortressHp": fortress.health.currentHp if (fortress != null and fortress.health != null) else 0.0,
		"fortressMaxHp": fortress.getMaxHp() if fortress != null else 0.0,
		"fortressHpRatio": fortress.getHpRatio() if fortress != null else 0.0,
		"fortressTier": fortress.tierLevel if fortress != null else 1,
		"energy": energy,
		"maxEnergy": maxEnergy,
		"energyRegenRate": baseEnergyRegen * float(mods.get("energyRegenMult", 1.0)),
		"xp": upgradeSys.currentXp if upgradeSys != null else 0.0,
		"xpNeeded": upgradeSys.xpNeeded if upgradeSys != null else 65.0,
		"xpRatio": upgradeSys.getXpRatio() if upgradeSys != null else 0.0,
		"level": upgradeSys.level if upgradeSys != null else 1,
		"kills": kills,
		"killGoldCollected": killGoldCollected,
		"aliveEnemies": countAliveEnemies(),
		"aliveTroops": troopUnit.countActivePlayerTroops(playerTroops),
		"maxTroops": troopUnit.maxActivePlayerTroops,
		"aliveSummons": summons.size(),
		"heroId": hero.template.id if (hero != null and hero.template != null) else "",
		"heroHp": hero.health.currentHp if (hero != null and hero.health != null) else 0.0,
		"heroMaxHp": hero.getMaxHp() if hero != null else 0.0,
		"heroHpRatio": hero.getHpRatio() if hero != null else 0.0,
		"heroAlive": hero.isAlive() if hero != null else false,
		"heroRespawnTimer": hero.respawnTimer if hero != null else 0.0,
		"heroManualMode": hero.manualMode if hero != null else false,
		"heroSkillCooldown": hero.skillCooldownRemaining if hero != null else 0.0,
		"heroSkillMaxCooldown": hero.template.activeSkillCooldown if (hero != null and hero.template != null) else 1.0,
		"heroUltRatio": hero.getUltimateRatio() if hero != null else 0.0,
		"heroUltReady": hero.isUltimateReady() if hero != null else false,
		"heroUltActiveTimer": hero.ultimateActiveTimer if hero != null else 0.0,
		"equippedTroops": readSaveField("equippedTroops", ["warriorTroop", "archerTroop", "spearmanTroop"]),
		"equippedSpells": spellSys.equippedSpellIds.duplicate() if spellSys != null else [],
		"spellCooldowns": spellCds,
		"ownedCombos": upgradeSys.getOwnedComboList() if upgradeSys != null else [],
		"cardStacks": upgradeSys.cardStacks.duplicate() if upgradeSys != null else {},
		"blazingVolleyTimer": blazingVolleyTimer,
		"siegeThornsCooldown": siegeThornsCooldown,
		"hasActiveBoss": activeBoss != null,
		"bossName": activeBoss.template.displayName if (activeBoss != null and activeBoss.template != null) else "",
		"bossHpRatio": activeBoss.getHpRatio() if activeBoss != null else 0.0,
		"pendingUpgradeCount": pendingUpgradeChoices.size()
	}

# --- Query & Helper Methods ---

func getAllActiveTroopsAndSummons() -> Array:
	var list: Array = []
	for troop in playerTroops:
		if troop != null and is_instance_valid(troop) and troop.isAlive():
			list.append(troop)
	for summon in summons:
		if summon != null and is_instance_valid(summon) and summon.isAlive():
			list.append(summon)
	return list

func getAllActiveAllies() -> Array:
	var list: Array = []
	if hero != null and is_instance_valid(hero) and hero.isAlive():
		list.append(hero)
	for unit in getAllActiveTroopsAndSummons():
		list.append(unit)
	return list

func countAliveEnemies() -> int:
	var count: int = 0
	for enemy in enemies:
		if enemy != null and is_instance_valid(enemy) and enemy.isAlive():
			count += 1
	return count

func findActiveBoss() -> enemyUnit:
	for enemy in enemies:
		if enemy != null and is_instance_valid(enemy) and enemy.isAlive() and enemy.isBossUnit():
			return enemy
	return null

func clampDeployPoint(worldPos: Vector2) -> Vector2:
	var fortPos: Vector2 = fortress.global_position if fortress != null else Vector2(800.0, 395.0)
	var deployRad: float = fortress.getDeployRadius() if fortress != null else 205.0
	if activeMap != null:
		return activeMap.clampToWalkableDeployZone(worldPos, fortPos, deployRad)
	var offset: Vector2 = worldPos - fortPos
	var dist: float = offset.length()
	var dir: Vector2 = offset / dist if dist > 0.001 else Vector2.DOWN
	return fortPos + dir * clampf(dist, 82.0, deployRad)

func removeAndFreeNode(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	if is_inside_tree():
		node.queue_free()
	else:
		node.free()

func getCatalog() -> Node:
	var mainLoop: MainLoop = Engine.get_main_loop()
	if mainLoop is SceneTree:
		return (mainLoop as SceneTree).root.get_node_or_null("gameCatalog")
	return get_node_or_null("/root/gameCatalog")

func resolveSaveRef(saveRef: Object) -> Object:
	if saveRef != null:
		return saveRef
	var mainLoop: MainLoop = Engine.get_main_loop()
	if mainLoop is SceneTree:
		var node: Node = (mainLoop as SceneTree).root.get_node_or_null("saveManager")
		if node != null:
			return node
	return get_node_or_null("/root/saveManager")

func readSaveField(fieldName: String, fallback: Variant) -> Variant:
	if activeSaveRef != null and fieldName in activeSaveRef:
		return activeSaveRef.get(fieldName)
	return fallback

# --- Scene Instantiation Helpers ---

func preallocateProjectilePool(poolCount: int) -> void:
	for i in range(poolCount):
		var proj: projectileUnit = instantiateProjectile()
		proj.deactivate()
		projectileLayer.add_child(proj)
		projectilePool.append(proj)

func instantiateBattleMap(mapOverride: arenaMapBase) -> arenaMapBase:
	if mapOverride != null:
		if mapOverride.get_parent() != null:
			mapOverride.get_parent().remove_child(mapOverride)
		return mapOverride
	if levelData != null and not levelData.mapScenePath.is_empty() and ResourceLoader.exists(levelData.mapScenePath):
		var packed: PackedScene = load(levelData.mapScenePath)
		if packed != null:
			var inst: arenaMapBase = packed.instantiate() as arenaMapBase
			if inst != null:
				return inst
	return arenaMapBase.new()

func instantiateFortress() -> fortressCore:
	if ResourceLoader.exists(fortressScenePath):
		var packed: PackedScene = load(fortressScenePath)
		if packed != null:
			return packed.instantiate() as fortressCore
	return fortressCore.new()

func instantiateHero() -> heroUnit:
	if ResourceLoader.exists(heroScenePath):
		var packed: PackedScene = load(heroScenePath)
		if packed != null:
			return packed.instantiate() as heroUnit
	return heroUnit.new()

func instantiateTroop() -> troopUnit:
	if ResourceLoader.exists(troopScenePath):
		var packed: PackedScene = load(troopScenePath)
		if packed != null:
			return packed.instantiate() as troopUnit
	return troopUnit.new()

func instantiateEnemy() -> enemyUnit:
	if ResourceLoader.exists(enemyScenePath):
		var packed: PackedScene = load(enemyScenePath)
		if packed != null:
			return packed.instantiate() as enemyUnit
	return enemyUnit.new()

func instantiateBarricade() -> barricadeUnit:
	if ResourceLoader.exists(barricadeScenePath):
		var packed: PackedScene = load(barricadeScenePath)
		if packed != null:
			return packed.instantiate() as barricadeUnit
	return barricadeUnit.new()

func instantiateProjectile() -> projectileUnit:
	if ResourceLoader.exists(projectileScenePath):
		var packed: PackedScene = load(projectileScenePath)
		if packed != null:
			return packed.instantiate() as projectileUnit
	return projectileUnit.new()

# --- Lightweight FX Overlay Rendering (Zones, Enemy Bolts, XP Gems, Rings) ---

func drawFxOverlay() -> void:
	if fxLayer == null or not is_instance_valid(fxLayer):
		return

	# 1. Spell pending zones (Meteor telegraph circles & Arrow Shower rain streaks).
	if spellSys != null:
		for zone in spellSys.pendingZones:
			var kind: String = str(zone.get("kind", ""))
			var pos: Vector2 = zone["pos"]
			var rad: float = float(zone["radius"])
			if kind == "meteor":
				var prog: float = 1.0 - clampf(float(zone["delayRemaining"]) / maxf(0.05, float(zone["totalDelay"])), 0.0, 1.0)
				fxLayer.draw_circle(pos, rad * prog, Color(1.0, 0.25, 0.08, 0.28))
				fxLayer.draw_arc(pos, rad, 0.0, TAU, 36, Color(1.0, 0.36, 0.12, 0.90), 3.0)
			elif kind == "arrowShower":
				fxLayer.draw_circle(pos, rad, Color(0.95, 0.88, 0.55, 0.14))
				fxLayer.draw_arc(pos, rad, 0.0, TAU, 36, Color(0.96, 0.88, 0.52, 0.72), 2.0)
				for i in range(6):
					var phase: float = fmod(float(zone["durationRemaining"]) * 4.0 + float(i) * 0.37, 1.0)
					var sx: float = pos.x + cos(float(i) * 1.9) * rad * 0.65
					var sy: float = pos.y + sin(float(i) * 2.3) * rad * 0.45 - (1.0 - phase) * 56.0
					fxLayer.draw_line(Vector2(sx, sy), Vector2(sx - 4.0, sy + 14.0), Color(0.96, 0.94, 0.82, 0.85), 2.0)

	# 2. Enemy ranged projectiles (hex bolts & harpy darts).
	for shot in enemyProjectiles:
		var spos: Vector2 = shot["pos"]
		var isHarpy: bool = str(shot.get("enemyId", "")) == "harpyScout"
		var outerCol: Color = Color(0.88, 0.78, 0.96, 1.0) if isHarpy else Color(0.88, 0.22, 0.95, 1.0)
		fxLayer.draw_rect(Rect2(spos.x - 4.0, spos.y - 4.0, 8.0, 8.0), outerCol)
		fxLayer.draw_rect(Rect2(spos.x - 2.0, spos.y - 2.0, 4.0, 4.0), Color(1.0, 0.94, 1.0, 1.0))

	# 3. Auto-magnetizing XP gems.
	for gem in xpGems:
		var gpos: Vector2 = gem["pos"]
		fxLayer.draw_rect(Rect2(gpos.x - 4.0, gpos.y - 4.0, 8.0, 8.0), Color(0.24, 0.86, 1.0, 0.95))
		fxLayer.draw_rect(Rect2(gpos.x - 2.0, gpos.y - 2.0, 4.0, 4.0), Color(0.88, 0.98, 1.0, 1.0))

	# 4. Expanding spell & combo VFX rings.
	for ring in vfxRings:
		var progress: float = clampf(float(ring["age"]) / maxf(0.05, float(ring["duration"])), 0.0, 1.0)
		var baseCol: Color = ring["color"]
		var alpha: float = baseCol.a * (1.0 - progress)
		var drawCol: Color = Color(baseCol.r, baseCol.g, baseCol.b, alpha)
		var curRad: float = float(ring["radius"]) * (0.35 + 0.65 * progress)
		fxLayer.draw_arc(ring["pos"], curRad, 0.0, TAU, 32, drawCol, 4.0 * (1.0 - progress * 0.5))
