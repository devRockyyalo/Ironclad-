extends SceneTree

# Full live-SceneTree playthrough soak test (with real process_frame yields so queue_free()
# flushes every frame, reproducing mid-flight freed-instance crashes and full-game bugs).

const tempSavePath: String = "user://ironclad_playthrough_soak_save.json"

var passedCount: int = 0
var failedCount: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("runAllPlaythroughs")

func assertTrue(condition: bool, label: String) -> void:
	if condition:
		passedCount += 1
	else:
		failedCount += 1
		failures.append(label)
		push_error("[SOAK FAIL] %s" % label)

func assertEq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passedCount += 1
	else:
		failedCount += 1
		var msg: String = "%s | expected: %s, actual: %s" % [label, str(expected), str(actual)]
		failures.append(msg)
		push_error("[SOAK FAIL] %s" % msg)

func runAllPlaythroughs() -> void:
	print("=== Ironclad Full Playthrough Soak Test (Real Frame Queue-Free) ===")
	var saveNode: Node = root.get_node_or_null("saveManager")
	var origSavePath: String = str(saveNode.savePath) if saveNode != null else ""
	if saveNode != null:
		saveNode.savePath = tempSavePath
		saveNode.resetSave(false)

	# 1. Exact reproduction of Rock's reported bug: homing projectile whose target is queue_free()d mid-flight.
	await testFreedTargetProjectileRepro()

	# 2. Enemy projectile whose target troop OR firing enemy is queue_free()d mid-flight.
	await testFreedEnemyProjectileRepro()

	# 3. Summoner imp/golem queue_free() lifecycle + Hero respawn with Hero Hall.
	await testSummonerFreeAndHeroRespawn()

	# 4. Full MainMenu -> Tutorial -> FortressHub -> Upgrade -> Playthroughs of 1-1, 1-2, 1-3!
	await testFullCampaignPlaythroughs(saveNode)

	# 5. Defeat -> Retry -> Pause/Resume -> Instant Buff Spells (turretOverclock + battleEnrage)!
	await testDefeatRetryPauseAndBuffSpells(saveNode)

	# 6. Realistic Fresh-Save End-to-End Playthrough (NO SANDBOX): real input events, Hub purchase, Tier 1 level1_1, Settings & Reset!
	await testFreshSaveRealInputEndToEnd(saveNode)

	# Cleanup isolated save file.
	if saveNode != null:
		saveNode.savePath = origSavePath
		saveNode.resetSave(false)
	if FileAccess.file_exists(tempSavePath):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tempSavePath))

	print("-----------------------------------------------------------------")
	print("Soak Summary: %d passed, %d failed" % [passedCount, failedCount])
	if failedCount > 0:
		for f in failures:
			print("  FAILURE: %s" % f)
		quit(1)
	else:
		print("ALL PLAYTHROUGH SOAK TESTS PASSED")
		quit(0)

# --- 1. Direct Repro: Player Homing Projectile Whose Target Is Freed Mid-Flight ---

