extends RefCounted

# Unit and integration tests for Task 9:
# Multi-Touch Isolation (Review Focus #5), Deploy Clamping, Instant Spells,
# Cancel Zone, 5-Step Skippable Tutorial, and battleScene.tscn wiring.

const battleScenePath: String = "res://scenes/battle/battleScene.tscn"
const virtualJoystickPath: String = "res://scripts/ui/virtualJoystick.gd"
const dragControllerPath: String = "res://scripts/ui/dragController.gd"
const tutorialOverlayPath: String = "res://scripts/ui/tutorialOverlay.gd"
const enemyScenePath: String = "res://scenes/entities/enemyUnit.tscn"

# Isolated in-memory save double so tests never touch user://ironclad_save.json.
class mockSave extends RefCounted:
	var gold: int = 0
	var fortressTier: int = 1
	var wallReinforceLevel: int = 0
	var wallSpikesLevel: int = 0
	var tutorialCompleted: bool = false
	var defaultManualHero: bool = false
	var facilityLevels: Dictionary = {"barracksFacility": 1}
	var slottedFacilities: Array[String] = ["barracksFacility"]
	var turretPads: Array[String] = ["archerTower", "cannonTower", "archerTower", "cannonTower"]
	var equippedHero: String = "knightHero"
	var equippedTroops: Array[String] = ["warriorTroop", "archerTroop", "spearmanTroop"]
	var equippedSpells: Array[String] = ["fireNova", "fortressDefense"]
	var clearedLevels: Array[String] = []

	func addGold(amount: int) -> void:
		if amount > 0:
			gold += amount

	func markLevelCleared(levelId: String) -> void:
		if not clearedLevels.has(levelId):
			clearedLevels.append(levelId)

	func markTutorialDone() -> void:
		tutorialCompleted = true

func runSuite(runner: SceneTree) -> void:
	runner.runTestCase("testMultiTouchIsolation", func(): testMultiTouchIsolation(runner))
	runner.runTestCase("testDeployClampingAndInstantSpellTap", func(): testDeployClampingAndInstantSpellTap(runner))
	runner.runTestCase("testTutorialStepsAndSkip", func(): testTutorialStepsAndSkip(runner))
	runner.runTestCase("testBattleSceneInstantiatesAndTicksCleanly", func(): testBattleSceneInstantiatesAndTicksCleanly(runner))

# --- Helpers ---

func loadBattleSceneInstance(runner: SceneTree, levelId: String, saveObj: mockSave) -> Node2D:
	if not ResourceLoader.exists(battleScenePath):
		runner.assertTrue(false, "battleScene.tscn must exist at " + battleScenePath)
		return null
	var packed: PackedScene = load(battleScenePath)
	if packed == null:
		runner.assertTrue(false, "battleScene.tscn must load cleanly")
		return null
	var scriptObj: Script = load("res://scripts/systems/battleSceneController.gd")
	if scriptObj != null:
		scriptObj.set("pendingLevelId", levelId)
	var scene: Node2D = packed.instantiate()
	runner.root.add_child(scene)
	scene.startCurrentLevel(levelId, saveObj)
	return scene

