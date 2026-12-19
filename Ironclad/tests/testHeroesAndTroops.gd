extends RefCounted

# Unit test suite for Task 6: All 3 Heroes (Dual Control, Skills, Ultimates)
# and All 8 Troops (AI, Leash, Taunt, Elemental Cycle, Flying Drake, 16-Troop & Summon Caps).

const heroScenePath: String = "res://scenes/entities/heroUnit.tscn"
const heroScriptPath: String = "res://scripts/entities/heroUnit.gd"
const troopScenePath: String = "res://scenes/entities/troopUnit.tscn"
const troopScriptPath: String = "res://scripts/entities/troopUnit.gd"

# Lightweight duck-typed enemy stand-in matching targetingComponent and combat contracts.
class mockEnemy extends Node2D:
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

	func applyIncomingDamage(rawDamage: float, armorPierce: float = 0.0) -> float:
		return health.applyDamage(rawDamage, armorPierce, 0.0, statusEffects.getArmorBreak())

# Lightweight mock battle controller tracking skill combo hooks, summons, and projectiles.
class mockBattle extends RefCounted:
	var skillHitCount: int = 0
	var registeredSummons: Array = []
	var spawnedProjectiles: Array = []

	func onHeroSkillHit() -> void:
		skillHitCount += 1

	func registerSummonUnit(unit: Node2D) -> void:
		registeredSummons.append(unit)

	func spawnProjectile(cfg: Dictionary) -> void:
		spawnedProjectiles.append(cfg)

func runSuite(runner: SceneTree) -> void:
	runner.runTestCase("testHeroDualControlAndUltCharge", func(): testHeroDualControlAndUltCharge(runner))
	runner.runTestCase("testAllThreeHeroSkillsAndUltimates", func(): testAllThreeHeroSkillsAndUltimates(runner))
	runner.runTestCase("testAllEightTroopBehaviorsAndPopCap", func(): testAllEightTroopBehaviorsAndPopCap(runner))

# --- Helpers ---

func loadRequiredScene(runner: SceneTree, path: String) -> PackedScene:
	if not ResourceLoader.exists(path):
		runner.assertTrue(false, "scene must exist: " + path)
		return null
	var sceneObj: PackedScene = load(path)
	if sceneObj == null:
		runner.assertTrue(false, "scene failed to load: " + path)
	return sceneObj

func loadRequiredScript(runner: SceneTree, path: String) -> Script:
	if not ResourceLoader.exists(path):
		runner.assertTrue(false, "script must exist: " + path)
		return null
	var scriptObj: Script = load(path)
	if scriptObj == null:
		runner.assertTrue(false, "script failed to load: " + path)
	return scriptObj

func makeEnemy(pos: Vector2, maxHp: float = 200.0, armor: float = 0.0, flying: bool = false, boss: bool = false) -> mockEnemy:
	var enemy: mockEnemy = mockEnemy.new()
	enemy.setupStats(pos, maxHp, armor, flying, boss)
	return enemy

func getCatalogNode(runner: SceneTree) -> Node:
	return runner.root.get_node_or_null("gameCatalog")

func freeAll(nodes: Array) -> void:
	for node in nodes:
		if node != null and is_instance_valid(node):
			node.free()

# --- Test Cases ---