func testFreedTargetProjectileRepro() -> void:
	print("  Running: testFreedTargetProjectileRepro")
	var container: Node2D = Node2D.new()
	root.add_child(container)

	var enemyScene: PackedScene = load("res://scenes/entities/enemyUnit.tscn")
	var projScene: PackedScene = load("res://scenes/entities/projectileUnit.tscn")
	var catalog: Node = root.get_node("gameCatalog")

	var foe: enemyUnit = enemyScene.instantiate() as enemyUnit
	container.add_child(foe)
	foe.setup(catalog.getEnemy("goblinRaider"), 1.0, Vector2(1050.0, 395.0))

	var proj: projectileUnit = projScene.instantiate() as projectileUnit
	container.add_child(proj)
	proj.activate({
		"turretId": "archerTower",
		"startPos": Vector2(800.0, 395.0),
		"targetPos": foe.global_position,
		"target": foe,
		"speed": 420.0,
		"damage": 20.0,
		"damageMult": 1.0,
		"splashRadius": 0.0,
		"pierceCount": 1,
		"canHitFlying": true
	})

	# Fly halfway, then kill and queue_free() target and flush a real frame!
	proj.tickProjectile(0.2, [foe], {})
	foe.queue_free()
	await process_frame
	await process_frame

	assertTrue(not is_instance_valid(foe), "Repro setup: enemy must actually be freed before projectile arrives")

	# Finish flight into resolveImpactAt with freed target in projectileConfig!
	var finished: bool = false
	for _i in range(20):
		finished = proj.tickProjectile(0.1, [], {})
		if finished:
			break
	assertTrue(finished, "Homing projectile with freed target must finish cleanly without crash")

	# Also verify direct static resolveImpactAt() and activate() with already-freed target & ownerHero.
	var deadCfg: Dictionary = {
		"turretId": "archerTower",
		"startPos": Vector2(800.0, 395.0),
		"targetPos": Vector2(1050.0, 395.0),
		"target": foe,
		"ownerHero": foe,
		"speed": 420.0,
		"damage": 20.0,
		"damageMult": 1.0,
		"splashRadius": 0.0,
		"pierceCount": 1,
		"canHitFlying": true
	}
	var directHits: Array = projectileUnit.resolveImpactAt(deadCfg, Vector2(1050.0, 395.0), [], {})
	assertEq(directHits.size(), 0, "Direct resolveImpactAt with freed target must return [] cleanly")
	proj.activate(deadCfg)
	assertTrue(proj.targetNode == null, "activate() with freed target must sanitize targetNode to null")
	proj.deactivate()

	container.queue_free()
	await process_frame

# --- 2. Direct Repro: Enemy Projectile With Freed Target Troop & Freed Attacker ---

func testFreedEnemyProjectileRepro() -> void:
	print("  Running: testFreedEnemyProjectileRepro")
	var bm: battleManager = battleManager.new()
	root.add_child(bm)
	bm.startBattle("level1_2")
	bm.energy = 100.0
	bm.deployTroop("warriorTroop", Vector2(920.0, 395.0))
	await process_frame

	assertTrue(bm.playerTroops.size() > 0, "Should deploy warrior troop for enemy projectile repro")
	var victim: troopUnit = bm.playerTroops[0]
	var catalog: Node = root.get_node("gameCatalog")
	var shooterScene: PackedScene = load("res://scenes/entities/enemyUnit.tscn")
	var shooter: enemyUnit = shooterScene.instantiate() as enemyUnit
	bm.unitLayer.add_child(shooter)
	shooter.setup(catalog.getEnemy("harpyScout"), 1.0, Vector2(1250.0, 395.0))
	bm.enemies.append(shooter)

	bm.spawnEnemyProjectile({
		"startPos": shooter.global_position,
		"targetPos": victim.global_position,
		"target": victim,
		"targetKind": "defender",
		"damage": 15.0,
		"speed": 300.0,
		"attacker": shooter
	})
	# Also fire a shot at the fortress from shooter, then free BOTH shooter and victim!
	bm.spawnEnemyProjectile({
		"startPos": shooter.global_position,
		"targetPos": bm.fortress.global_position,
		"target": bm.fortress,
		"targetKind": "fortress",
		"damage": 10.0,
		"speed": 300.0,
		"attacker": shooter
	})

	victim.health.applyDamage(9999.0)
	shooter.health.applyDamage(9999.0)
	bm.collectRewardsAndPruneUnits()
	await process_frame
	await process_frame

	assertTrue(not is_instance_valid(victim), "Victim troop must be freed")
	assertTrue(not is_instance_valid(shooter), "Shooter enemy must be freed")

	for _i in range(35):
		bm.tickBattle(0.1)
	assertTrue(bm.enemyProjectiles.is_empty(), "Enemy projectiles with freed target/attacker must settle cleanly")

	bm.queue_free()
	await process_frame

# --- 3. Summoner Minions / Golem Freed Mid-Run + Hero Hall Respawn ---

