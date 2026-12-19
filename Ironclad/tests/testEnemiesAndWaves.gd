extends RefCounted

# Unit test suite for Task 7: All 6 Enemies, Frontier Barricades, 4 Navigation Maps & Wave Spawner.

const barricadeScenePath: String = "res://scenes/entities/barricadeUnit.tscn"
const enemyScenePath: String = "res://scenes/entities/enemyUnit.tscn"
const fortressScenePath: String = "res://scenes/entities/fortressCore.tscn"
const troopScenePath: String = "res://scenes/entities/troopUnit.tscn"
const waveSpawnerScriptPath: String = "res://scripts/systems/waveSpawner.gd"
const mapScenePaths: Array[String] = [
	"res://scenes/maps/tutorialMap.tscn",
	"res://scenes/maps/level1_1Map.tscn",
	"res://scenes/maps/level1_2Map.tscn",
	"res://scenes/maps/level1_3Map.tscn"
]

# Mock battle controller capturing reinforcement spawns and enemy projectiles.
class mockBattle extends RefCounted:
	var reinforcements: Array[Dictionary] = []
	var enemyProjectiles: Array[Dictionary] = []

	func spawnReinforcementEnemy(enemyId: String, pos: Vector2) -> void:
		reinforcements.append({"enemyId": enemyId, "pos": pos})

	func spawnEnemyProjectile(cfg: Dictionary) -> void:
		enemyProjectiles.append(cfg)

func runSuite(runner: SceneTree) -> void:
	runner.runTestCase("testFixedArenaSpawnBounds", func(): testFixedArenaSpawnBounds(runner))
	runner.runTestCase("testBarricadeBlockingAndFlyingBypass", func(): testBarricadeBlockingAndFlyingBypass(runner))
	runner.runTestCase("testBossAbilityAndWaveClear", func(): testBossAbilityAndWaveClear(runner))
	runner.runTestCase("testAllFourMapsLoadAndWalkability", func(): testAllFourMapsLoadAndWalkability(runner))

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

func getCatalogNode(runner: SceneTree) -> Node:
	return runner.root.get_node_or_null("gameCatalog")

func freeAll(nodes: Array) -> void:
	for node in nodes:
		if node != null and is_instance_valid(node):
			node.free()

# --- Test Cases ---

func testFixedArenaSpawnBounds(runner: SceneTree) -> void:
	var spawnerScript: Script = loadRequiredScript(runner, waveSpawnerScriptPath)
	if spawnerScript == null:
		return

	var spawner: Node = spawnerScript.new()
	var bounds: Rect2 = Rect2(0.0, 0.0, 1600.0, 900.0)
	var inset: float = 16.0
	spawner.setup(null, bounds)

	var testRng: RandomNumberGenerator = RandomNumberGenerator.new()
	testRng.seed = 424242
	var hints: Array[String] = ["all", "eastWest", "northSouth", "east"]
	var totalChecks: int = 0

	for hint in hints:
		for i in range(30):
			var pt: Vector2 = spawner.getSpawnPointOnBorder(hint, testRng)
			totalChecks += 1
			var insideArena: bool = bounds.has_point(pt)
			runner.assertTrue(insideArena, "spawn point must lie strictly inside 1600x900 for hint=" + hint)

			var onNorth: bool = absf(pt.y - inset) <= 0.1
			var onSouth: bool = absf(pt.y - (bounds.end.y - inset)) <= 0.1
			var onWest: bool = absf(pt.x - inset) <= 0.1
			var onEast: bool = absf(pt.x - (bounds.end.x - inset)) <= 0.1

			if hint == "east":
				runner.assertTrue(onEast, "east hint must spawn on East inset border")
			elif hint == "eastWest":
				runner.assertTrue(onWest or onEast, "eastWest hint must spawn on West or East inset border")
			elif hint == "northSouth":
				runner.assertTrue(onNorth or onSouth, "northSouth hint must spawn on North or South inset border")
			else:
				runner.assertTrue(onNorth or onSouth or onWest or onEast, "all hint must spawn on perimeter inset")

	runner.assertEq(totalChecks, 120, "must sample 120 border spawn points across all 4 hints")
	spawner.free()