func testHeroDualControlAndUltCharge(runner: SceneTree) -> void:
	var heroScene: PackedScene = loadRequiredScene(runner, heroScenePath)
	var catalog: Node = getCatalogNode(runner)
	if heroScene == null or catalog == null:
		return

	var toFree: Array = []
	var hero: Node2D = heroScene.instantiate()
	var knightData: heroTemplate = catalog.getHero("knightHero")
	hero.setup(knightData, Vector2(200.0, 300.0))
	toFree.append(hero)

	# 1. Tactical rally movement with no enemies nearby.
	hero.setManualMode(false)
	hero.setRallyPoint(Vector2(300.0, 300.0))
	hero.tickHero(0.5, Vector2.ZERO, [], {})
	runner.assertTrue(hero.global_position.x > 250.0, "Tactical hero moves toward rallyPoint")

	# 2. Tactical intercept respects 150px radius around rallyPoint.
	hero.global_position = Vector2(300.0, 300.0)
	var farEnemy: mockEnemy = makeEnemy(Vector2(500.0, 300.0), 200.0)
	var nearEnemy: mockEnemy = makeEnemy(Vector2(420.0, 300.0), 200.0)
	toFree.append_array([farEnemy, nearEnemy])

	hero.tickHero(0.2, Vector2.ZERO, [farEnemy], {})
	runner.assertApprox(hero.global_position.x, 300.0, 0.5, "Hero ignores enemy beyond 150px intercept radius")

	hero.tickHero(0.2, Vector2.ZERO, [farEnemy, nearEnemy], {})
	runner.assertTrue(hero.global_position.x > 315.0, "Hero intercepts enemy within 150px of rallyPoint")

	# 3. Manual mode moves via moveInput AND auto-attacks simultaneously while moving.
	hero.setManualMode(true)
	hero.global_position = Vector2(300.0, 300.0)
	hero.attackCooldown = 0.0
	hero.ultimateCharge = 0.0
	var meleeTarget: mockEnemy = makeEnemy(Vector2(332.0, 300.0), 100.0)
	toFree.append(meleeTarget)

	var manualMods: Dictionary = {"heroUltChargeMult": 1.25}
	var manualRes: Dictionary = hero.tickHero(0.1, Vector2(1.0, 0.0), [meleeTarget], manualMods)
	runner.assertTrue(bool(manualRes.get("attacked", false)), "Manual hero auto-attacks while moving")
	runner.assertTrue(hero.global_position.x > 310.0, "Manual hero moves along moveInput")
	runner.assertApprox(hero.rallyPoint.x, hero.global_position.x, 0.01, "Manual mode updates rallyPoint to hero position")
	# Passive (2.0 * 0.1 = 0.2) + Attack (4.0) = 4.2 * 1.25 = 5.25.
	runner.assertApprox(hero.ultimateCharge, 5.25, 0.01, "Ult charge scales attack and passive trickle by heroUltChargeMult")

	# 4. Kill grants +8% scaled by heroUltChargeMult, plus clamp at ultimateChargeNeeded.
	hero.attackCooldown = 0.0
	meleeTarget.health.currentHp = 10.0
	var killRes: Dictionary = hero.tickHero(0.0, Vector2.ZERO, [meleeTarget], manualMods)
	runner.assertTrue(bool(killRes.get("killed", false)), "Hero kill sets killed == true")
	# Previous 5.25 + (4.0 + 8.0) * 1.25 = 20.25.
	runner.assertApprox(hero.ultimateCharge, 20.25, 0.01, "Kill awards +8 ult charge scaled by heroUltChargeMult")
	hero.addUltimateCharge(200.0, 1.0)
	runner.assertApprox(hero.getUltimateRatio(), 1.0, 0.001, "Ultimate ratio clamps at 1.0")
	runner.assertTrue(hero.isUltimateReady(), "Hero reports ultimate ready at 100%")

	# 5. Arena clamp keeps hero inside arenaRect and outside solid fortress keep core.
	hero.global_position = Vector2(800.0, 395.0)
	hero.clampToArena(Rect2(40.0, 90.0, 1520.0, 680.0), Vector2(800.0, 395.0), 76.0)
	runner.assertTrue(hero.global_position.distance_to(Vector2(800.0, 395.0)) >= 75.9, "Hero pushed outside solid fortress keep radius")
	hero.global_position = Vector2(-20.0, 999.0)
	hero.clampToArena(Rect2(40.0, 90.0, 1520.0, 680.0), Vector2(800.0, 395.0), 76.0)
	runner.assertApprox(hero.global_position.x, 40.0, 0.01, "Hero clamped to arena left edge")
	runner.assertApprox(hero.global_position.y, 770.0, 0.01, "Hero clamped to arena bottom edge")

	# 6. Respawn timer scales by heroRespawnMult and revives at fortressPos + (0, 95).
	hero.applyIncomingDamage(2000.0, 1.0, {"heroRespawnMult": 0.5})
	runner.assertTrue(hero.isRespawning, "Hero enters respawning state on death")
	runner.assertApprox(hero.respawnTimer, 6.0, 0.01, "Knight 12s respawn scales to 6s with 0.5x mult")
	hero.tickHero(5.9, Vector2.ZERO, [], {}, null, Vector2(800.0, 395.0))
	runner.assertTrue(hero.isRespawning, "Hero still respawning at 5.9s")
	hero.tickHero(0.2, Vector2.ZERO, [], {}, null, Vector2(800.0, 395.0))
	runner.assertTrue(not hero.isRespawning and hero.isAlive(), "Hero revives after respawn timer expires")
	runner.assertApprox(hero.health.currentHp, hero.health.maxHp, 0.01, "Revived hero returns at full HP")
	runner.assertApprox(hero.global_position.y, 490.0, 0.01, "Revived hero spawns south of fortress keep")

	freeAll(toFree)