func testSummonerFreeAndHeroRespawn() -> void:
	print("  Running: testSummonerFreeAndHeroRespawn")
	var saveNode: Node = root.get_node("saveManager")
	saveNode.resetSave(false)
	saveNode.setSandboxUnlockAll(true)
	saveNode.fortressTier = 3
	saveNode.slottedFacilities.assign(["heroHallFacility", "barracksFacility", "shrineFacility"])
	saveNode.facilityLevels["heroHallFacility"] = 3
	saveNode.setEquippedHero("summonerHero")

	var bm: battleManager = battleManager.new()
	root.add_child(bm)
	bm.startBattle("level1_3", saveNode)
	await process_frame

	# Cast Summon Minion x3 and Colossal Golem, then kill them and flush queue_free()!
	for _k in range(3):
		bm.hero.skillCooldownRemaining = 0.0
		bm.triggerHeroBasicSkill()
	bm.hero.ultimateCharge = 100.0
	bm.triggerHeroUltimate()
	assertEq(bm.hero.getActiveMinionCount(), 3, "Summoner should have 3 active imps")
	assertTrue(bm.hero.hasActiveGolem(), "Summoner should have 1 active golem")

	for s in bm.summons:
		if s != null and is_instance_valid(s):
			s.health.applyDamage(9999.0)
	bm.collectRewardsAndPruneUnits()
	await process_frame
	await process_frame

	assertEq(bm.hero.getActiveMinionCount(), 0, "Summoner imp count must recover cleanly after queue_free()")
	assertTrue(not bm.hero.hasActiveGolem(), "Summoner golem check must recover cleanly after queue_free()")

	# Check Hero death via enemy attack respects Hero Hall respawn reduction!
	var mods: Dictionary = bm.getCombinedMods()
	var expectedRespawn: float = bm.hero.template.respawnTime * float(mods.get("heroRespawnMult", 1.0))
	# Ensure hero caches Hero Hall respawn multiplier via one tick before taking lethal enemy damage.
	bm.tickBattle(0.05)
	var catalog: Node = root.get_node("gameCatalog")
	var bruteScene: PackedScene = load("res://scenes/entities/enemyUnit.tscn")
	var brute: enemyUnit = bruteScene.instantiate() as enemyUnit
	bm.unitLayer.add_child(brute)
	brute.setup(catalog.getEnemy("ironRamBoss"), 10.0, bm.hero.global_position + Vector2(20.0, 0.0))
	bm.enemies.append(brute)
	bm.hero.health.currentHp = 1.0
	bm.tickBattle(0.1)
	assertTrue(bm.hero.isRespawning, "Hero must enter respawn state after lethal boss hit")
	assertTrue(bm.hero.respawnTimer <= expectedRespawn + 0.2, "Hero respawn after enemy kill must respect Hero Hall respawn reduction (actual %.2f vs expected %.2f)" % [bm.hero.respawnTimer, expectedRespawn])

	bm.queue_free()
	saveNode.setSandboxUnlockAll(false)
	await process_frame

# --- 4. Full Playthroughs of Tutorial, Level 1-1, Level 1-2, and Level 1-3 ---