func freeSceneNode(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()

func worldToScreen(worldPos: Vector2) -> Vector2:
	return (worldPos - Vector2(800.0, 450.0)) * 0.8 + Vector2(640.0, 360.0)

func makeScreenTouch(idx: int, pressed: bool, pos: Vector2, canceled: bool = false) -> InputEventScreenTouch:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = idx
	ev.pressed = pressed
	ev.canceled = canceled
	ev.position = pos
	return ev

func makeScreenDrag(idx: int, pos: Vector2) -> InputEventScreenDrag:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = idx
	ev.position = pos
	return ev

# --- Test 1: Review Focus #5 Simultaneous Multi-Touch Isolation ---

func testMultiTouchIsolation(runner: SceneTree) -> void:
	var saveObj: mockSave = mockSave.new()
	var scene: Node2D = loadBattleSceneInstance(runner, "level1_1", saveObj)
	if scene == null:
		return

	var battle: Node2D = scene.battle
	var joystick: Control = scene.hud.joystick
	var dragCtrl: Node2D = scene.dragCtrl
	var catalog: Node = runner.root.get_node_or_null("gameCatalog")

	# Clear wave enemies and spawn one deterministic ground orc for fireNova.
	battle.waveSys.spawnTimer = 999.0
	var enemyPos: Vector2 = Vector2(1180.0, 420.0)
	var orcScene: PackedScene = load(enemyScenePath)
	var orc: Node2D = orcScene.instantiate()
	orc.setup(catalog.getEnemy("armoredOrc"), 1.0, enemyPos)
	orc.health.baseArmor = 0.0
	battle.enemyLayer.add_child(orc)
	battle.enemies.append(orc)
	var hpBefore: float = orc.health.currentHp

	# Enable Manual Hero mode so virtualJoystick is active and visible.
	battle.setHeroManualMode(true)
	scene.syncHud()
	runner.assertTrue(joystick.visible, "virtualJoystick must be visible in Manual Hero mode")

	var joyCenter: Vector2 = joystick.getCenterScreenPos()
	# Touch 0 presses joystick and pulls right -> moveVector.x > 0.7.
	runner.assertTrue(scene.handleInputEvent(makeScreenTouch(0, true, joyCenter)), "touch 0 press captured by joystick")
	runner.assertTrue(scene.handleInputEvent(makeScreenDrag(0, joyCenter + Vector2(60.0, 0.0))), "touch 0 drag handled by joystick")
	runner.assertEq(joystick.activeTouchIndex, 0, "joystick tracks activeTouchIndex == 0")
	runner.assertTrue(joystick.getMoveVector().x > 0.7, "touch 0 pulls joystick right (x > 0.7)")

	# Touch 1 simultaneously drags fireNova onto the enemy and releases.
	var enemyScreen: Vector2 = worldToScreen(enemyPos)
	runner.assertTrue(dragCtrl.beginCardDrag("spell", "fireNova", 1, Vector2(820.0, 660.0)), "touch 1 begins fireNova drag")
	runner.assertEq(dragCtrl.dragTouchIndex, 1, "dragController tracks dragTouchIndex == 1")
	runner.assertTrue(dragCtrl.updateDrag(1, enemyScreen), "touch 1 updates spell drag")
	runner.assertTrue(dragCtrl.endDrag(1, enemyScreen), "touch 1 ends spell drag")

	runner.assertTrue(battle.spellSys.getCooldownRemaining("fireNova") > 0.0, "fireNova enters cooldown after touch 1 cast")
	runner.assertTrue(orc.health.currentHp < hpBefore, "fireNova damages target enemy")
	runner.assertTrue(joystick.getMoveVector().x > 0.7, "touch 0 joystick vector stays > 0.7 after touch 1 ends")
	runner.assertEq(joystick.activeTouchIndex, 0, "touch 0 remains active after touch 1 ends")

	# Now touch 1 holds a Troop drag while touch 0 drags joystick elsewhere.
	battle.energy = 100.0
	var troopScreenA: Vector2 = worldToScreen(Vector2(920.0, 420.0))
	runner.assertTrue(dragCtrl.beginCardDrag("troop", "warriorTroop", 1, troopScreenA), "touch 1 begins troop drag")
	var heldWorldPos: Vector2 = dragCtrl.dragWorldPos

	runner.assertTrue(scene.handleInputEvent(makeScreenDrag(0, joyCenter + Vector2(0.0, -56.0))), "touch 0 continues dragging joystick")
	runner.assertTrue(not dragCtrl.updateDrag(0, Vector2(180.0, 180.0)), "dragController rejects updateDrag from touch 0")
	runner.assertApprox(dragCtrl.dragWorldPos.x, heldWorldPos.x, 0.01, "touch 0 does not move touch 1 dragWorldPos.x")
	runner.assertApprox(dragCtrl.dragWorldPos.y, heldWorldPos.y, 0.01, "touch 0 does not move touch 1 dragWorldPos.y")

	# Releasing touch 0 resets joystick without dropping touch 1's active drag.
	runner.assertTrue(scene.handleInputEvent(makeScreenTouch(0, false, joyCenter + Vector2(0.0, -56.0))), "touch 0 release handled by joystick")
	runner.assertEq(joystick.getMoveVector(), Vector2.ZERO, "releasing touch 0 resets joystick move vector to ZERO")
	runner.assertTrue(dragCtrl.isDragging, "releasing touch 0 does NOT drop touch 1 active drag")
	runner.assertEq(dragCtrl.dragTouchIndex, 1, "touch 1 dragTouchIndex preserved after touch 0 release")

	# Cleanup touch 1 cleanly via cancel zone.
	dragCtrl.endDrag(1, Vector2(600.0, 660.0))

	# Android InputEventScreenTouch.canceled mid-drag over arena must cancel without deploying/casting.
	var canceledCount: Array = [0]
	dragCtrl.dragCanceled.connect(func(): canceledCount[0] = int(canceledCount[0]) + 1)
	runner.assertTrue(scene.handleInputEvent(makeScreenTouch(0, true, joyCenter)), "touch 0 re-captures joystick")
	runner.assertTrue(scene.handleInputEvent(makeScreenDrag(0, joyCenter + Vector2(60.0, 0.0))), "touch 0 pulls joystick right again")
	runner.assertTrue(joystick.getMoveVector().x > 0.7, "touch 0 vector > 0.7 before Android cancel")

	var arenaDropPos: Vector2 = worldToScreen(Vector2(920.0, 420.0))
	var energyBeforeCancel: float = battle.energy
	var troopsBeforeCancel: int = battle.playerTroops.size()
	runner.assertTrue(dragCtrl.beginCardDrag("troop", "warriorTroop", 1, Vector2(500.0, 660.0)), "touch 1 starts troop drag for cancel test")
	runner.assertTrue(dragCtrl.updateDrag(1, arenaDropPos), "touch 1 drags troop over arena")
	runner.assertTrue(scene.handleInputEvent(makeScreenTouch(1, false, arenaDropPos, true)), "Android canceled touch 1 is handled")
	runner.assertTrue(not dragCtrl.isDragging and dragCtrl.dragTouchIndex == -1, "canceled touch 1 clears active drag")
	runner.assertEq(int(canceledCount[0]), 1, "canceled touch 1 emits dragCanceled")
	runner.assertApprox(battle.energy, energyBeforeCancel, 0.01, "canceled troop drag does not spend Energy")
	runner.assertEq(battle.playerTroops.size(), troopsBeforeCancel, "canceled troop drag does not deploy units")
	runner.assertTrue(not battle.fortress.highlightDeployZone, "canceled troop drag clears Deploy Zone highlight")
	runner.assertTrue(joystick.getMoveVector().x > 0.7 and joystick.activeTouchIndex == 0, "touch 0 joystick remains intact after touch 1 cancel")

	# Also verify Android canceled spell drag over arena does not cast or spend cooldown.
	battle.spellSys.cooldowns["fireNova"] = 0.0
	runner.assertTrue(dragCtrl.beginCardDrag("spell", "fireNova", 1, Vector2(820.0, 660.0)), "touch 1 starts fireNova drag for cancel test")
	runner.assertTrue(dragCtrl.updateDrag(1, enemyScreen), "touch 1 drags fireNova over enemy")
	runner.assertTrue(scene.handleInputEvent(makeScreenTouch(1, false, enemyScreen, true)), "Android canceled spell touch 1 is handled")
	runner.assertEq(int(canceledCount[0]), 2, "canceled spell touch 1 emits dragCanceled")
	runner.assertApprox(battle.spellSys.getCooldownRemaining("fireNova"), 0.0, 0.01, "canceled spell drag does not trigger cooldown")
	runner.assertTrue(joystick.getMoveVector().x > 0.7 and joystick.activeTouchIndex == 0, "touch 0 joystick remains intact after spell cancel")

	freeSceneNode(scene)

# --- Test 2: Deploy Clamping, Instant Global Spell Tap, and Cancel Zone ---

func testDeployClampingAndInstantSpellTap(runner: SceneTree) -> void:
	var saveObj: mockSave = mockSave.new()
	var scene: Node2D = loadBattleSceneInstance(runner, "level1_1", saveObj)
	if scene == null:
		return

	var battle: Node2D = scene.battle
	var dragCtrl: Node2D = scene.dragCtrl
	battle.waveSys.spawnTimer = 999.0
	battle.energy = 100.0

	var fortPos: Vector2 = battle.fortress.global_position
	var deployRad: float = battle.fortress.getDeployRadius()

	# Drag warriorTroop far outside Deploy Zone -> must clamp inside walkable radius.
	var outsideScreen: Vector2 = worldToScreen(Vector2(1540.0, 90.0))
	runner.assertTrue(dragCtrl.beginCardDrag("troop", "warriorTroop", 2, Vector2(500.0, 660.0)), "troop drag begins")
	runner.assertTrue(battle.fortress.highlightDeployZone, "troop drag highlights Fortress Deploy Zone")
	dragCtrl.updateDrag(2, outsideScreen)
	dragCtrl.endDrag(2, outsideScreen)
	runner.assertTrue(not battle.fortress.highlightDeployZone, "ending troop drag clears Deploy Zone highlight")
	runner.assertEq(battle.playerTroops.size(), 2, "warriorTroop squad spawns 2 units")
	for unit in battle.playerTroops:
		var dist: float = unit.global_position.distance_to(fortPos)
		runner.assertTrue(dist <= deployRad + 0.5, "deployed troop clamped inside deploy radius")
		runner.assertTrue(battle.activeMap.isPointWalkable(unit.global_position), "deployed troop placed on walkable ground")

	# Tap instantGlobal spell (fortressDefense) -> fires immediately without drag-release.
	var firedImmediately: Array = [false]
	dragCtrl.dragCompleted.connect(func(kind: String, itemId: String, _pos: Vector2, executed: bool):
		if kind == "spell" and itemId == "fortressDefense" and executed:
			firedImmediately[0] = true
	)
	runner.assertTrue(dragCtrl.beginCardDrag("spell", "fortressDefense", 3, Vector2(920.0, 660.0)), "instantGlobal spell casts on tap")
	runner.assertTrue(bool(firedImmediately[0]), "instantGlobal emits dragCompleted(executed=true) immediately")
	runner.assertTrue(not dragCtrl.isDragging, "instantGlobal spell does not enter dragging state")
	runner.assertApprox(battle.fortress.statusEffects.getBuffBonus("fortressArmor"), 0.50, 0.01, "fortressDefense grants +50% armor")
	runner.assertApprox(battle.fortress.statusEffects.getBuffBonus("fortressThorns"), 15.0, 0.1, "fortressDefense grants +15 thorns")

	# Release spell card over bottom hotbar cancel zone -> cancels without cooldown.
	var canceledFlags: Array = [0]
	dragCtrl.dragCanceled.connect(func(): canceledFlags[0] = int(canceledFlags[0]) + 1)
	runner.assertTrue(dragCtrl.beginCardDrag("spell", "fireNova", 4, Vector2(820.0, 660.0)), "fireNova drag begins")
	dragCtrl.updateDrag(4, Vector2(820.0, 400.0))
	dragCtrl.endDrag(4, Vector2(820.0, 650.0))
	runner.assertEq(int(canceledFlags[0]), 1, "releasing spell below hotbarCancelScreenY emits dragCanceled")
	runner.assertApprox(battle.spellSys.getCooldownRemaining("fireNova"), 0.0, 0.01, "canceled spell spends zero cooldown")

	# Release troop card over bottom hotbar cancel zone -> cancels without spending Energy.
	var energyBefore: float = battle.energy
	var troopCountBefore: int = battle.playerTroops.size()
	runner.assertTrue(dragCtrl.beginCardDrag("troop", "archerTroop", 5, Vector2(610.0, 660.0)), "archerTroop drag begins")
	dragCtrl.endDrag(5, Vector2(610.0, 660.0))
	runner.assertEq(int(canceledFlags[0]), 2, "releasing troop below hotbarCancelScreenY emits dragCanceled")
	runner.assertApprox(battle.energy, energyBefore, 0.01, "canceled troop spends zero Energy")
	runner.assertEq(battle.playerTroops.size(), troopCountBefore, "canceled troop spawns zero units")

	freeSceneNode(scene)

# --- Test 3: Tutorial 5-Step Flow, Skip, No Double Gold, and laneHint Alignment ---

func testTutorialStepsAndSkip(runner: SceneTree) -> void:
	# Verify cross-task alignment fix in gameCatalog.gd: tutorialLevel wave 1 marches east.
	var catalog: Node = runner.root.get_node_or_null("gameCatalog")
	var tutLevel: levelTemplate = catalog.getLevel("tutorialLevel") if catalog != null else null
	runner.assertTrue(tutLevel != null and not tutLevel.waves.is_empty(), "tutorialLevel must exist with waves")
	if tutLevel != null and not tutLevel.waves.is_empty():
		runner.assertEq(tutLevel.waves[0].laneHint, "east", "tutorialLevel wave 1 laneHint must be east")

	if not ResourceLoader.exists(tutorialOverlayPath):
		runner.assertTrue(false, "tutorialOverlay.gd must exist at " + tutorialOverlayPath)
		return
	var tutScript: Script = load(tutorialOverlayPath)

	# Full 5-step completion flow.
	var saveA: mockSave = mockSave.new()
	var tutA: Control = tutScript.new()
	runner.root.add_child(tutA)
	var finishedA: Array = [false, true]
	tutA.tutorialFinished.connect(func(skipped: bool):
		finishedA[0] = true
		finishedA[1] = skipped
	)
	tutA.startTutorial(saveA)
	runner.assertTrue(tutA.isActive, "tutorial starts active")
	runner.assertEq(tutA.getCurrentStepId(), "observeTurrets", "step 0 is observeTurrets")
	tutA.notifyAction("deployTroop")
	runner.assertEq(tutA.getCurrentStepId(), "observeTurrets", "out-of-order action does not skip observeTurrets")

	tutA.tickTutorial(4.0)
	runner.assertEq(tutA.getCurrentStepId(), "deployTroop", "tickTutorial(4.0) advances step 0 -> deployTroop")
	tutA.notifyAction("deployTroop")
	runner.assertEq(tutA.getCurrentStepId(), "castSpell", "deployTroop advances -> castSpell")
	tutA.notifyAction("castSpell")
	runner.assertEq(tutA.getCurrentStepId(), "commandOrToggleHero", "castSpell advances -> commandOrToggleHero")
	tutA.notifyAction("commandOrToggleHero")
	runner.assertEq(tutA.getCurrentStepId(), "pickUpgrade", "commandOrToggleHero advances -> pickUpgrade")
	tutA.notifyAction("pickUpgrade")

	runner.assertTrue(not tutA.isActive, "tutorial deactivates after pickUpgrade")
	runner.assertTrue(bool(finishedA[0]), "tutorialFinished emitted on completion")
	runner.assertTrue(not bool(finishedA[1]), "completed tutorial reports skipped == false")
	runner.assertTrue(saveA.tutorialCompleted, "completed tutorial marks save.tutorialCompleted")
	runner.assertEq(saveA.gold, 80, "completed tutorial awards 80 starter Gold")
	freeSceneNode(tutA)

	# Skip flow on step 0 + no double reward on repeat skip.
	var saveB: mockSave = mockSave.new()
	var tutB: Control = tutScript.new()
	runner.root.add_child(tutB)
	var finishedB: Array = [false, false]
	tutB.tutorialFinished.connect(func(skipped: bool):
		finishedB[0] = true
		finishedB[1] = skipped
	)
	tutB.startTutorial(saveB)
	tutB.skipTutorial()
	runner.assertTrue(not tutB.isActive, "skipTutorial hides and deactivates overlay")
	runner.assertTrue(bool(finishedB[0]) and bool(finishedB[1]), "skipTutorial emits tutorialFinished(true)")
	runner.assertTrue(saveB.tutorialCompleted, "skipTutorial marks save.tutorialCompleted")
	runner.assertEq(saveB.gold, 80, "skipTutorial awards 80 starter Gold")
	tutB.skipTutorial()
	runner.assertEq(saveB.gold, 80, "repeat skipTutorial does NOT double-award Gold")
	freeSceneNode(tutB)

# --- Test 4: battleScene.tscn Instantiation, Camera, HUD Layout & Tick ---

func testBattleSceneInstantiatesAndTicksCleanly(runner: SceneTree) -> void:
	var saveObj: mockSave = mockSave.new()
	var scene: Node2D = loadBattleSceneInstance(runner, "level1_1", saveObj)
	if scene == null:
		return

	runner.assertEq(scene.camera.position, Vector2(800.0, 450.0), "battleCamera positioned at arena center (800, 450)")
	runner.assertEq(scene.camera.zoom, Vector2(0.8, 0.8), "battleCamera zoom fixed at (0.8, 0.8)")
	runner.assertEq(scene.battle.battleState, "playing", "battleScene starts in playing state")
	runner.assertEq(scene.hud.hotbarCards.size(), 6, "HUD builds 6 hotbar cards (1 Hero + 3 Troops + 2 Spells)")
	for card in scene.hud.hotbarCards:
		var panel: Control = card["root"]
		runner.assertTrue(panel.custom_minimum_size.x >= 96.0, "hotbar card width >= 96px")

	for _i in range(5):
		scene._process(0.1)

	var telemetry: Dictionary = scene.getRuntimeTelemetry()
	runner.assertEq(str(telemetry.get("battleState", "")), "playing", "runtime telemetry reports playing state")
	runner.assertEq(str(telemetry.get("levelId", "")), "level1_1", "runtime telemetry reports level1_1")
	freeSceneNode(scene)