func testAllThreeHeroSkillsAndUltimates(runner: SceneTree) -> void:
	var heroScene: PackedScene = loadRequiredScene(runner, heroScenePath)
	var catalog: Node = getCatalogNode(runner)
	if heroScene == null or catalog == null:
		return

	var toFree: Array = []

	# --- 1. Knight: Sword Wave & Aegis Overdrive ---
	var knight: Node2D = heroScene.instantiate()
	knight.setup(catalog.getHero("knightHero"), Vector2(100.0, 100.0))
	knight.facingDir = Vector2.RIGHT
	var sw1: mockEnemy = makeEnemy(Vector2(190.0, 100.0), 200.0)
	var sw2: mockEnemy = makeEnemy(Vector2(300.0, 112.0), 200.0)
	var swBehind: mockEnemy = makeEnemy(Vector2(40.0, 100.0), 200.0)
	var swSide: mockEnemy = makeEnemy(Vector2(190.0, 150.0), 200.0)
	var kBattle: mockBattle = mockBattle.new()
	toFree.append_array([knight, sw1, sw2, swBehind, swSide])

	var swRes: Dictionary = knight.tryCastBasicSkill([sw1, sw2, swBehind, swSide], {}, kBattle)
	runner.assertTrue(bool(swRes.get("cast", false)), "Knight Sword Wave casts successfully")
	runner.assertEq(swRes.get("hits", []).size(), 2, "Sword Wave pierces 2 aligned enemies in front")
	# 28.0 * 1.6 = 44.8.
	runner.assertApprox(sw1.health.currentHp, 155.2, 0.01, "Sword Wave deals 1.6x damage to target 1")
	runner.assertApprox(sw2.health.currentHp, 155.2, 0.01, "Sword Wave deals 1.6x damage to target 2")
	runner.assertApprox(swBehind.health.currentHp, 200.0, 0.01, "Sword Wave ignores enemy behind Knight")
	runner.assertApprox(swSide.health.currentHp, 200.0, 0.01, "Sword Wave ignores enemy outside 48px width")
	runner.assertEq(kBattle.skillHitCount, 1, "Sword Wave triggers overchargedSummons hook")

	knight.addUltimateCharge(100.0, 1.0)
	var aegisRes: Dictionary = knight.tryCastUltimate([sw1], {}, kBattle)
	runner.assertTrue(bool(aegisRes.get("cast", false)), "Knight Aegis Overdrive casts at full charge")
	runner.assertApprox(knight.ultimateActiveTimer, 8.0, 0.01, "Aegis Overdrive lasts 8.0s")
	runner.assertApprox(knight.statusEffects.getBuffBonus("aegisDamage"), 0.45, 0.001, "Aegis grants +45% dmg")
	runner.assertApprox(knight.statusEffects.getBuffBonus("aegisSpeed"), 0.35, 0.001, "Aegis grants +35% speed")
	runner.assertApprox(knight.statusEffects.getBuffBonus("aegisArmor"), 0.30, 0.001, "Aegis grants +30% armor")
	runner.assertApprox(knight.statusEffects.getBuffBonus("aegisLifesteal"), 0.25, 0.001, "Aegis grants +25% lifesteal")

	# Base armor 0.20 + Aegis 0.30 = 0.50 -> 100 raw dmg deals 50 HP loss.
	var knightLoss: float = knight.applyIncomingDamage(100.0, 0.0, {})
	runner.assertApprox(knightLoss, 50.0, 0.01, "Aegis +30% armor mitigates 100 dmg to 50")
	var hpBeforeSwing: float = knight.health.currentHp
	sw1.global_position = Vector2(130.0, 100.0)
	knight.attackCooldown = 0.0
	knight.tickHero(0.0, Vector2.ZERO, [sw1], {})
	# Attack dmg = 28 * 1.45 = 40.6; lifesteal 25% = 10.15 HP healed.
	runner.assertApprox(knight.health.currentHp - hpBeforeSwing, 10.15, 0.05, "Aegis lifesteal heals damaged Knight on hit")

	# Verify heroDamageMult scales Hero basic attacks and skills.
	var multTarget: mockEnemy = makeEnemy(Vector2(130.0, 100.0), 200.0)
	toFree.append(multTarget)
	knight.statusEffects.resetAll()
	knight.skillCooldownRemaining = 0.0
	knight.attackCooldown = 0.0
	knight.tickHero(0.0, Vector2.ZERO, [multTarget], {"heroDamageMult": 1.5})
	# Base 28 * 1.5 = 42.0 -> 200 - 42 = 158.0.
	runner.assertApprox(multTarget.health.currentHp, 158.0, 0.01, "heroDamageMult scales Hero basic attack damage")
	knight.tryCastBasicSkill([multTarget], {"heroDamageMult": 1.5}, null)
	# Sword Wave 28 * 1.6 * 1.5 = 67.2 -> 158 - 67.2 = 90.8.
	runner.assertApprox(multTarget.health.currentHp, 90.8, 0.01, "heroDamageMult scales Hero skill damage")

	# --- 2. Archer: Multishot & Arrow Flurry ---
	var archer: Node2D = heroScene.instantiate()
	archer.setup(catalog.getHero("archerHero"), Vector2(100.0, 400.0))
	archer.facingDir = Vector2.RIGHT
	var angles: Array[float] = [-24.0, -12.0, 0.0, 12.0, 24.0]
	var coneEnemies: Array = []
	for i in range(angles.size()):
		var dir: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(angles[i]))
		var flyingFlag: bool = (i % 2 == 1)
		var ce: mockEnemy = makeEnemy(archer.global_position + dir * 200.0, 150.0, 0.0, flyingFlag)
		coneEnemies.append(ce)
		toFree.append(ce)
	toFree.append(archer)

	var msRes: Dictionary = archer.tryCastBasicSkill(coneEnemies, {}, null)
	runner.assertTrue(bool(msRes.get("cast", false)), "Archer Multishot casts successfully")
	runner.assertEq(int(msRes.get("arrowsFired", 0)), 5, "Multishot fires 5 arrows")
	runner.assertEq(msRes.get("hits", []).size(), 5, "Multishot hits all 5 spread ground and flying targets")

	# Also verify pooled projectile path spawns 5 live line-hit arrows, triggers combo hook, deals damage, and grants kill/lifesteal credit.
	var projScene: PackedScene = loadRequiredScene(runner, "res://scenes/entities/projectileUnit.tscn")
	archer.skillCooldownRemaining = 0.0
	archer.ultimateCharge = 0.0
	archer.health.currentHp = 100.0
	archer.statusEffects.applyTimedBuff("aegisLifesteal", 0.25, 5.0)
	for i in range(coneEnemies.size()):
		coneEnemies[i].health.setup(10.0 if i == 2 else 150.0, 0.0)
	var aBattle: mockBattle = mockBattle.new()
	archer.tryCastBasicSkill(coneEnemies, {"heroUltChargeMult": 1.25, "heroDamageMult": 1.5}, aBattle)
	runner.assertEq(aBattle.spawnedProjectiles.size(), 5, "Multishot spawns 5 pooled projectiles via battleRef")
	runner.assertEq(aBattle.skillHitCount, 1, "Multishot triggers overchargedSummons combo hook in live projectile mode")

	if projScene != null:
		for i in range(aBattle.spawnedProjectiles.size()):
			var cfg: Dictionary = aBattle.spawnedProjectiles[i]
			runner.assertApprox(cfg["startPos"].y, archer.global_position.y, 0.001, "Multishot projectile starts on ground plane Y")
			var closestOnRay: Vector2 = Geometry2D.get_closest_point_to_segment(coneEnemies[i].global_position, cfg["startPos"], cfg["targetPos"])
			runner.assertApprox(closestOnRay.distance_to(coneEnemies[i].global_position), 0.0, 0.05, "Multishot ray passes directly through angled target")
			var projNode: Node2D = projScene.instantiate()
			toFree.append(projNode)
			projNode.activate(cfg)
			projNode.tickProjectile(0.6, coneEnemies, {})
		# 22.0 * 1.5 = 33.0 dmg per arrow; target 2 had 10 HP and died.
		runner.assertApprox(coneEnemies[0].health.currentHp, 117.0, 0.01, "Live Multishot projectile damages outer spread target")
		runner.assertTrue(not coneEnemies[2].isAlive(), "Live Multishot projectile kills center low-HP target")
		runner.assertApprox(coneEnemies[4].health.currentHp, 117.0, 0.01, "Live Multishot projectile damages opposite spread target")
		# Kill awards 8.0 * 1.25 = 10.0 ult charge.
		runner.assertApprox(archer.ultimateCharge, 10.0, 0.01, "Live Multishot kill awards +ultPerKill scaled by heroUltChargeMult")
		# Dealt = 33 * 4 + 10 = 142; lifesteal 25% = 35.5 -> 135.5 HP.
		runner.assertApprox(archer.health.currentHp, 135.5, 0.05, "Live Multishot hits apply lifesteal credit to Hero")
	archer.statusEffects.resetAll()

	archer.addUltimateCharge(100.0, 1.0)
	var flurryRes: Dictionary = archer.tryCastUltimate(coneEnemies, {}, null)
	runner.assertTrue(bool(flurryRes.get("cast", false)), "Archer Arrow Flurry casts at full charge")
	runner.assertApprox(archer.ultimateActiveTimer, 3.5, 0.01, "Arrow Flurry lasts 3.5s")

	var line1: mockEnemy = makeEnemy(Vector2(200.0, 400.0), 150.0)
	var line2: mockEnemy = makeEnemy(Vector2(260.0, 400.0), 150.0)
	var line3: mockEnemy = makeEnemy(Vector2(310.0, 400.0), 150.0)
	var line4: mockEnemy = makeEnemy(Vector2(345.0, 400.0), 150.0)
	toFree.append_array([line1, line2, line3, line4])

	archer.attackCooldown = 0.0
	archer.tickHero(0.0, Vector2.ZERO, [line1, line2, line3, line4], {})
	# Base rate 1.6 * 3.0 = 4.8/s -> cooldown ~0.2083s.
	runner.assertApprox(archer.attackCooldown, 1.0 / 4.8, 0.005, "Arrow Flurry triples attack speed (3.0x)")
	runner.assertApprox(line1.health.currentHp, 128.0, 0.01, "Arrow Flurry pierces target 1")
	runner.assertApprox(line2.health.currentHp, 128.0, 0.01, "Arrow Flurry pierces target 2")
	runner.assertApprox(line3.health.currentHp, 128.0, 0.01, "Arrow Flurry pierces target 3")
	runner.assertApprox(line4.health.currentHp, 150.0, 0.01, "Arrow Flurry stops after 3 pierces")

	# Verify Arrow Flurry pooled projectile aligns Y even on close targets and awards kill credit.
	if projScene != null:
		archer.attackCooldown = 0.0
		archer.ultimateCharge = 0.0
		var closeL1: mockEnemy = makeEnemy(Vector2(130.0, 400.0), 10.0)
		var closeL2: mockEnemy = makeEnemy(Vector2(210.0, 400.0), 150.0)
		var closeL3: mockEnemy = makeEnemy(Vector2(280.0, 400.0), 150.0)
		var closeL4: mockEnemy = makeEnemy(Vector2(340.0, 400.0), 150.0)
		toFree.append_array([closeL1, closeL2, closeL3, closeL4])
		var flurryBattle: mockBattle = mockBattle.new()
		archer.tickHero(0.0, Vector2.ZERO, [closeL1, closeL2, closeL3, closeL4], {}, flurryBattle)
		runner.assertEq(flurryBattle.spawnedProjectiles.size(), 1, "Arrow Flurry spawns pooled piercing projectile")
		var flurryCfg: Dictionary = flurryBattle.spawnedProjectiles[0]
		runner.assertApprox(flurryCfg["startPos"].y, flurryCfg["targetPos"].y, 0.001, "Arrow Flurry ray keeps aligned Y on close target")
		var flurryProj: Node2D = projScene.instantiate()
		toFree.append(flurryProj)
		flurryProj.activate(flurryCfg)
		flurryProj.tickProjectile(0.6, [closeL1, closeL2, closeL3, closeL4], {})
		runner.assertTrue(not closeL1.isAlive(), "Live Arrow Flurry projectile kills close target 1")
		runner.assertApprox(closeL2.health.currentHp, 128.0, 0.01, "Live Arrow Flurry projectile pierces target 2")
		runner.assertApprox(closeL3.health.currentHp, 128.0, 0.01, "Live Arrow Flurry projectile pierces target 3")
		runner.assertApprox(closeL4.health.currentHp, 150.0, 0.01, "Live Arrow Flurry projectile stops before target 4")
		# 4.0 attack + 8.0 kill = 12.0 ult charge.
		runner.assertApprox(archer.ultimateCharge, 12.0, 0.01, "Live Arrow Flurry projectile grants +ultPerKill credit")

	# --- 3. Summoner: Summon Minion (Cap 3) & Colossal Golem (Cap 1, 18s refresh) ---
	var summoner: Node2D = heroScene.instantiate()
	summoner.setup(catalog.getHero("summonerHero"), Vector2(500.0, 300.0))
	var sBattle: mockBattle = mockBattle.new()
	toFree.append(summoner)

	for i in range(3):
		summoner.skillCooldownRemaining = 0.0
		var impRes: Dictionary = summoner.tryCastBasicSkill([], {}, sBattle)
		runner.assertTrue(bool(impRes.get("cast", false)), "Summoner spawns imp #%d" % (i + 1))
		var imp: Node2D = impRes.get("spawned", null)
		toFree.append(imp)
		if i == 0 and imp != null:
			runner.assertTrue(bool(imp.isSummon), "Imp flagged isSummon = true")
			runner.assertEq(str(imp.summonKind), "imp", "Imp summonKind == imp")
			runner.assertApprox(imp.health.maxHp, 95.0, 0.01, "Imp has 95 maxHp")
			runner.assertApprox(imp.template.attackDamage, 16.0, 0.01, "Imp has 16 attackDamage")
			runner.assertTrue(bool(imp.template.canHitFlying), "Imp can hit flying enemies")

	runner.assertEq(summoner.getActiveMinionCount(), 3, "Summoner tracks 3 active imps")
	summoner.skillCooldownRemaining = 0.0
	var fourthImp: Dictionary = summoner.tryCastBasicSkill([], {}, sBattle)
	runner.assertTrue(not bool(fourthImp.get("cast", false)), "4th imp rejected cleanly at cap 3")
	runner.assertApprox(summoner.skillCooldownRemaining, 0.0, 0.001, "Rejected 4th imp preserves ready skill cooldown")

	# Killing 1 imp frees a slot for a new summon.
	sBattle.registeredSummons[0].applyIncomingDamage(500.0, 1.0)
	runner.assertEq(summoner.getActiveMinionCount(), 2, "Dead imp pruned from activeMinions")
	summoner.skillCooldownRemaining = 0.0
	var replaceImp: Dictionary = summoner.tryCastBasicSkill([], {}, sBattle)
	runner.assertTrue(bool(replaceImp.get("cast", false)), "Summoner can replace dead imp")
	toFree.append(replaceImp.get("spawned", null))

	# Colossal Golem cap 1 & refresh instead of duplicating.
	summoner.addUltimateCharge(100.0, 1.0)
	var golemRes1: Dictionary = summoner.tryCastUltimate([], {}, sBattle)
	var golem1: Node2D = golemRes1.get("spawned", null)
	toFree.append(golem1)
	runner.assertTrue(bool(golemRes1.get("cast", false)) and summoner.hasActiveGolem(), "Summoner spawns Colossal Golem")
	runner.assertTrue(bool(golem1.isSummon) and str(golem1.summonKind) == "golem", "Golem flagged isSummon + golem")
	runner.assertApprox(golem1.health.maxHp, 520.0, 0.01, "Golem has 520 maxHp")
	runner.assertApprox(golem1.health.baseArmor, 0.35, 0.001, "Golem has 0.35 armor")
	runner.assertApprox(golem1.template.attackDamage, 42.0, 0.01, "Golem has 42 attackDamage")
	runner.assertApprox(golem1.splashRadius, 78.0, 0.01, "Golem has 78px AoE splash")
	runner.assertApprox(golem1.getTauntRadius(), 120.0, 0.01, "Golem has 120px taunt radius")
	runner.assertApprox(golem1.lifetimeRemaining, 18.0, 0.01, "Golem lasts 18.0s")

	# Verify Golem AoE slam hits multiple nearby enemies.
	var gE1: mockEnemy = makeEnemy(golem1.global_position + Vector2(30.0, 0.0), 200.0)
	var gE2: mockEnemy = makeEnemy(golem1.global_position + Vector2(95.0, 0.0), 200.0)
	toFree.append_array([gE1, gE2])
	golem1.attackCooldown = 0.0
	golem1.tickTroop(0.1, [gE1, gE2], [], {})
	runner.assertApprox(gE1.health.currentHp, 158.0, 0.01, "Golem hits primary enemy for 42 dmg")
	runner.assertApprox(gE2.health.currentHp, 158.0, 0.01, "Golem AoE slam splashes enemy within 78px")

	# Damage Golem and advance lifetime, then recast Ultimate to refresh instead of spawning a 2nd.
	golem1.applyIncomingDamage(200.0, 1.0)
	golem1.tickTroop(5.0, [], [], {})
	var summonCountBefore: int = sBattle.registeredSummons.size()
	summoner.addUltimateCharge(100.0, 1.0)
	var golemRes2: Dictionary = summoner.tryCastUltimate([], {}, sBattle)
	runner.assertEq(golemRes2.get("spawned", null), golem1, "Recasting Golem refreshes existing Golem instance")
	runner.assertEq(sBattle.registeredSummons.size(), summonCountBefore, "Recasting Golem does not spawn a 2nd Golem")
	runner.assertApprox(golem1.health.currentHp, 520.0, 0.01, "Refreshing Golem heals it to full HP")
	runner.assertApprox(golem1.lifetimeRemaining, 18.0, 0.01, "Refreshing Golem resets 18.0s timer")

	# Golem expires cleanly after 18.0s.
	golem1.tickTroop(18.1, [], [], {})
	runner.assertTrue(not summoner.hasActiveGolem(), "Golem expires after 18.0s duration")

	freeAll(toFree)