func testFullCampaignPlaythroughs(saveNode: Node) -> void:
	# 4A: MainMenu -> Tutorial -> Skip -> Hub
	print("  Running: 4A MainMenu & Tutorial Playthrough")
	saveNode.resetSave(false)
	var menuScene: PackedScene = load("res://scenes/ui/mainMenu.tscn")
	var menu: mainMenuUi = menuScene.instantiate() as mainMenuUi
	root.add_child(menu)
	await process_frame
	var route: Dictionary = menu.resolvePlayRoute(saveNode)
	assertEq(str(route["levelId"]), "tutorialLevel", "Fresh save routes to tutorialLevel")
	menu.queue_free()
	await process_frame

	await playSingleLevelToFinish("tutorialLevel", saveNode, "knightHero", false, true)

	# 4B: Level 1-1 (Tier 1, Knight, Starter Loadout + Frost/Flame turrets)
	print("  Running: 4B Level 1-1 Full Playthrough (Knight)")
	saveNode.setSandboxUnlockAll(true)
	saveNode.fortressTier = 1
	saveNode.turretPads.assign(["archerTower", "cannonTower", "frostSpire", "flameBrazier"])
	saveNode.slottedFacilities.assign(["barracksFacility"])
	saveNode.setEquippedHero("knightHero")
	var troops1: Array[String] = ["warriorTroop", "archerTroop", "spearmanTroop"]
	var spells1: Array[String] = ["fireNova", "fortressDefense"]
	saveNode.setEquippedTroops(troops1)
	saveNode.setEquippedSpells(spells1)
	await playSingleLevelToFinish("level1_1", saveNode, "knightHero", true, false)

	# 4C: Level 1-2 (Tier 2, Archer Hero, Bottlenecks + Harpies + Hex Archers)
	print("  Running: 4C Level 1-2 Full Playthrough (Archer)")
	saveNode.fortressTier = 2
	saveNode.wallReinforceLevel = 2
	saveNode.wallSpikesLevel = 2
	saveNode.turretPads.assign(["archerTower", "cannonTower", "frostSpire", "lightningCoil", "ballistaTower", "flameBrazier"])
	saveNode.slottedFacilities.assign(["forgeFacility", "obeliskFacility"])
	saveNode.facilityLevels["forgeFacility"] = 2
	saveNode.facilityLevels["obeliskFacility"] = 2
	saveNode.setEquippedHero("archerHero")
	var troops2: Array[String] = ["healerTroop", "gunmanTroop", "tankTroop"]
	var spells2: Array[String] = ["frostBlast", "arrowShower"]
	saveNode.setEquippedTroops(troops2)
	saveNode.setEquippedSpells(spells2)
	await playSingleLevelToFinish("level1_2", saveNode, "archerHero", true, false)

	# 4D: Level 1-3 (Tier 3 Iron Citadel, Summoner Hero, Iron Ram Boss!)
	print("  Running: 4D Level 1-3 Full Playthrough (Summoner vs Iron Ram Boss)")
	saveNode.fortressTier = 3
	saveNode.wallReinforceLevel = 3
	saveNode.wallSpikesLevel = 3
	saveNode.turretPads.assign(["archerTower", "cannonTower", "frostSpire", "flameBrazier", "lightningCoil", "ballistaTower", "mortarTower", "bannerTower"])
	saveNode.slottedFacilities.assign(["barracksFacility", "shrineFacility", "heroHallFacility"])
	saveNode.facilityLevels["barracksFacility"] = 3
	saveNode.facilityLevels["shrineFacility"] = 3
	saveNode.facilityLevels["heroHallFacility"] = 3
	saveNode.setEquippedHero("summonerHero")
	var troops3: Array[String] = ["mageTroop", "drakeTroop", "tankTroop"]
	var spells3: Array[String] = ["meteorSpell", "divineBlessing"]
	saveNode.setEquippedTroops(troops3)
	saveNode.setEquippedSpells(spells3)
	await playSingleLevelToFinish("level1_3", saveNode, "summonerHero", false, false)

	# 4E: Also exercise remaining 2 instant spells (turretOverclock + battleEnrage) & Fortress Hub tabs!
	print("  Running: 4E Fortress Hub Full Tab Exercise")
	var hubScene: PackedScene = load("res://scenes/ui/fortressHub.tscn")
	var hub: fortressHubUi = hubScene.instantiate() as fortressHubUi
	root.add_child(hub)
	await process_frame
	hub.selectTab(0)
	await process_frame
	hub.selectTab(1)
	await process_frame
	hub.selectTab(2)
	await process_frame
	assertTrue(hub.previewFortress != null and hub.previewFortress.tierLevel == 3, "Hub preview renders Tier 3 Iron Citadel cleanly")
	hub.queue_free()
	await process_frame

