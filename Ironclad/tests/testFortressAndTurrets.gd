extends RefCounted

# Unit test suite for Task 5: Central Fortress Core, Facility System, All 8 Turrets, and Pooled Projectiles.

const fortressScenePath: String = "res://scenes/entities/fortressCore.tscn"
const fortressScriptPath: String = "res://scripts/entities/fortressCore.gd"
const facilityScriptPath: String = "res://scripts/systems/facilitySystem.gd"
const turretScenePath: String = "res://scenes/entities/turretUnit.tscn"
const turretScriptPath: String = "res://scripts/entities/turretUnit.gd"
const projectileScenePath: String = "res://scenes/entities/projectileUnit.tscn"
const projectileScriptPath: String = "res://scripts/entities/projectileUnit.gd"

# Lightweight duck-typed combatant stand-in with health and status effects.
class mockCombatant extends Node2D:
	var health: healthComponent = null
	var statusEffects: statusEffectComponent = null
	var isFlying: bool = false
	var isBoss: bool = false

	func _init() -> void:
		health = healthComponent.new()
		statusEffects = statusEffectComponent.new()
		add_child(health)
		add_child(statusEffects)

	func setupStats(pos: Vector2, maxHp: float, armor: float = 0.0, flying: bool = false, boss: bool = false) -> void:
		position = pos
		health.setup(maxHp, armor)
		statusEffects.resetAll()
		isFlying = flying
		isBoss = boss

	func isAlive() -> bool:
		return not health.isDead

	func isFlyingUnit() -> bool:
		return isFlying

	func isBossUnit() -> bool:
		return isBoss

	func getHpRatio() -> float:
		return health.getHpRatio()

	func getMaxHp() -> float:
		return health.maxHp

# Lightweight mock battle controller for facility spawn cap and projectile pooling hooks.
class mockBattle extends RefCounted:
	var allowTroopSpawn: bool = true
	var warriorSpawnCount: int = 0
	var spawnedProjectiles: Array = []

	func canSpawnPlayerTroop() -> bool:
		return allowTroopSpawn

	func spawnFacilityWarrior() -> void:
		warriorSpawnCount += 1

	func spawnProjectile(cfg: Dictionary) -> void:
		spawnedProjectiles.append(cfg)

func runSuite(runner: SceneTree) -> void:
	runner.runTestCase("testFortressTierScalingAndWalls", func(): testFortressTierScalingAndWalls(runner))
	runner.runTestCase("testAllFiveFacilities", func(): testAllFiveFacilities(runner))
	runner.runTestCase("testAllEightTurretMechanics", func(): testAllEightTurretMechanics(runner))
	runner.runTestCase("testProjectilePoolAndBlazingVolleys", func(): testProjectilePoolAndBlazingVolleys(runner))

# --- Helpers ---

func loadRequiredScript(runner: SceneTree, path: String) -> Script:
	if not ResourceLoader.exists(path):
		runner.assertTrue(false, "script must exist: " + path)
		return null
	var scriptObj: Script = load(path)
	if scriptObj == null:
		runner.assertTrue(false, "script failed to load: " + path)
	return scriptObj

func loadRequiredScene(runner: SceneTree, path: String) -> PackedScene:
	if not ResourceLoader.exists(path):
		runner.assertTrue(false, "scene must exist: " + path)
		return null
	var sceneObj: PackedScene = load(path)
	if sceneObj == null:
		runner.assertTrue(false, "scene failed to load: " + path)
	return sceneObj

func makeEnemy(pos: Vector2, maxHp: float = 200.0, armor: float = 0.0, flying: bool = false, boss: bool = false) -> mockCombatant:
	var unit: mockCombatant = mockCombatant.new()
	unit.setupStats(pos, maxHp, armor, flying, boss)
	return unit

func getCatalogNode(runner: SceneTree) -> Node:
	return runner.root.get_node_or_null("gameCatalog")

# --- Test Cases ---