func testAllEightTroopBehaviorsAndPopCap(runner: SceneTree) -> void:
	var troopScene: PackedScene = loadRequiredScene(runner, troopScenePath)
	var troopScript: Script = loadRequiredScript(runner, troopScriptPath)
	var catalog: Node = getCatalogNode(runner)
	if troopScene == null or troopScript == null or catalog == null:
		return

	var toFree: Array = []

	# 1. Warrior melee.
	var warrior: Node2D = troopScene.instantiate()
	warrior.setup(catalog.getTroop("warriorTroop"), Vector2(0.0, 0.0))
	var wEnemy: mockEnemy = makeEnemy(Vector2(28.0, 0.0), 100.0)
	warrior.tickTroop(0.1, [wEnemy], [warrior], {})
	runner.assertApprox(wEnemy.health.currentHp, 86.0, 0.01, "Warrior melee deals 14 dmg")
	toFree.append_array([warrior, wEnemy])

	# 2. Archer hits flying.
	var archer: Node2D = troopScene.instantiate()
	archer.setup(catalog.getTroop("archerTroop"), Vector2(0.0, 0.0))
	var aFly: mockEnemy = makeEnemy(Vector2(150.0, 0.0), 100.0, 0.0, true)
	archer.tickTroop(0.1, [aFly], [archer], {})
	runner.assertApprox(aFly.health.currentHp, 85.0, 0.01, "Archer troop hits flying enemy for 15 dmg")
	toFree.append_array([archer, aFly])

	# 3. Spearman 40% armor pierce vs 0.50 armor enemy (effective armor 0.30 -> 19 * 0.70 = 13.3 dmg).
	var spearman: Node2D = troopScene.instantiate()
	spearman.setup(catalog.getTroop("spearmanTroop"), Vector2(0.0, 0.0))
	var sArmored: mockEnemy = makeEnemy(Vector2(48.0, 0.0), 100.0, 0.50)
	spearman.tickTroop(0.1, [sArmored], [spearman], {})
	runner.assertApprox(sArmored.health.currentHp, 86.7, 0.05, "Spearman pierces 40% armor against armored target")
	toFree.append_array([spearman, sArmored])

	# 4. Healer heals lowest-HP damaged ally/Hero inside leash.
	var healer: Node2D = troopScene.instantiate()
	healer.setup(catalog.getTroop("healerTroop"), Vector2(0.0, 0.0))
	var fullAlly: mockEnemy = makeEnemy(Vector2(40.0, 0.0), 100.0)
	var midAlly: mockEnemy = makeEnemy(Vector2(80.0, 0.0), 100.0)
	midAlly.health.currentHp = 60.0
	var lowAlly: mockEnemy = makeEnemy(Vector2(110.0, 0.0), 100.0)
	lowAlly.health.currentHp = 30.0
	healer.tickTroop(0.1, [], [healer, fullAlly, midAlly, lowAlly], {})
	runner.assertApprox(lowAlly.health.currentHp, 48.0, 0.01, "Healer restores 18 HP to lowest-HP ally")
	runner.assertApprox(midAlly.health.currentHp, 60.0, 0.01, "Healer skips healthier ally when lower ally exists")
	toFree.append_array([healer, fullAlly, midAlly, lowAlly])

	# 5. Gunman heavy burst (46 dmg) + knockback (28px), hits flying.
	var gunman: Node2D = troopScene.instantiate()
	gunman.setup(catalog.getTroop("gunmanTroop"), Vector2(0.0, 0.0))
	var gTarget: mockEnemy = makeEnemy(Vector2(100.0, 0.0), 100.0, 0.0, true)
	gunman.tickTroop(0.1, [gTarget], [gunman], {})
	runner.assertApprox(gTarget.health.currentHp, 54.0, 0.01, "Gunman deals 46 dmg to flying target")
	runner.assertApprox(gTarget.global_position.x, 128.0, 0.1, "Gunman knocks target back 28px")
	toFree.append_array([gunman, gTarget])

	# 6. Shield Tank: 320 HP, 35% armor, 135px taunt radius overriding closer non-tank.
	var tank: Node2D = troopScene.instantiate()
	tank.setup(catalog.getTroop("tankTroop"), Vector2(100.0, 0.0))
	var squishy: Node2D = troopScene.instantiate()
	squishy.setup(catalog.getTroop("warriorTroop"), Vector2(20.0, 0.0))
	runner.assertApprox(tank.health.maxHp, 320.0, 0.01, "Tank has 320 maxHp")
	runner.assertApprox(tank.health.baseArmor, 0.35, 0.001, "Tank has 35% armor")
	runner.assertApprox(tank.getTauntRadius(), 135.0, 0.01, "Tank getTauntRadius() == 135.0")
	var pickedDefender: Node2D = targetingComponent.selectTarget(Vector2.ZERO, [squishy, tank], 180.0, 0.0, false, "nearest", true)
	runner.assertEq(pickedDefender, tank, "Tank taunt overrides closer non-tank defender")
	toFree.append_array([tank, squishy])

	# 7. Elemental Mage cycles fire (burn) -> frost (slow) -> lightning (2-target chain) -> fire.
	var mage: Node2D = troopScene.instantiate()
	mage.setup(catalog.getTroop("mageTroop"), Vector2(0.0, 0.0))
	var m1: mockEnemy = makeEnemy(Vector2(120.0, 0.0), 300.0)
	var m2: mockEnemy = makeEnemy(Vector2(170.0, 0.0), 300.0)
	var shot1: Dictionary = mage.tickTroop(0.1, [m1, m2], [mage], {})
	runner.assertEq(str(shot1.get("element", "")), "fire", "Mage shot 1 is fire")
	runner.assertTrue(m1.statusEffects.isBurning(), "Mage fire applies burn")

	mage.attackCooldown = 0.0
	var shot2: Dictionary = mage.tickTroop(0.1, [m1, m2], [mage], {})
	runner.assertEq(str(shot2.get("element", "")), "frost", "Mage shot 2 is frost")
	runner.assertApprox(m1.statusEffects.slowPower, 0.35, 0.001, "Mage frost applies 0.35 slow")

	mage.attackCooldown = 0.0
	var hpM2Before: float = m2.health.currentHp
	var shot3: Dictionary = mage.tickTroop(0.1, [m1, m2], [mage], {})
	runner.assertEq(str(shot3.get("element", "")), "lightning", "Mage shot 3 is lightning")
	runner.assertTrue(m2.health.currentHp < hpM2Before, "Mage lightning chains to second enemy")

	mage.attackCooldown = 0.0
	var shot4: Dictionary = mage.tickTroop(0.1, [m1, m2], [mage], {})
	runner.assertEq(str(shot4.get("element", "")), "fire", "Mage shot 4 wraps back to fire")
	toFree.append_array([mage, m1, m2])

	# 8. Spitter Drake: flying, 44px splash, 0.20 armor break for 3.5s.
	var drake: Node2D = troopScene.instantiate()
	drake.setup(catalog.getTroop("drakeTroop"), Vector2(0.0, 0.0))
	var d1: mockEnemy = makeEnemy(Vector2(120.0, 0.0), 150.0, 0.30, true)
	var d2: mockEnemy = makeEnemy(Vector2(155.0, 0.0), 150.0, 0.30, false)
	runner.assertTrue(drake.isFlyingUnit(), "Spitter Drake isFlyingUnit() == true")
	drake.tickTroop(0.1, [d1, d2], [drake], {})
	runner.assertApprox(d1.statusEffects.getArmorBreak(), 0.20, 0.001, "Drake applies 0.20 armorBreak to primary")
	runner.assertApprox(d1.statusEffects.armorBreakTimer, 3.5, 0.01, "Drake armorBreak lasts 3.5s")
	runner.assertApprox(d2.statusEffects.getArmorBreak(), 0.20, 0.001, "Drake acid splash breaks armor within 44px")
	toFree.append_array([drake, d1, d2])

	# Guard leash: troop returns toward guardPosition when only enemy is outside 200px leash.
	var leashTroop: Node2D = troopScene.instantiate()
	leashTroop.setup(catalog.getTroop("warriorTroop"), Vector2(0.0, 0.0))
	leashTroop.global_position = Vector2(90.0, 0.0)
	var outOfLeashEnemy: mockEnemy = makeEnemy(Vector2(250.0, 0.0), 100.0)
	leashTroop.tickTroop(0.5, [outOfLeashEnemy], [leashTroop], {})
	runner.assertTrue(leashTroop.global_position.x < 90.0, "Troop returns toward guardPosition when enemies exceed 200px leash")
	toFree.append_array([leashTroop, outOfLeashEnemy])

	# Divine Blessing invincibility & shield absorption on troopUnit.
	var blessedTroop: Node2D = troopScene.instantiate()
	blessedTroop.setup(catalog.getTroop("warriorTroop"), Vector2(0.0, 0.0))
	blessedTroop.health.grantShield(25.0)
	var shieldHit: float = blessedTroop.applyIncomingDamage(30.0, 1.0)
	runner.assertApprox(shieldHit, 5.0, 0.01, "Blessed Steel shield absorbs 25 before HP loss")
	blessedTroop.health.setInvincible(3.0)
	var invulnHit: float = blessedTroop.applyIncomingDamage(50.0, 1.0)
	runner.assertApprox(invulnHit, 0.0, 0.001, "Divine Blessing invincibility blocks incoming damage")
	toFree.append(blessedTroop)

	# Review Focus #4: Active player troop cap 16 excludes Summoner imps & Golem.
	var squadList: Array = []
	for i in range(16):
		var unit: Node2D = troopScene.instantiate()
		unit.setup(catalog.getTroop("warriorTroop"), Vector2(float(i * 10), 0.0))
		squadList.append(unit)
		toFree.append(unit)

	runner.assertTrue(not troopScript.canDeployMorePlayerTroops(squadList), "16/16 player troops rejects further deployment")

	# Add 3 imps + 1 golem (isSummon = true) and verify they do NOT eat player troop slots.
	for i in range(3):
		var impUnit: Node2D = troopScene.instantiate()
		impUnit.setup(catalog.getTroop("archerTroop"), Vector2.ZERO, {}, true, "imp", -1.0)
		squadList.append(impUnit)
		toFree.append(impUnit)
	var golemUnit: Node2D = troopScene.instantiate()
	golemUnit.setup(catalog.getTroop("tankTroop"), Vector2.ZERO, {}, true, "golem", 18.0)
	squadList.append(golemUnit)
	toFree.append(golemUnit)

	runner.assertEq(troopScript.countActivePlayerTroops(squadList), 16, "Summoner imps and Golem excluded from 16-troop cap count")
	runner.assertTrue(not troopScript.canDeployMorePlayerTroops(squadList), "Cap stays 16/16 with 4 active summons")

	# Kill 1 non-summon troop -> slot opens even with all 4 summons still alive!
	squadList[0].applyIncomingDamage(500.0, 1.0)
	runner.assertEq(troopScript.countActivePlayerTroops(squadList), 15, "Dead player troop drops count to 15 while summons stay active")
	runner.assertTrue(troopScript.canDeployMorePlayerTroops(squadList), "Slot opens at 15/16 even with 3 imps + 1 Golem alive")

	freeAll(toFree)