func playSingleLevelToFinish(levelId: String, saveNode: Node, heroId: String, testManualMode: bool, driveTutorial: bool) -> void:
	battleSceneController.pendingLevelId = levelId
	var battleScene: PackedScene = load("res://scenes/battle/battleScene.tscn")
	var scene: battleSceneController = battleScene.instantiate() as battleSceneController
	root.add_child(scene)
	await process_frame

	var bm: battleManager = scene.battle
	assertTrue(bm != null and bm.battleState == "playing", "%s: battleScene started playing" % levelId)
	if testManualMode:
		scene.onHeroModeToggled()
	bm.speedScale = 2.0

	var steps: int = 0
	var maxSteps: int = 1600
	var levelUpsPicked: int = 0
	var spellsCast: int = 0
	var troopsDeployed: int = 0
	var heroSkillsUsed: int = 0
	var heroUltsUsed: int = 0
	var sawBoss: bool = false

	while steps < maxSteps and bm.battleState != "victory" and bm.battleState != "defeat":
		steps += 1
		if bm.battleState == "levelup":
			if not bm.pendingUpgradeChoices.is_empty():
				scene.onUpgradeCardChosen(bm.pendingUpgradeChoices[0])
				levelUpsPicked += 1
		elif bm.battleState == "playing":
			if bool(bm.getHudSnapshot().get("hasActiveBoss", false)):
				sawBoss = true
			# Simulate player deploying troops, casting spells, moving hero, firing skills/ults!
			if steps % 18 == 0 and bm.canSpawnPlayerTroop():
				var tid: String = saveNode.equippedTroops[steps % saveNode.equippedTroops.size()]
				var angle: float = float(steps) * 0.7
				var dropPos: Vector2 = bm.fortress.global_position + Vector2(cos(angle), sin(angle)) * 150.0
				if bm.deployTroop(tid, dropPos):
					troopsDeployed += 1
					if driveTutorial and scene.hud.tutorialUi.isActive:
						scene.hud.tutorialUi.notifyAction("deployTroop")
			if steps % 25 == 0 and not bm.enemies.is_empty():
				var sid: String = saveNode.equippedSpells[(steps / 25) % saveNode.equippedSpells.size()]
				var targetFoe: enemyUnit = bm.enemies[0]
				if targetFoe != null and is_instance_valid(targetFoe):
					if bm.castSpellAt(sid, targetFoe.global_position):
						spellsCast += 1
						if driveTutorial and scene.hud.tutorialUi.isActive:
							scene.hud.tutorialUi.notifyAction("castSpell")
			if steps % 30 == 0:
				if bm.triggerHeroBasicSkill():
					heroSkillsUsed += 1
					if driveTutorial and scene.hud.tutorialUi.isActive:
						scene.hud.tutorialUi.notifyAction("commandOrToggleHero")
			if bm.hero != null and bm.hero.isUltimateReady():
				if bm.triggerHeroUltimate():
					heroUltsUsed += 1
			if testManualMode:
				var orbitDir: Vector2 = Vector2(cos(float(steps) * 0.08), sin(float(steps) * 0.08))
				bm.tickBattle(0.08, orbitDir)
			else:
				if steps % 40 == 0 and not bm.enemies.is_empty():
					var rallyTarget: enemyUnit = bm.enemies[0]
					if rallyTarget != null and is_instance_valid(rallyTarget):
						bm.commandHeroRally(rallyTarget.global_position)
				bm.tickBattle(0.08, Vector2.ZERO)

			if driveTutorial and scene.hud.tutorialUi.isActive:
				scene.hud.tutorialUi.tickTutorial(0.16)
			scene.syncHud()

		# Yield a real engine frame every 2 simulation ticks so queue_free() actually destroys dead nodes!
		if steps % 2 == 0:
			await process_frame

	print("    [%s | %s] ended=%s in %d ticks | kills=%d, lvUps=%d, troops=%d, spells=%d, skills=%d, ults=%d, fortHP=%.0f/%.0f" % [
		levelId, heroId, bm.battleState, steps, bm.kills, levelUpsPicked, troopsDeployed, spellsCast, heroSkillsUsed, heroUltsUsed, bm.fortress.health.currentHp, bm.fortress.health.maxHp
	])
	assertTrue(bm.battleState == "victory" or bm.battleState == "defeat", "%s must terminate cleanly (not stall at %s)" % [levelId, bm.battleState])
	assertTrue(bm.kills > 0, "%s must kill enemies during playthrough" % levelId)
	if levelId == "level1_3":
		assertTrue(sawBoss, "Level 1-3 playthrough must spawn and encounter ironRamBoss")
	if levelId == "tutorialLevel" and bm.battleState == "victory":
		assertTrue(saveNode.tutorialCompleted, "Winning tutorialLevel must mark tutorialCompleted = true")

	scene.queue_free()
	await process_frame
	await process_frame

# --- 5. Defeat -> Retry -> Pause/Resume -> Remaining Buff Spells ---