func testBarricadeBlockingAndFlyingBypass(runner: SceneTree) -> void:
	var barScene: PackedScene = loadRequiredScene(runner, barricadeScenePath)
	var enemyScene: PackedScene = loadRequiredScene(runner, enemyScenePath)
	var fortScene: PackedScene = loadRequiredScene(runner, fortressScenePath)
	var troopScene: PackedScene = loadRequiredScene(runner, troopScenePath)
	var catalog: Node = getCatalogNode(runner)
	if barScene == null or enemyScene == null or fortScene == null or troopScene == null or catalog == null:
		return

	var toFree: Array = []

	# 1. Fortress at (800, 395) with Wall Spikes level 2 (thorns = 16.0).
	var fortress: Node2D = fortScene.instantiate()
	fortress.global_position = Vector2(800.0, 395.0)
	fortress.configureFromState(1, 0, 2, [], [])
	toFree.append(fortress)

	# 2. Frontier barricade at (1040, 395) starts at 150 HP even via _ready() alone.
	var barricade: Node2D = barScene.instantiate()
	barricade.global_position = Vector2(1040.0, 395.0)
	barricade._ready()
	toFree.append(barricade)
	runner.assertApprox(barricade.health.maxHp, 150.0, 0.01, "barricade maxHp must be 150")
	runner.assertTrue(barricade.isAlive(), "fresh barricade must be alive")

	# 3. Ground goblinRaider halts at barricade, breaks it, then advances to Fortress and takes thorns.
	var goblin: Node2D = enemyScene.instantiate()
	goblin.setup(catalog.getEnemy("goblinRaider"), 1.0, Vector2(1110.0, 395.0))
	toFree.append(goblin)

	var firstRes: Dictionary = goblin.tickEnemy(0.1, fortress, [], [barricade], null)
	runner.assertTrue(bool(firstRes.get("attacked", false)), "goblinRaider within block range attacks barricade")
	runner.assertEq(str(firstRes.get("targetKind", "")), "barricade", "goblinRaider targets barricade first")
	runner.assertTrue(barricade.health.currentHp < 150.0, "barricade HP drops after goblin melee strike")
	runner.assertApprox(fortress.health.currentHp, fortress.health.maxHp, 0.01, "fortress takes zero damage while barricade stands")

	var safetySteps: int = 0
	while barricade.isAlive() and safetySteps < 25:
		goblin.tickEnemy(1.0, fortress, [], [barricade], null)
		safetySteps += 1
	runner.assertTrue(not barricade.isAlive(), "goblinRaider destroys barricade over repeated attacks")
	runner.assertTrue(not barricade.visible, "broken barricade hides cleanly")

	# After barricade breaks, goblin advances to Fortress and melee attack triggers thorns retaliation.
	var goblinHpBeforeFort: float = goblin.health.currentHp
	var fortHit: bool = false
	for i in range(15):
		var stepRes: Dictionary = goblin.tickEnemy(0.5, fortress, [], [barricade], null)
		if bool(stepRes.get("attacked", false)) and str(stepRes.get("targetKind", "")) == "fortress":
			fortHit = true
			break
	runner.assertTrue(fortHit, "goblinRaider proceeds to Fortress after barricade breaks")
	runner.assertTrue(fortress.health.currentHp < fortress.health.maxHp, "Fortress takes damage once barricade breaks")
	runner.assertTrue(goblin.health.currentHp < goblinHpBeforeFort, "Fortress Wall Spikes thorns retaliate on melee goblin")

	# 4. Flying harpyScout is ranged (135px), bypasses alive barricade, and stops at midrange.
	var harpyData: enemyTemplate = catalog.getEnemy("harpyScout")
	runner.assertEq(harpyData.attackMode, "ranged", "harpyScout catalog attackMode must be ranged")
	runner.assertApprox(harpyData.attackRange, 135.0, 0.01, "harpyScout catalog attackRange must be 135.0")
	barricade.resetBarricade()
	runner.assertTrue(barricade.isAlive(), "resetBarricade restores barricade HP and alive state")
	var harpy: Node2D = enemyScene.instantiate()
	harpy.setup(harpyData, 1.0, Vector2(1100.0, 395.0))
	toFree.append(harpy)
	for i in range(10):
		harpy.tickEnemy(0.2, fortress, [], [barricade], null)
	runner.assertApprox(barricade.health.currentHp, 150.0, 0.01, "flying harpyScout deals zero damage to barricade")
	runner.assertTrue(harpy.global_position.x < 1040.0, "flying harpyScout flies right past alive barricade")
	runner.assertTrue(harpy.global_position.x > 920.0, "ranged harpyScout stops at midrange instead of rushing to point-blank 40px")

	# 5. Ranged hexArcher hits Fortress without melee thorns retaliation.
	var archer: Node2D = enemyScene.instantiate()
	archer.setup(catalog.getEnemy("hexArcher"), 1.0, Vector2(1030.0, 395.0))
	toFree.append(archer)
	var archerHpBefore: float = archer.health.currentHp
	var fortHpBeforeArcher: float = fortress.health.currentHp
	var archerRes: Dictionary = archer.tickEnemy(0.1, fortress, [], [], null)
	runner.assertTrue(bool(archerRes.get("attacked", false)), "hexArcher attacks Fortress at range")
	runner.assertEq(str(archerRes.get("targetKind", "")), "fortress", "hexArcher targets Fortress when no defenders/barricades block")
	runner.assertTrue(fortress.health.currentHp < fortHpBeforeArcher, "hexArcher ranged attack damages Fortress")
	runner.assertApprox(archer.health.currentHp, archerHpBefore, 0.01, "hexArcher ranged hit does NOT trigger melee thorns")

	# 5b. Ranged hexArcher & flying harpyScout delegate to battleRef.spawnEnemyProjectile and avoid thorns.
	var projBattle: mockBattle = mockBattle.new()
	var archerDelegated: Node2D = enemyScene.instantiate()
	archerDelegated.setup(catalog.getEnemy("hexArcher"), 1.0, Vector2(1030.0, 395.0))
	toFree.append(archerDelegated)
	archerDelegated.tickEnemy(0.1, fortress, [], [], projBattle)
	runner.assertEq(projBattle.enemyProjectiles.size(), 1, "hexArcher delegates ranged shot via spawnEnemyProjectile")
	runner.assertEq(bool(projBattle.enemyProjectiles[0]["isMelee"]), false, "delegated enemy projectile marks isMelee=false")

	var harpyDelegated: Node2D = enemyScene.instantiate()
	harpyDelegated.setup(catalog.getEnemy("harpyScout"), 1.0, Vector2(900.0, 395.0))
	toFree.append(harpyDelegated)
	var harpyDelegatedHpBefore: float = harpyDelegated.health.currentHp
	harpyDelegated.tickEnemy(0.1, fortress, [], [], projBattle)
	runner.assertEq(projBattle.enemyProjectiles.size(), 2, "harpyScout delegates ranged shot via spawnEnemyProjectile")
	runner.assertEq(str(projBattle.enemyProjectiles[1]["enemyId"]), "harpyScout", "delegated projectile identifies harpyScout")
	runner.assertEq(bool(projBattle.enemyProjectiles[1]["isMelee"]), false, "delegated harpyScout projectile marks isMelee=false")
	runner.assertApprox(harpyDelegated.health.currentHp, harpyDelegatedHpBefore, 0.01, "delegated harpyScout shot takes no melee thorns")

	var harpyDirect: Node2D = enemyScene.instantiate()
	harpyDirect.setup(catalog.getEnemy("harpyScout"), 1.0, Vector2(900.0, 395.0))
	toFree.append(harpyDirect)
	var harpyDirectHpBefore: float = harpyDirect.health.currentHp
	var fortHpBeforeHarpy: float = fortress.health.currentHp
	var harpyDirectRes: Dictionary = harpyDirect.tickEnemy(0.1, fortress, [], [], null)
	runner.assertTrue(bool(harpyDirectRes.get("attacked", false)), "harpyScout attacks Fortress directly when no battleRef")
	runner.assertEq(str(harpyDirectRes.get("targetKind", "")), "fortress", "harpyScout targets Fortress directly")
	runner.assertTrue(fortress.health.currentHp < fortHpBeforeHarpy, "harpyScout direct ranged attack damages Fortress")
	runner.assertApprox(harpyDirect.health.currentHp, harpyDirectHpBefore, 0.01, "harpyScout direct ranged hit does NOT trigger melee thorns")

	# 6. Shield Tank taunt override pulls enemy away from closer non-taunting defender.
	var warrior: Node2D = troopScene.instantiate()
	warrior.setup(catalog.getTroop("warriorTroop"), Vector2(1050.0, 395.0))
	toFree.append(warrior)
	var warriorHpBefore: float = warrior.health.currentHp
	var tank: Node2D = troopScene.instantiate()
	tank.setup(catalog.getTroop("tankTroop"), Vector2(1200.0, 395.0))
	toFree.append(tank)
	var wolf: Node2D = enemyScene.instantiate()
	wolf.setup(catalog.getEnemy("direWolf"), 1.0, Vector2(1100.0, 395.0))
	toFree.append(wolf)
	wolf.tickEnemy(0.2, fortress, [warrior, tank], [barricade], null)
	runner.assertTrue(wolf.global_position.x > 1100.0, "taunted direWolf pulls toward Shield Tank (100px) over closer warrior (50px)")
	runner.assertApprox(warrior.health.currentHp, warriorHpBefore, 0.01, "closer non-taunting warrior is ignored while taunted")

	freeAll(toFree)