func testFortressTierScalingAndWalls(runner: SceneTree) -> void:
	var fortressScene: PackedScene = loadRequiredScene(runner, fortressScenePath)
	var turretScene: PackedScene = loadRequiredScene(runner, turretScenePath)
	if fortressScene == null or turretScene == null:
		return

	var fort: Node2D = fortressScene.instantiate()
	var attackerMelee: mockCombatant = makeEnemy(Vector2(68, 0), 100.0, 0.0)
	var attackerRanged: mockCombatant = makeEnemy(Vector2(200, 0), 100.0, 0.0)

	# Tier 1 baseline: 500 HP, 0.0 armor, 4 pads, 1 facility slot, 205 deployRadius.
	fort.configureFromState(1, 0, 0, ["barracksFacility", "forgeFacility"], ["archerTower", "cannonTower", "archerTower", "cannonTower", "frostSpire"], turretScene)
	runner.assertApprox(fort.health.maxHp, 500.0, 0.001, "Tier 1 maxHp is 500")
	runner.assertApprox(fort.health.baseArmor, 0.0, 0.001, "Tier 1 baseArmor is 0.0")
	runner.assertEq(fort.getTurretPadPositions().size(), 4, "Tier 1 has 4 turret pads")
	runner.assertEq(fort.mountedTurrets.size(), 4, "Tier 1 mounts at most 4 turrets")
	runner.assertEq(fort.slottedFacilityIds.size(), 1, "Tier 1 caps facility slots to 1")
	runner.assertApprox(fort.getDeployRadius(), 205.0, 0.001, "Tier 1 deployRadius is 205")
	runner.assertApprox(fort.fortressCollisionRadius, 68.0, 0.001, "collision radius defaults to 68")
	runner.assertEq(fort.getFacilitySlotPositions().size(), 3, "fortress exposes 3 courtyard facility positions")

	# Tier 2 scaling: 800 HP, 0.12 armor, 6 pads, 2 facility slots, 225 deployRadius.
	fort.configureFromState(2, 0, 0, ["barracksFacility", "forgeFacility", "obeliskFacility"], ["archerTower", "cannonTower"], turretScene)
	runner.assertApprox(fort.health.maxHp, 800.0, 0.001, "Tier 2 maxHp is 800")
	runner.assertApprox(fort.health.baseArmor, 0.12, 0.001, "Tier 2 baseArmor is 0.12")
	runner.assertEq(fort.getTurretPadPositions().size(), 6, "Tier 2 has 6 turret pads")
	runner.assertEq(fort.slottedFacilityIds.size(), 2, "Tier 2 caps facility slots to 2")
	runner.assertApprox(fort.getDeployRadius(), 225.0, 0.001, "Tier 2 deployRadius is 225")

	# Tier 3 scaling: 1200 HP, 0.25 armor, 8 pads, 3 facility slots, 245 deployRadius.
	fort.configureFromState(3, 0, 0, ["barracksFacility", "forgeFacility", "obeliskFacility"], ["archerTower"], turretScene)
	runner.assertApprox(fort.health.maxHp, 1200.0, 0.001, "Tier 3 maxHp is 1200")
	runner.assertApprox(fort.health.baseArmor, 0.25, 0.001, "Tier 3 baseArmor is 0.25")
	runner.assertEq(fort.getTurretPadPositions().size(), 8, "Tier 3 has 8 turret pads")
	runner.assertEq(fort.slottedFacilityIds.size(), 3, "Tier 3 allows 3 facility slots")
	runner.assertApprox(fort.getDeployRadius(), 245.0, 0.001, "Tier 3 deployRadius is 245")

	# Wall Reinforce Lv 2 (+200 HP, +10% armor) & Wall Spikes Lv 2 (16 thorns).
	fort.configureFromState(1, 2, 2, ["barracksFacility"], ["archerTower"], turretScene)
	runner.assertApprox(fort.health.maxHp, 700.0, 0.001, "wallReinforce Lv 2 adds +200 maxHp")
	runner.assertApprox(fort.health.baseArmor, 0.10, 0.001, "wallReinforce Lv 2 adds +0.10 armor")
	runner.assertApprox(fort.getThornsDamage(), 16.0, 0.001, "wallSpikes Lv 2 deals 16 thorns")
	runner.assertTrue(fort.wallReinforceSprite.visible, "wallReinforceSprite visible at lv > 0")
	runner.assertTrue(fort.wallSpikesSprite.visible, "wallSpikesSprite visible at lv > 0")

	# Melee hit takes armor mitigation and triggers thorns retaliation; ranged hit does not.
	var meleeDealt: float = fort.applyHit(100.0, attackerMelee, true)
	runner.assertApprox(meleeDealt, 90.0, 0.001, "100 dmg vs 0.10 wall armor deals 90")
	runner.assertApprox(attackerMelee.health.currentHp, 84.0, 0.001, "melee attacker receives 16 thorns damage")
	runner.assertTrue(fort.hitFlashAmount > 0.5, "hitFlash triggers on fortress damage")

	fort.applyHit(50.0, attackerRanged, false)
	runner.assertApprox(attackerRanged.health.currentHp, 100.0, 0.001, "ranged attacker ignores thorns")

	# Timed fortressArmor + fortressThorns buffs + flash decay + deploy zone highlight.
	fort.statusEffects.applyTimedBuff("fortressArmor", 0.50, 6.0)
	fort.statusEffects.applyTimedBuff("fortressThorns", 15.0, 6.0)
	runner.assertApprox(fort.getThornsDamage(), 31.0, 0.001, "fortressThorns buff adds to wall spikes")
	var buffedDealt: float = fort.applyHit(100.0, null, false)
	runner.assertApprox(buffedDealt, 40.0, 0.001, "0.10 base + 0.50 buff armor reduces 100 dmg to 40")
	fort.tickFortress(0.5)
	runner.assertTrue(fort.hitFlashAmount < 0.1, "hitFlash decays cleanly during tickFortress")
	fort.setDeployZoneHighlight(true)
	runner.assertTrue(fort.highlightDeployZone, "setDeployZoneHighlight activates highlight flag")

	fort.free()
	attackerMelee.free()
	attackerRanged.free()