func testDefeatRetryPauseAndBuffSpells(saveNode: Node) -> void:
	print("  Running: 5 Defeat, Retry, Pause/Resume & Remaining Buff Spells")
	saveNode.setSandboxUnlockAll(true)
	saveNode.fortressTier = 1
	saveNode.turretPads.assign(["archerTower", "cannonTower", "archerTower", "cannonTower"])
	saveNode.slottedFacilities.assign(["barracksFacility"])
	var buffSpells: Array[String] = ["turretOverclock", "battleEnrage"]
	saveNode.setEquippedSpells(buffSpells)

	battleSceneController.pendingLevelId = "level1_1"
	var battleScene: PackedScene = load("res://scenes/battle/battleScene.tscn")
	var scene: battleSceneController = battleScene.instantiate() as battleSceneController
	root.add_child(scene)
	await process_frame

	# Cast both instant buff spells via dragController tap + verify pause/resume + retry.
	assertTrue(scene.dragCtrl.beginCardDrag("spell", "turretOverclock", 1, Vector2(640.0, 660.0)), "turretOverclock instant tap succeeds")
	assertTrue(scene.dragCtrl.beginCardDrag("spell", "battleEnrage", 1, Vector2(740.0, 660.0)), "battleEnrage instant tap succeeds")

	scene.onPauseRequested()
	assertEq(scene.battle.battleState, "paused", "Pause transitions battleState to paused")
	scene.onResumeRequested()
	assertEq(scene.battle.battleState, "playing", "Resume restores battleState to playing")

	# Force fortress death to verify clean Defeat -> Retry recovery with floating texts & projectiles active.
	scene.battle.fortress.applyHit(99999.0, null, false)
	scene.battle.tickBattle(0.05)
	await process_frame
	assertEq(scene.battle.battleState, "defeat", "Lethal fortress damage triggers defeat state")

	scene.onRetryRequested()
	await process_frame
	assertEq(scene.battle.battleState, "playing", "Retry cleanly restarts battle into playing state")
	assertEq(scene.battle.fortress.health.currentHp, scene.battle.fortress.health.maxHp, "Retry restores full Fortress HP")
	assertEq(scene.hud.floatingItems.size(), 0, "Retry clears stale floating text labels")

	scene.queue_free()
	saveNode.setSandboxUnlockAll(false)
	await process_frame
	await process_frame

# --- 6. Realistic Fresh-Save Playthrough (No Sandbox) + Real Mouse/Touch Input + Hub & Settings ---