func testBossAbilityAndWaveClear(runner: SceneTree) -> void:
	var enemyScene: PackedScene = loadRequiredScene(runner, enemyScenePath)
	var troopScene: PackedScene = loadRequiredScene(runner, troopScenePath)
	var fortScene: PackedScene = loadRequiredScene(runner, fortressScenePath)
	var spawnerScript: Script = loadRequiredScript(runner, waveSpawnerScriptPath)
	var catalog: Node = getCatalogNode(runner)
	if enemyScene == null or troopScene == null or fortScene == null or spawnerScript == null or catalog == null:
		return

	var toFree: Array = []
	var bossData: enemyTemplate = catalog.getEnemy("ironRamBoss")
	var boss: Node2D = enemyScene.instantiate()
	boss.setup(bossData, 1.0, Vector2(1100.0, 395.0))
	toFree.append(boss)

	var fortress: Node2D = fortScene.instantiate()
	fortress.global_position = Vector2(800.0, 395.0)
	fortress.configureFromState(1, 0, 0, [], [])
	toFree.append(fortress)

	var nearDef: Node2D = troopScene.instantiate()
	nearDef.setup(catalog.getTroop("tankTroop"), Vector2(1180.0, 395.0))
	toFree.append(nearDef)

	var farDef: Node2D = troopScene.instantiate()
	farDef.setup(catalog.getTroop("warriorTroop"), Vector2(1320.0, 395.0))
	toFree.append(farDef)

	var nearHpBefore: float = nearDef.health.currentHp
	var farHpBefore: float = farDef.health.currentHp
	var battle: mockBattle = mockBattle.new()

	var preRes: Dictionary = boss.tickEnemy(0.2, fortress, [nearDef, farDef], [], battle)
	runner.assertTrue(not bool(preRes.get("bossSlam", false)), "boss does not slam before cooldown elapses")

	var slamRes: Dictionary = boss.tickEnemy(bossData.bossAbilityCooldown, fortress, [nearDef, farDef], [], battle)
	runner.assertTrue(bool(slamRes.get("bossSlam", false)), "ironRamBoss fires ramSlamSummon on cooldown")
	runner.assertEq(int(slamRes.get("summonedCount", 0)), 2, "ironRamBoss summons 2 goblinRaider reinforcements")
	runner.assertEq(battle.reinforcements.size(), 2, "mock battle receives 2 reinforcement spawn calls")
	runner.assertEq(str(battle.reinforcements[0]["enemyId"]), "goblinRaider", "summoned reinforcement #1 is goblinRaider")
	runner.assertEq(str(battle.reinforcements[1]["enemyId"]), "goblinRaider", "summoned reinforcement #2 is goblinRaider")
	runner.assertTrue(nearDef.health.currentHp < nearHpBefore, "defender inside 120px takes Ground Slam damage")
	runner.assertApprox(farDef.health.currentHp, farHpBefore, 0.01, "defender outside 120px avoids Ground Slam damage")

	# Wave spawner full level1_3 lifecycle test.
	var level1_3: levelTemplate = catalog.getLevel("level1_3")
	var spawner: Node = spawnerScript.new()
	spawner.setup(level1_3, Rect2(0.0, 0.0, 1600.0, 900.0))

	var spawnedEvents: Array[Dictionary] = []
	var seenWaves: Dictionary = {}
	var expectedRegular: int = 0
	for w in level1_3.waves:
		expectedRegular += w.spawnCount

	var spawnCb: Callable = func(enemyId: String, pos: Vector2, scaleMult: float, isBossFlag: bool) -> void:
		spawnedEvents.append({"id": enemyId, "pos": pos, "scale": scaleMult, "isBoss": isBossFlag})

	var ticks: int = 0
	var sawVictory: bool = false
	var sawBossTickFlag: bool = false
	while ticks < 400 and not sawVictory:
		ticks += 1
		var res: Dictionary = spawner.tick(0.5, 0, spawnCb)
		seenWaves[int(res.get("waveNumber", 0))] = true
		if bool(res.get("spawnedBoss", false)):
			sawBossTickFlag = true
		if bool(res.get("victory", false)):
			sawVictory = true

	var bossEvents: Array[Dictionary] = []
	for ev in spawnedEvents:
		if bool(ev.get("isBoss", false)):
			bossEvents.append(ev)

	runner.assertTrue(sawVictory, "waveSpawner reaches victory after all level1_3 waves and 0 active enemies")
	runner.assertTrue(sawBossTickFlag, "waveSpawner tick returns spawnedBoss=true on wave 5")
	runner.assertEq(bossEvents.size(), 1, "level1_3 spawns ironRamBoss once on wave 5")
	if bossEvents.size() == 1:
		runner.assertEq(str(bossEvents[0]["id"]), "ironRamBoss", "wave 5 boss id must be ironRamBoss")
	runner.assertEq(spawnedEvents.size(), expectedRegular + 1, "level1_3 spawns all regular enemies plus 1 boss")
	runner.assertEq(seenWaves.size(), 5, "waveSpawner progresses through all 5 waves of level1_3")
	runner.assertTrue(not spawner.isAllWavesCleared(1), "isAllWavesCleared(1) must be false while boss/enemy remains alive")
	runner.assertTrue(spawner.isAllWavesCleared(0), "isAllWavesCleared(0) must be true when all spawned and 0 active")

	# Smoke-verify all 6 catalog enemies instantiate and scale cleanly via setup().
	var allEnemyIds: Array[String] = ["goblinRaider", "direWolf", "armoredOrc", "hexArcher", "harpyScout", "ironRamBoss"]
	for eId in allEnemyIds:
		var eData: enemyTemplate = catalog.getEnemy(eId)
		var unit: Node2D = enemyScene.instantiate()
		unit.setup(eData, 1.5, Vector2(900.0, 400.0))
		toFree.append(unit)
		runner.assertApprox(unit.health.maxHp, eData.maxHp * 1.5, 0.01, eId + " HP scales by waveScale")
		runner.assertApprox(unit.scaledAttackDamage, eData.attackDamage * 1.25, 0.01, eId + " damage scales gently")
		runner.assertEq(unit.isFlyingUnit(), eData.isFlying, eId + " isFlyingUnit matches catalog")
		runner.assertEq(unit.isBossUnit(), eData.isBoss, eId + " isBossUnit matches catalog")

	spawner.free()
	freeAll(toFree)