func testAllFiveFacilities(runner: SceneTree) -> void:
	var facilityScript: Script = loadRequiredScript(runner, facilityScriptPath)
	var fortressScene: PackedScene = loadRequiredScene(runner, fortressScenePath)
	if facilityScript == null or fortressScene == null:
		return

	var fac: Node = facilityScript.new()

	# Passive modifiers check across Lv 1, 2, 3 for Barracks, Forge, Obelisk, Hero Hall.
	fac.setup(["barracksFacility", "forgeFacility", "obeliskFacility", "heroHallFacility"], {
		"barracksFacility": 1,
		"forgeFacility": 1,
		"obeliskFacility": 1,
		"heroHallFacility": 1
	})
	var m1: Dictionary = fac.getPassiveModifiers()
	runner.assertApprox(float(m1.get("troopHpMult", 0.0)), 1.12, 0.001, "Barracks Lv1 troopHpMult 1.12")
	runner.assertApprox(float(m1.get("troopDamageMult", 0.0)), 1.12, 0.001, "Barracks Lv1 troopDamageMult 1.12")
	runner.assertApprox(float(m1.get("turretDamageMult", 0.0)), 1.12, 0.001, "Forge Lv1 turretDamageMult 1.12")
	runner.assertApprox(float(m1.get("turretFireRateMult", 0.0)), 1.10, 0.001, "Forge Lv1 turretFireRateMult 1.10")
	runner.assertApprox(float(m1.get("energyRegenMult", 0.0)), 1.20, 0.001, "Obelisk Lv1 energyRegenMult 1.20")
	runner.assertApprox(float(m1.get("spellCooldownMult", 0.0)), 0.90, 0.001, "Obelisk Lv1 spellCooldownMult 0.90")
	runner.assertApprox(float(m1.get("heroUltChargeMult", 0.0)), 1.25, 0.001, "HeroHall Lv1 heroUltChargeMult 1.25")
	runner.assertApprox(float(m1.get("heroRespawnMult", 0.0)), 0.80, 0.001, "HeroHall Lv1 heroRespawnMult 0.80")

	fac.setup(["barracksFacility", "forgeFacility", "obeliskFacility", "heroHallFacility"], {
		"barracksFacility": 2,
		"forgeFacility": 2,
		"obeliskFacility": 2,
		"heroHallFacility": 2
	})
	var m2: Dictionary = fac.getPassiveModifiers()
	runner.assertApprox(float(m2.get("troopHpMult", 0.0)), 1.24, 0.001, "Barracks Lv2 troopHpMult 1.24")
	runner.assertApprox(float(m2.get("turretDamageMult", 0.0)), 1.24, 0.001, "Forge Lv2 turretDamageMult 1.24")
	runner.assertApprox(float(m2.get("turretFireRateMult", 0.0)), 1.18, 0.001, "Forge Lv2 turretFireRateMult 1.18")
	runner.assertApprox(float(m2.get("energyRegenMult", 0.0)), 1.35, 0.001, "Obelisk Lv2 energyRegenMult 1.35")
	runner.assertApprox(float(m2.get("spellCooldownMult", 0.0)), 0.82, 0.001, "Obelisk Lv2 spellCooldownMult 0.82")
	runner.assertApprox(float(m2.get("heroUltChargeMult", 0.0)), 1.45, 0.001, "HeroHall Lv2 heroUltChargeMult 1.45")
	runner.assertApprox(float(m2.get("heroRespawnMult", 0.0)), 0.65, 0.001, "HeroHall Lv2 heroRespawnMult 0.65")

	fac.setup(["barracksFacility", "forgeFacility", "obeliskFacility", "heroHallFacility"], {
		"barracksFacility": 3,
		"forgeFacility": 3,
		"obeliskFacility": 3,
		"heroHallFacility": 3
	})
	var m3: Dictionary = fac.getPassiveModifiers()
	runner.assertApprox(float(m3.get("troopHpMult", 0.0)), 1.36, 0.001, "Barracks Lv3 troopHpMult 1.36")
	runner.assertApprox(float(m3.get("turretDamageMult", 0.0)), 1.36, 0.001, "Forge Lv3 turretDamageMult 1.36")
	runner.assertApprox(float(m3.get("turretFireRateMult", 0.0)), 1.26, 0.001, "Forge Lv3 turretFireRateMult 1.26")
	runner.assertApprox(float(m3.get("energyRegenMult", 0.0)), 1.50, 0.001, "Obelisk Lv3 energyRegenMult 1.50")
	runner.assertApprox(float(m3.get("spellCooldownMult", 0.0)), 0.75, 0.001, "Obelisk Lv3 spellCooldownMult 0.75")
	runner.assertApprox(float(m3.get("heroUltChargeMult", 0.0)), 1.65, 0.001, "HeroHall Lv3 heroUltChargeMult 1.65")
	runner.assertApprox(float(m3.get("heroRespawnMult", 0.0)), 0.50, 0.001, "HeroHall Lv3 heroRespawnMult 0.50")

	# Shrine periodic heal pulse: heals damaged fortress & in-range ally every 3.0s, skips out-of-range ally.
	var fort: Node2D = fortressScene.instantiate()
	fort.configureFromState(1, 0, 0, ["shrineFacility"], [])
	fort.health.currentHp = 400.0
	var allyNear: mockCombatant = makeEnemy(Vector2(150, 0), 100.0)
	allyNear.health.currentHp = 50.0
	var allyFar: mockCombatant = makeEnemy(Vector2(260, 0), 100.0)
	allyFar.health.currentHp = 50.0

	fac.setup(["shrineFacility"], {"shrineFacility": 1})
	var shrineMods: Dictionary = fac.getPassiveModifiers()
	runner.assertApprox(float(shrineMods.get("fortressHealPulse", 0.0)), 8.0, 0.001, "Shrine Lv1 fortressHealPulse 8")
	runner.assertApprox(float(shrineMods.get("allyHealPulse", 0.0)), 6.0, 0.001, "Shrine Lv1 allyHealPulse 6")
	var preTick: Dictionary = fac.tick(2.5, fort, [allyNear, allyFar])
	runner.assertApprox(float(preTick.get("fortressHealed", 0.0)), 0.0, 0.001, "Shrine does not heal before 3.0s")
	var pulseTick: Dictionary = fac.tick(0.6, fort, [allyNear, allyFar])
	runner.assertApprox(float(pulseTick.get("fortressHealed", 0.0)), 8.0, 0.001, "Shrine heals fortress by 8 HP at 3.0s")
	runner.assertEq(int(pulseTick.get("alliesHealedCount", 0)), 1, "Shrine heals only the in-range ally")
	runner.assertApprox(allyNear.health.currentHp, 56.0, 0.001, "in-range ally healed by 6 HP")
	runner.assertApprox(allyFar.health.currentHp, 50.0, 0.001, "out-of-range ally not healed")

	# Barracks Lv1 periodic free Warrior every 20.0s, deferred cleanly when troop cap is reached.
	var battle: mockBattle = mockBattle.new()
	battle.allowTroopSpawn = false
	fac.setup(["barracksFacility"], {"barracksFacility": 1})
	var cappedRes: Dictionary = fac.tick(20.0, fort, [], battle)
	runner.assertTrue(not bool(cappedRes.get("spawnFreeWarrior", false)), "Barracks defers Warrior spawn at 16-troop cap")
	runner.assertEq(battle.warriorSpawnCount, 0, "battleRef spawnFacilityWarrior not called while capped")

	battle.allowTroopSpawn = true
	var resumedRes: Dictionary = fac.tick(0.1, fort, [], battle)
	runner.assertTrue(bool(resumedRes.get("spawnFreeWarrior", false)), "Barracks spawns deferred Warrior once cap frees up")
	runner.assertEq(battle.warriorSpawnCount, 1, "battleRef spawnFacilityWarrior called exactly once")

	# Barracks Lv1 does not re-fire before another 20.0s elapses.
	var earlyRes: Dictionary = fac.tick(10.0, fort, [], battle)
	runner.assertTrue(not bool(earlyRes.get("spawnFreeWarrior", false)), "Barracks respects cooldown after deferred spawn")

	fac.free()
	fort.free()
	allyNear.free()
	allyFar.free()