func testFreshSaveRealInputEndToEnd(saveNode: Node) -> void:
	print("  Running: 6 Realistic Fresh-Save Real-Input Playthrough (No Sandbox)")
	saveNode.resetSave(true)
	assertEq(saveNode.gold, 0, "Fresh save starts with 0 gold")
	assertTrue(not saveNode.sandboxUnlockAll, "Fresh save has Sandbox OFF")

	# 6A. Tutorial via real mouse drag-and-drop & HUD inputs through battleSceneController.handleInputEvent().
	battleSceneController.pendingLevelId = "tutorialLevel"
	var battleScene: PackedScene = load("res://scenes/battle/battleScene.tscn")
	var tutScene: battleSceneController = battleScene.instantiate() as battleSceneController
	root.add_child(tutScene)
	await process_frame
	await process_frame

	# Advance observeTurrets step (3.5s) then drag Warrior troop card into Deploy Ring via real mouse events!
	for _obs in range(25):
		tutScene.battle.tickBattle(0.16)
		tutScene.hud.tutorialUi.tickTutorial(0.16)
		tutScene.syncHud()
	assertEq(tutScene.hud.tutorialUi.getCurrentStepId(), "deployTroop", "Tutorial auto-advances from observeTurrets to deployTroop")

	var troopCardRect: Rect2 = findCardRect(tutScene.hud, "troop", "warriorTroop")
	assertTrue(troopCardRect.size.x > 10.0, "Warrior hotbar card must have valid global rect")

	# First verify drag-back-onto-hotbar cancels without spending Energy.
	var energyBeforeCancel: float = tutScene.battle.energy
	var pressCancel: InputEventMouseButton = makeMouseButton(troopCardRect.get_center(), true)
	var moveCancel: InputEventMouseMotion = makeMouseMotion(troopCardRect.get_center() + Vector2(20.0, 5.0))
	var releaseCancel: InputEventMouseButton = makeMouseButton(troopCardRect.get_center() + Vector2(20.0, 5.0), false)
	assertTrue(tutScene.handleInputEvent(pressCancel), "Press on Warrior card begins drag")
	assertTrue(tutScene.handleInputEvent(moveCancel), "Move over hotbar updates drag")
	assertTrue(tutScene.handleInputEvent(releaseCancel), "Release over hotbar cancels drag cleanly")
	assertTrue(absf(tutScene.battle.energy - energyBeforeCancel) < 0.01, "Canceled troop drag must not spend Energy")

	# Now perform real drag-drop into the Deploy Ring (slightly right of screen center).
	var deployScreenPt: Vector2 = tutScene.worldToScreen(tutScene.battle.fortress.global_position + Vector2(140.0, 0.0))
	assertTrue(tutScene.handleInputEvent(makeMouseButton(troopCardRect.get_center(), true)), "Press on Warrior card starts real deploy drag")
	assertTrue(tutScene.handleInputEvent(makeMouseMotion(deployScreenPt)), "Move to deploy ring updates drag")
	assertTrue(tutScene.handleInputEvent(makeMouseButton(deployScreenPt, false)), "Release in deploy ring deploys Warrior squad")
	assertTrue(tutScene.battle.playerTroops.size() >= 2, "Real mouse drag deployed 2-unit Warrior squad")
	assertEq(tutScene.hud.tutorialUi.getCurrentStepId(), "castSpell", "Real mouse troop drag advances tutorial to castSpell")

	# Tap instant buff spell card (fortressDefense) via real mouse press!
	var defCardRect: Rect2 = findCardRect(tutScene.hud, "spell", "fortressDefense")
	assertTrue(defCardRect.size.x > 10.0, "Fortress Defense card must have valid global rect")
	assertTrue(tutScene.handleInputEvent(makeMouseButton(defCardRect.get_center(), true)), "Tap Fortress Defense card casts instant global buff")
	assertEq(tutScene.hud.tutorialUi.getCurrentStepId(), "commandOrToggleHero", "Real spell card tap advances tutorial to commandOrToggleHero")

	# Drag Hero Rally card onto battlefield via real mouse events!
	var heroCardRect: Rect2 = findCardRect(tutScene.hud, "hero", "knightHero")
	var rallyScreenPt: Vector2 = tutScene.worldToScreen(tutScene.battle.fortress.global_position + Vector2(180.0, 40.0))
	assertTrue(tutScene.handleInputEvent(makeMouseButton(heroCardRect.get_center(), true)), "Press on Hero card starts rally drag")
	assertTrue(tutScene.handleInputEvent(makeMouseMotion(rallyScreenPt)), "Move Hero rally drag updates target")
	assertTrue(tutScene.handleInputEvent(makeMouseButton(rallyScreenPt, false)), "Release Hero card rallies hero")
	assertEq(tutScene.hud.tutorialUi.getCurrentStepId(), "pickUpgrade", "Hero rally drag advances tutorial to pickUpgrade")

	# Finish tutorialLevel cleanly (picking upgrade when Level-Up modal appears).
	tutScene.battle.speedScale = 2.0
	var tSteps: int = 0
	while tSteps < 800 and tutScene.battle.battleState != "victory" and tutScene.battle.battleState != "defeat":
		tSteps += 1
		if tutScene.battle.battleState == "levelup" and not tutScene.battle.pendingUpgradeChoices.is_empty():
			tutScene.onUpgradeCardChosen(tutScene.battle.pendingUpgradeChoices[0])
		elif tutScene.battle.battleState == "playing":
			tutScene.battle.tickBattle(0.08)
			tutScene.syncHud()
		if tSteps % 2 == 0:
			await process_frame
	assertEq(tutScene.battle.battleState, "victory", "Fresh Tier 1 player wins tutorialLevel cleanly")
	assertTrue(saveNode.tutorialCompleted, "tutorialCompleted persisted after tutorial victory")
	assertTrue(saveNode.gold >= 80, "Player earned tutorial starter Gold (>= 80 G, actual %d)" % saveNode.gold)
	tutScene.queue_free()
	await process_frame
	await process_frame

	# 6B. Fortress Hub: spend REAL earned Gold (no Sandbox!) to unlock Frost Spire (70 G), mount on Pad 2, save & reload!
	var hubScene: PackedScene = load("res://scenes/ui/fortressHub.tscn")
	var hub: fortressHubUi = hubScene.instantiate() as fortressHubUi
	root.add_child(hub)
	await process_frame
	var goldBeforeBuy: int = saveNode.gold
	assertTrue(hub.attemptUnlockItem("turret", "frostSpire"), "Player affords and unlocks Frost Spire with real tutorial Gold")
	assertEq(saveNode.gold, goldBeforeBuy - 70, "Unlocking Frost Spire deducts exact 70 G")
	assertTrue(hub.attemptAssignTurretPad(2, "frostSpire"), "Player mounts newly unlocked Frost Spire on Pad 2")
	hub.queue_free()
	await process_frame

	# Reload save from disk to verify persistence.
	assertTrue(saveNode.loadSave(tempSavePath), "Save file reloads cleanly from disk")
	assertTrue(saveNode.isUnlocked("turret", "frostSpire"), "Frost Spire unlock persisted across save reload")
	assertEq(saveNode.turretPads[2], "frostSpire", "Pad 2 Frost Spire assignment persisted across reload")

	# 6C. Fresh Tier 1 NON-SANDBOX playthrough of Level 1-1!
	await playSingleLevelToFinish("level1_1", saveNode, "knightHero", false, false)
	assertTrue(saveNode.clearedLevels.has("level1_1"), "Fresh Tier 1 non-sandbox player beats Level 1-1 cleanly")

	# 6D. Main Menu Settings: Volume, Hero Control, Sandbox ON -> equip -> Sandbox OFF sanitize, and Reset Save!
	var menuScene: PackedScene = load("res://scenes/ui/mainMenu.tscn")
	var menu: mainMenuUi = menuScene.instantiate() as mainMenuUi
	root.add_child(menu)
	await process_frame
	assertEq(menu.playButton.text, "CONTINUE", "Completed tutorial switches Main Menu PLAY button to CONTINUE")
	menu.onSettingsPressed()
	assertTrue(menu.settingsModal.visible, "Settings modal opens cleanly")
	menu.onVolumeSliderChanged(45.0)
	assertTrue(absf(saveNode.masterVolume - 0.45) < 0.01, "Volume slider persists 45% masterVolume")
	menu.onHeroControlToggled()
	assertTrue(saveNode.defaultManualHero, "Default Hero Control toggle switches to Manual")
	menu.onSandboxButtonPressed()
	assertTrue(saveNode.sandboxUnlockAll, "Sandbox button enables sandboxUnlockAll")
	assertTrue(saveNode.setEquippedHero("summonerHero"), "Sandbox lets player equip locked summonerHero")
	menu.onSandboxButtonPressed()
	assertTrue(not saveNode.sandboxUnlockAll, "Sandbox toggle OFF disables sandboxUnlockAll")
	assertEq(saveNode.equippedHero, "knightHero", "Turning Sandbox OFF sanitizes unowned summonerHero back to knightHero")
	menu.onResetSavePressed()
	assertEq(menu.resetSaveButton.text, "CONFIRM RESET", "First Reset Save click arms two-step confirmation")
	menu.onResetSavePressed()
	assertEq(saveNode.gold, 0, "Second Reset Save click resets Gold to 0")
	assertTrue(not saveNode.tutorialCompleted, "Second Reset Save click resets tutorialCompleted to false")
	assertEq(menu.playButton.text, "PLAY", "Reset Save restores Main Menu button text to PLAY")
	menu.queue_free()
	await process_frame
	await process_frame

func findCardRect(hud: battleHudUi, kind: String, itemId: String) -> Rect2:
	for card in hud.hotbarCards:
		if str(card.get("kind", "")) == kind and str(card.get("itemId", "")) == itemId:
			var rawPanel: Variant = card.get("root", null)
			if rawPanel != null and is_instance_valid(rawPanel) and rawPanel is Control:
				return (rawPanel as Control).get_global_rect()
	return Rect2()

func makeMouseButton(pos: Vector2, pressedState: bool) -> InputEventMouseButton:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressedState
	ev.position = pos
	return ev

func makeMouseMotion(pos: Vector2) -> InputEventMouseMotion:
	var ev: InputEventMouseMotion = InputEventMouseMotion.new()
	ev.position = pos
	return ev