func testAllFourMapsLoadAndWalkability(runner: SceneTree) -> void:
	var loadedMaps: Array = []

	for path in mapScenePaths:
		var mapScene: PackedScene = loadRequiredScene(runner, path)
		if mapScene == null:
			continue
		var mapNode: Node2D = mapScene.instantiate()
		loadedMaps.append(mapNode)
		runner.assertEq(mapNode.fortressSpawnPos, Vector2(800.0, 395.0), path + " fortressSpawnPos must be (800, 395)")
		runner.assertEq(mapNode.arenaRect, Rect2(0.0, 0.0, 1600.0, 900.0), path + " arenaRect must be 1600x900")
		var bars: Array[Vector2] = mapNode.getBarricadeSpawnPositions()
		if path.ends_with("tutorialMap.tscn"):
			runner.assertEq(bars.size(), 1, "tutorialMap must have 1 frontier barricade")
			runner.assertEq(bars[0], Vector2(1040.0, 395.0), "tutorialMap barricade must sit at (1040, 395)")
			runner.assertEq(mapNode.obstacleRects.size(), 0, "tutorialMap must have 0 rock bottlenecks")
		else:
			runner.assertEq(bars.size(), 4, path + " must have 4 frontier barricades")
		for bp in bars:
			runner.assertTrue(mapNode.isPointWalkable(bp), path + " barricade position must be walkable: " + str(bp))

		if path.ends_with("level1_2Map.tscn"):
			runner.assertTrue(mapNode.obstacleRects.size() > 0, "level1_2Map must define obstacleRects for bottlenecks")
			var navRegion: NavigationRegion2D = mapNode.get_node_or_null("navRegion") as NavigationRegion2D
			runner.assertTrue(navRegion != null, "level1_2Map must include a navRegion NavigationRegion2D")
			if navRegion != null:
				mapNode.rebuildNavigation()
				runner.assertTrue(navRegion.navigation_polygon != null, "level1_2Map navRegion must have a baked NavigationPolygon")
				if navRegion.navigation_polygon != null:
					runner.assertTrue(navRegion.navigation_polygon.get_polygon_count() > 0, "level1_2Map baked nav polygon must have walkable polygons")

			# Drop inside the North ridge obstacle (spans X: 440..1160, Y: 100..220), overlapping deploy ring (800,395) r=205..245.
			var center: Vector2 = mapNode.fortressSpawnPos
			var deployRad: float = 225.0
			var innerRad: float = 82.0
			var blockedDrop: Vector2 = Vector2(800.0, 200.0)
			runner.assertTrue(not mapNode.isPointWalkable(blockedDrop), "test point inside level1_2 ridge must be unwalkable")
			var clampedPt: Vector2 = mapNode.clampToWalkableDeployZone(blockedDrop, center, deployRad, innerRad)
			runner.assertTrue(mapNode.isPointWalkable(clampedPt), "clampToWalkableDeployZone must move blocked drop onto walkable ground")
			var distFromCenter: float = clampedPt.distance_to(center)
			runner.assertTrue(distFromCenter >= innerRad - 0.1 and distFromCenter <= deployRad + 0.1, "clamped drop must stay inside [innerMinRadius, deployRadius]")

	freeAll(loadedMaps)