func testAllEightTurretMechanics(runner: SceneTree) -> void:
	var turretScene: PackedScene = loadRequiredScene(runner, turretScenePath)
	var catalog: Node = getCatalogNode(runner)
	if turretScene == null or catalog == null:
		return

	var toFree: Array[Node] = []

	# 1. Archer Tower: fast single-target, hits flying.
	var archer: Node2D = turretScene.instantiate()
	archer.setup(catalog.getTurret("archerTower"), 0)
	var flyer: mockCombatant = makeEnemy(Vector2(180, 0), 100.0, 0.0, true)
	var archRes: Dictionary = archer.tickTurret(0.1, [flyer], {})
	runner.assertTrue(bool(archRes.get("fired", false)), "Archer Tower fires at flying enemy")
	runner.assertApprox(flyer.health.currentHp, 84.0, 0.001, "Archer Tower deals 16 dmg to flyer")
	toFree.append_array([archer, flyer])

	# 2. Cannon Tower: skips flying, splashes 72px ground.
	var cannon: Node2D = turretScene.instantiate()
	cannon.setup(catalog.getTurret("cannonTower"), 0)
	var cFly: mockCombatant = makeEnemy(Vector2(100, 0), 100.0, 0.0, true)
	var cGround1: mockCombatant = makeEnemy(Vector2(180, 0), 100.0, 0.0, false)
	var cGround2: mockCombatant = makeEnemy(Vector2(245, 0), 100.0, 0.0, false)
	var cOutside: mockCombatant = makeEnemy(Vector2(260, 0), 100.0, 0.0, false)
	var canRes: Dictionary = cannon.tickTurret(0.1, [cFly, cGround1, cGround2, cOutside], {})
	runner.assertEq(canRes.get("target", null), cGround1, "Cannon skips flying enemy")
	runner.assertApprox(cFly.health.currentHp, 100.0, 0.001, "Cannon does not damage flying enemy")
	runner.assertApprox(cGround1.health.currentHp, 66.0, 0.001, "Cannon deals 34 dmg to primary target")
	runner.assertApprox(cGround2.health.currentHp, 66.0, 0.001, "Cannon splashes target within 72px")
	runner.assertApprox(cOutside.health.currentHp, 100.0, 0.001, "Cannon excludes target outside 72px splash")
	toFree.append_array([cannon, cFly, cGround1, cGround2, cOutside])

	# 3. Frost Spire: splashes 56px, hits air, applies 45% slow for 2.5s.
	var frost: Node2D = turretScene.instantiate()
	frost.setup(catalog.getTurret("frostSpire"), 0)
	var fAir: mockCombatant = makeEnemy(Vector2(150, 0), 100.0, 0.0, true)
	var fNear: mockCombatant = makeEnemy(Vector2(195, 0), 100.0, 0.0, false)
	frost.tickTurret(0.1, [fAir, fNear], {})
	runner.assertApprox(fAir.statusEffects.slowPower, 0.45, 0.001, "Frost Spire slows flying target by 45%")
	runner.assertApprox(fAir.statusEffects.slowTimer, 2.5, 0.001, "Frost Spire slow lasts 2.5s")
	runner.assertApprox(fNear.statusEffects.slowPower, 0.45, 0.001, "Frost Spire splashes slow within 56px")
	toFree.append_array([frost, fAir, fNear])

	# 4. Flame Brazier: rapid ground-only burn 8.0 DPS for 3.0s.
	var flame: Node2D = turretScene.instantiate()
	flame.setup(catalog.getTurret("flameBrazier"), 0)
	var flGround: mockCombatant = makeEnemy(Vector2(140, 0), 100.0, 0.0, false)
	flame.tickTurret(0.1, [flGround], {})
	runner.assertApprox(flGround.statusEffects.burnDps, 8.0, 0.001, "Flame Brazier applies 8.0 burn DPS")
	runner.assertApprox(flGround.statusEffects.burnTimer, 3.0, 0.001, "Flame Brazier burn lasts 3.0s")
	toFree.append_array([flame, flGround])

	# 5. Lightning Coil: chains 3 unique enemies, hits flying.
	var coil: Node2D = turretScene.instantiate()
	coil.setup(catalog.getTurret("lightningCoil"), 0)
	var l1: mockCombatant = makeEnemy(Vector2(120, 0), 100.0, 0.0, false)
	var l2: mockCombatant = makeEnemy(Vector2(180, 0), 100.0, 0.0, true)
	var l3: mockCombatant = makeEnemy(Vector2(240, 0), 100.0, 0.0, false)
	var l4: mockCombatant = makeEnemy(Vector2(290, 0), 100.0, 0.0, false)
	var coilRes: Dictionary = coil.tickTurret(0.1, [l1, l2, l3, l4], {})
	var coilHits: Array = coilRes.get("hits", [])
	runner.assertEq(coilHits.size(), 3, "Lightning Coil hits exactly 3 unique targets")
	runner.assertApprox(l1.health.currentHp, 78.0, 0.001, "Lightning hits target 1 for 22 dmg")
	runner.assertApprox(l2.health.currentHp, 78.0, 0.001, "Lightning chains to flying target 2")
	runner.assertApprox(l3.health.currentHp, 78.0, 0.001, "Lightning chains to target 3")
	runner.assertApprox(l4.health.currentHp, 100.0, 0.001, "Lightning stops after 3 chains")
	toFree.append_array([coil, l1, l2, l3, l4])

	# 6. Ballista Tower: pierces 3 enemies along firing line & deals 1.5x to boss.
	var ballista: Node2D = turretScene.instantiate()
	ballista.setup(catalog.getTurret("ballistaTower"), 0)
	var b1: mockCombatant = makeEnemy(Vector2(150, 0), 200.0, 0.0, false, false)
	var b2: mockCombatant = makeEnemy(Vector2(220, 0), 200.0, 0.0, false, true)
	var b3: mockCombatant = makeEnemy(Vector2(290, 0), 200.0, 0.0, false, false)
	var b4: mockCombatant = makeEnemy(Vector2(350, 0), 200.0, 0.0, false, false)
	var balRes: Dictionary = ballista.tickTurret(0.1, [b1, b2, b3, b4], {})
	runner.assertEq(balRes.get("hits", []).size(), 3, "Ballista pierces 3 enemies along firing line")
	runner.assertApprox(b1.health.currentHp, 155.0, 0.001, "Ballista deals 45 to normal enemy 1")
	runner.assertApprox(b2.health.currentHp, 132.5, 0.001, "Ballista deals 67.5 (1.5x) to boss")
	runner.assertApprox(b3.health.currentHp, 155.0, 0.001, "Ballista deals 45 to normal enemy 3")
	runner.assertApprox(b4.health.currentHp, 200.0, 0.001, "Ballista stops piercing after 3 hits")
	toFree.append_array([ballista, b1, b2, b3, b4])

	# 7. Mortar Tower: skips 80px blind zone (<140px), splashes 95px at 220px.
	var mortar: Node2D = turretScene.instantiate()
	mortar.setup(catalog.getTurret("mortarTower"), 0)
	var mClose: mockCombatant = makeEnemy(Vector2(80, 0), 200.0, 0.0, false)
	var mMid: mockCombatant = makeEnemy(Vector2(220, 0), 200.0, 0.0, false)
	var mSplash: mockCombatant = makeEnemy(Vector2(305, 0), 200.0, 0.0, false)
	var mRes: Dictionary = mortar.tickTurret(0.1, [mClose, mMid, mSplash], {})
	runner.assertEq(mRes.get("target", null), mMid, "Mortar skips 80px target inside 140px minRange")
	runner.assertApprox(mClose.health.currentHp, 200.0, 0.001, "Mortar does not hit close target")
	runner.assertApprox(mMid.health.currentHp, 148.0, 0.001, "Mortar deals 52 dmg at 220px")
	runner.assertApprox(mSplash.health.currentHp, 148.0, 0.001, "Mortar splashes ground enemy within 95px")
	toFree.append_array([mortar, mClose, mMid, mSplash])

	# 8. Banner Tower: never fires, two overlapping banners apply non-stacking +20% aura (NOT +40%).
	var banner1: Node2D = turretScene.instantiate()
	var banner2: Node2D = turretScene.instantiate()
	var buddyTurret: Node2D = turretScene.instantiate()
	var buddyAlly: mockCombatant = makeEnemy(Vector2(60, 40), 100.0)
	banner1.setup(catalog.getTurret("bannerTower"), 0)
	banner2.setup(catalog.getTurret("bannerTower"), 1)
	buddyTurret.setup(catalog.getTurret("archerTower"), 2)
	banner1.position = Vector2(0, 0)
	banner2.position = Vector2(80, 0)
	buddyTurret.position = Vector2(100, 0)

	var banRes: Dictionary = banner1.tickTurret(0.1, [buddyAlly], {})
	runner.assertTrue(not bool(banRes.get("fired", false)), "Banner Tower never fires")
	banner1.applyAura([banner1, banner2, buddyTurret], [buddyAlly])
	runner.assertApprox(banner1.statusEffects.getBuffBonus("turretSpeed"), 0.0, 0.001, "Banner Tower ignores self aura")
	banner2.applyAura([banner1, banner2, buddyTurret], [buddyAlly])
	runner.assertApprox(buddyTurret.statusEffects.getBuffBonus("turretSpeed"), 0.20, 0.001, "overlapping Banner Towers do not stack turretSpeed")
	runner.assertApprox(buddyAlly.statusEffects.getBuffBonus("allyDamage"), 0.20, 0.001, "overlapping Banner Towers do not stack allyDamage")
	toFree.append_array([banner1, banner2, buddyTurret, buddyAlly])

	for node in toFree:
		node.free()

func testProjectilePoolAndBlazingVolleys(runner: SceneTree) -> void:
	var projScene: PackedScene = loadRequiredScene(runner, projectileScenePath)
	var turretScene: PackedScene = loadRequiredScene(runner, turretScenePath)
	var catalog: Node = getCatalogNode(runner)
	if projScene == null or turretScene == null or catalog == null:
		return

	var proj: Node2D = projScene.instantiate()
	var target1: mockCombatant = makeEnemy(Vector2(100, 0), 200.0)
	var splashMate: mockCombatant = makeEnemy(Vector2(130, 0), 200.0)

	# Activate -> travel -> splash impact -> deactivate.
	proj.activate({
		"startPos": Vector2.ZERO,
		"targetPos": target1.position,
		"target": target1,
		"turretId": "cannonTower",
		"damage": 40.0,
		"damageMult": 1.0,
		"speed": 200.0,
		"splashRadius": 60.0,
		"pierceCount": 1,
		"canHitFlying": false,
		"blazingVolleyActive": true,
		"shatterFocusActive": false
	})
	runner.assertTrue(proj.isActive, "projectile becomes active after activate()")
	var midDone: bool = proj.tickProjectile(0.25, [target1, splashMate], {"blazingVolleyActive": true})
	runner.assertTrue(not midDone, "projectile still flying at halfway point")
	runner.assertApprox(proj.position.x, 50.0, 0.5, "projectile advances smoothly toward target")
	var endDone: bool = proj.tickProjectile(0.30, [target1, splashMate], {"blazingVolleyActive": true})
	runner.assertTrue(endDone, "projectile completes on impact")
	runner.assertTrue(not proj.isActive, "projectile deactivates after impact for pooling")
	# 40 * 1.45 = 58.0 (NOT 40 * 1.45 * 1.45!).
	runner.assertApprox(target1.health.currentHp, 142.0, 0.001, "Blazing Volleys deals +45% dmg once (58 dmg)")
	runner.assertApprox(splashMate.health.currentHp, 142.0, 0.001, "Blazing Volleys splash applies +45% dmg")
	runner.assertApprox(target1.statusEffects.burnDps, 8.0, 0.001, "Blazing Volleys applies 8.0 burn DPS")
	runner.assertApprox(target1.statusEffects.burnTimer, 3.0, 0.001, "Blazing Volleys burn lasts 3.0s")

	# Reuse same pooled projectile for a lobbed Mortar shot with Shatter Focus crit against chilled enemy.
	var chilledTarget: mockCombatant = makeEnemy(Vector2(200, 0), 200.0)
	chilledTarget.statusEffects.applySlow(0.45, 2.5)
	proj.activate({
		"startPos": Vector2.ZERO,
		"targetPos": chilledTarget.position,
		"target": chilledTarget,
		"turretId": "mortarTower",
		"damage": 50.0,
		"damageMult": 1.0,
		"speed": 200.0,
		"splashRadius": 95.0,
		"pierceCount": 1,
		"isLobbed": true,
		"canHitFlying": false,
		"shatterFocusActive": true
	})
	var lobMid: bool = proj.tickProjectile(0.5, [chilledTarget], {})
	runner.assertTrue(not lobMid, "lobbed mortar still airborne at t=0.5")
	runner.assertTrue(proj.visualHeightOffset > 10.0, "lobbed mortar rises on parabolic arc")
	var lobEnd: bool = proj.tickProjectile(0.6, [chilledTarget], {})
	runner.assertTrue(lobEnd, "lobbed mortar impacts and deactivates")
	runner.assertApprox(proj.visualHeightOffset, 0.0, 0.001, "arc height resets on deactivate")
	runner.assertApprox(chilledTarget.health.currentHp, 120.0, 0.001, "Shatter Focus crits chilled foe for 1.6x (80 dmg)")

	# Reuse same pooled projectile for Ballista piercing shot across 2 enemies along ray.
	var p1: mockCombatant = makeEnemy(Vector2(80, 0), 200.0)
	var p2: mockCombatant = makeEnemy(Vector2(140, 0), 200.0)
	var p3: mockCombatant = makeEnemy(Vector2(200, 0), 200.0)
	proj.activate({
		"startPos": Vector2.ZERO,
		"targetPos": p1.position,
		"target": p1,
		"turretId": "ballistaTower",
		"damage": 30.0,
		"damageMult": 1.0,
		"speed": 400.0,
		"splashRadius": 0.0,
		"pierceCount": 2,
		"maxRange": 390.0,
		"canHitFlying": true
	})
	var pierceDone: bool = proj.tickProjectile(0.6, [p1, p2, p3], {})
	runner.assertTrue(pierceDone, "piercing bolt finishes after hitting pierceCount enemies")
	runner.assertApprox(p1.health.currentHp, 170.0, 0.001, "piercing bolt hits first enemy")
	runner.assertApprox(p2.health.currentHp, 170.0, 0.001, "piercing bolt hits second enemy")
	runner.assertApprox(p3.health.currentHp, 200.0, 0.001, "piercing bolt stops before third enemy when pierceCount=2")

	# Verify turret delegates to battleRef.spawnProjectile when provided.
	var archer: Node2D = turretScene.instantiate()
	archer.setup(catalog.getTurret("archerTower"), 0)
	var battle: mockBattle = mockBattle.new()
	var dTarget: mockCombatant = makeEnemy(Vector2(160, 0), 100.0)
	archer.tickTurret(0.1, [dTarget], {"blazingVolleyActive": true}, battle)
	runner.assertEq(battle.spawnedProjectiles.size(), 1, "turret spawns pooled projectile through battleRef")
	runner.assertTrue(bool(battle.spawnedProjectiles[0].get("blazingVolleyActive", false)), "spawned projectile config preserves blazingVolleyActive")

	proj.free()
	target1.free()
	splashMate.free()
	chilledTarget.free()
	p1.free()
	p2.free()
	p3.free()
	archer.free()
	dTarget.free()
