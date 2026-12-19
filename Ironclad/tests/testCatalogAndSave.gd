extends RefCounted

# Unit test suite for Task 2: Resource templates, gameCatalog, and saveManager.
# Covers roster counts, starter unlocks/loadout, meta upgrades, duplicate turrets,
# and corrupted/partial save recovery (Review Focus #1).

const testSavePath: String = "user://ironclad_task2_test_save.json"

func runSuite(runner: SceneTree) -> void:
	runner.runTestCase("testCatalogRosterCounts", func(): testCatalogRosterCounts(runner))
	runner.runTestCase("testCatalogExactSampleValuesAndPaths", func(): testCatalogExactSampleValuesAndPaths(runner))
	runner.runTestCase("testStarterUnlocksAndLoadout", func(): testStarterUnlocksAndLoadout(runner))
	runner.runTestCase("testMetaUpgradesAndDuplicateTurrets", func(): testMetaUpgradesAndDuplicateTurrets(runner))
	runner.runTestCase("testCorruptedSaveRecovery", func(): testCorruptedSaveRecovery(runner))

# --- Helpers ---

func getCatalog(runner: SceneTree) -> Node:
	return runner.root.get_node_or_null("gameCatalog")

func getSave(runner: SceneTree) -> Node:
	return runner.root.get_node_or_null("saveManager")

func removeTempSave(path: String) -> void:
	var absPath: String = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(absPath)

# --- Test Cases ---

func testCatalogRosterCounts(runner: SceneTree) -> void:
	var catalog: Node = getCatalog(runner)
	runner.assertTrue(catalog != null, "gameCatalog autoload must exist")
	if catalog == null:
		return

	runner.assertEq(catalog.getAllHeroes().size(), 3, "Build 1 must define 3 heroes")
	runner.assertEq(catalog.getAllTroops().size(), 8, "Build 1 must define 8 troops")
	runner.assertEq(catalog.getAllTurrets().size(), 8, "Build 1 must define 8 turrets")
	runner.assertEq(catalog.getAllSpells().size(), 8, "Build 1 must define 8 spells")
	runner.assertEq(catalog.getAllFortressTiers().size(), 3, "Build 1 must define 3 fortress tiers")
	runner.assertEq(catalog.getAllFacilities().size(), 5, "Build 1 must define 5 facilities")
	runner.assertEq(catalog.getAllEnemies().size(), 6, "Build 1 must define 6 enemies")
	runner.assertEq(catalog.getAllLevels().size(), 4, "Build 1 must define 4 levels")

	var upgrades: Array = catalog.getAllUpgrades()
	runner.assertEq(upgrades.size(), 14, "Build 1 must define 14 upgrade cards")

	var standardCount: int = 0
	var comboCount: int = 0
	for card in upgrades:
		if card.isCombo:
			comboCount += 1
			runner.assertEq(card.maxStacks, 1, "combo card maxStacks must be 1: " + card.id)
		else:
			standardCount += 1
	runner.assertEq(standardCount, 8, "upgrade pool must have 8 standard cards")
	runner.assertEq(comboCount, 6, "upgrade pool must have 6 combo cards")

	var t1: Variant = catalog.getFortressTier(1)
	var t2: Variant = catalog.getFortressTier(2)
	var t3: Variant = catalog.getFortressTier(3)
	runner.assertTrue(t1 != null and t2 != null and t3 != null, "tiers 1-3 must exist")
	if t1 != null and t2 != null and t3 != null:
		runner.assertEq(t1.turretPadCount, 4, "tier 1 must have 4 turret pads")
		runner.assertEq(t2.turretPadCount, 6, "tier 2 must have 6 turret pads")
		runner.assertEq(t3.turretPadCount, 8, "tier 3 must have 8 turret pads")
		runner.assertEq(t1.facilitySlotCount, 1, "tier 1 must have 1 facility slot")
		runner.assertEq(t2.facilitySlotCount, 2, "tier 2 must have 2 facility slots")
		runner.assertEq(t3.facilitySlotCount, 3, "tier 3 must have 3 facility slots")
		runner.assertApprox(t1.deployRadius, 205.0, 0.01, "tier 1 deploy radius")
		runner.assertApprox(t2.deployRadius, 225.0, 0.01, "tier 2 deploy radius")
		runner.assertApprox(t3.deployRadius, 245.0, 0.01, "tier 3 deploy radius")

	for levelId in ["tutorialLevel", "level1_1", "level1_2", "level1_3"]:
		runner.assertTrue(catalog.getLevel(levelId) != null, "level must exist: " + levelId)

func testCatalogExactSampleValuesAndPaths(runner: SceneTree) -> void:
	var catalog: Node = getCatalog(runner)
	if catalog == null:
		runner.assertTrue(false, "gameCatalog autoload required")
		return

	# Check exact sprite path conventions from Pre-Flight Ruling 5.
	var knight: Variant = catalog.getHero("knightHero")
	runner.assertTrue(knight != null, "knightHero must exist")
	if knight != null:
		runner.assertEq(knight.spriteSheetPath, "res://assets/sprites/heroes/knightHero.png", "knight sprite path")
		runner.assertEq(knight.iconPath, "res://assets/sprites/icons/knightHero.png", "knight icon path")
		runner.assertApprox(knight.maxHp, 320.0, 0.01, "knight HP")
		runner.assertApprox(knight.armorPercent, 0.20, 0.001, "knight armor")
		runner.assertEq(knight.activeSkillId, "swordWave", "knight skill id")
		runner.assertEq(knight.ultimateId, "aegisOverdrive", "knight ult id")

	var drake: Variant = catalog.getTroop("drakeTroop")
	runner.assertTrue(drake != null, "drakeTroop must exist")
	if drake != null:
		runner.assertTrue(drake.isFlying and drake.canHitFlying, "drake must fly and hit flying")
		runner.assertEq(drake.statusOnHit, "armorBreak", "drake statusOnHit")
		runner.assertEq(drake.spriteSheetPath, "res://assets/sprites/troops/drakeTroop.png", "drake sprite path")

	var mortar: Variant = catalog.getTurret("mortarTower")
	runner.assertTrue(mortar != null, "mortarTower must exist")
	if mortar != null:
		runner.assertApprox(mortar.minRange, 140.0, 0.01, "mortar minRange")
		runner.assertApprox(mortar.range, 410.0, 0.01, "mortar maxRange")
		runner.assertApprox(mortar.splashRadius, 95.0, 0.01, "mortar splashRadius")
		runner.assertEq(mortar.baseTexturePath, "res://assets/sprites/turrets/mortarTower_base.png", "mortar base path")
		runner.assertEq(mortar.headTexturePath, "res://assets/sprites/turrets/mortarTower_head.png", "mortar head path")
		runner.assertEq(mortar.iconPath, "res://assets/sprites/icons/mortarTower.png", "mortar icon path")

	var meteor: Variant = catalog.getSpell("meteorSpell")
	runner.assertTrue(meteor != null, "meteorSpell must exist")
	if meteor != null:
		runner.assertApprox(meteor.telegraphDelay, 0.8, 0.001, "meteor telegraphDelay")
		runner.assertApprox(meteor.damage, 165.0, 0.01, "meteor damage")
		runner.assertEq(meteor.iconPath, "res://assets/sprites/icons/meteorSpell.png", "meteor icon path")

	var boss: Variant = catalog.getEnemy("ironRamBoss")
	runner.assertTrue(boss != null, "ironRamBoss must exist")
	if boss != null:
		runner.assertTrue(boss.isBoss, "ironRamBoss must have isBoss=true")
		runner.assertEq(boss.bossAbilityId, "ramSlamSummon", "ironRamBoss ability id")
		runner.assertEq(boss.spriteSheetPath, "res://assets/sprites/enemies/ironRamBoss.png", "ironRamBoss sprite path")

	var barracks: Variant = catalog.getFacility("barracksFacility")
	runner.assertTrue(barracks != null, "barracksFacility must exist")
	if barracks != null:
		runner.assertEq(barracks.spritePath, "res://assets/sprites/facilities/barracksFacility.png", "barracks sprite path")
		runner.assertEq(barracks.iconPath, "res://assets/sprites/icons/barracksFacility.png", "barracks icon path")
		runner.assertEq(barracks.periodicIntervalByLevel.size(), 3, "barracks 3 periodic intervals")

	var l3: Variant = catalog.getLevel("level1_3")
	runner.assertTrue(l3 != null, "level1_3 must exist")
	if l3 != null:
		runner.assertEq(l3.waves.size(), 5, "level1_3 must have 5 waves")
		runner.assertEq(l3.waves[4].bossId, "ironRamBoss", "level1_3 wave 5 bossId")

func testStarterUnlocksAndLoadout(runner: SceneTree) -> void:
	var save: Node = getSave(runner)
	runner.assertTrue(save != null, "saveManager autoload must exist")
	if save == null:
		return

	save.savePath = testSavePath
	save.resetSave(false)

	runner.assertEq(save.gold, 0, "fresh save gold must be 0")
	runner.assertEq(save.fortressTier, 1, "fresh save tier must be 1")
	runner.assertEq(save.wallReinforceLevel, 0, "fresh wallReinforceLevel must be 0")
	runner.assertEq(save.wallSpikesLevel, 0, "fresh wallSpikesLevel must be 0")
	runner.assertTrue(not save.tutorialCompleted, "fresh tutorialCompleted must be false")

	runner.assertTrue(save.isUnlocked("hero", "knightHero"), "knightHero unlocked at start")
	runner.assertTrue(not save.isUnlocked("hero", "archerHero"), "archerHero locked at start")
	runner.assertTrue(save.isUnlocked("troop", "warriorTroop"), "warriorTroop unlocked")
	runner.assertTrue(save.isUnlocked("troop", "archerTroop"), "archerTroop unlocked")
	runner.assertTrue(save.isUnlocked("troop", "spearmanTroop"), "spearmanTroop unlocked")
	runner.assertTrue(not save.isUnlocked("troop", "tankTroop"), "tankTroop locked")
	runner.assertTrue(save.isUnlocked("turret", "archerTower"), "archerTower unlocked")
	runner.assertTrue(save.isUnlocked("turret", "cannonTower"), "cannonTower unlocked")
	runner.assertTrue(not save.isUnlocked("turret", "frostSpire"), "frostSpire locked")
	runner.assertTrue(save.isUnlocked("spell", "fireNova"), "fireNova unlocked")
	runner.assertTrue(save.isUnlocked("spell", "fortressDefense"), "fortressDefense unlocked")
	runner.assertTrue(not save.isUnlocked("spell", "meteorSpell"), "meteorSpell locked")
	runner.assertTrue(save.isUnlocked("facility", "barracksFacility"), "barracksFacility unlocked")
	runner.assertEq(int(save.facilityLevels.get("barracksFacility", 0)), 1, "barracks starts at Lv 1")

	runner.assertEq(save.equippedHero, "knightHero", "starter equippedHero")
	runner.assertEq(save.equippedTroops.size(), 3, "starter equippedTroops size 3")
	runner.assertEq(save.equippedSpells.size(), 2, "starter equippedSpells size 2")
	runner.assertEq(save.turretPads.size(), 4, "starter turretPads size 4")
	runner.assertEq(save.slottedFacilities.size(), 1, "starter slottedFacilities size 1")
	runner.assertEq(save.slottedFacilities[0], "barracksFacility", "barracks slotted in slot 0")

	# Verify sandbox toggle unlocks everything effectively without mutating owned unlocks.
	save.setSandboxUnlockAll(true)
	runner.assertTrue(save.getEffectiveUnlocked("hero", "summonerHero"), "sandbox unlocks summonerHero")
	runner.assertTrue(not save.isUnlocked("hero", "summonerHero"), "sandbox must not mutate owned unlocks")

	# Equip sandbox-only hero, troop, spell, turret pad, and facility, then disable sandbox.
	var sandboxTroops: Array[String] = ["tankTroop", "warriorTroop", "archerTroop"]
	var sandboxSpells: Array[String] = ["meteorSpell", "fireNova"]
	runner.assertTrue(save.setEquippedHero("summonerHero"), "sandbox equips summonerHero")
	runner.assertTrue(save.setEquippedTroops(sandboxTroops), "sandbox equips tankTroop")
	runner.assertTrue(save.setEquippedSpells(sandboxSpells), "sandbox equips meteorSpell")
	runner.assertTrue(save.setTurretPad(0, "frostSpire"), "sandbox mounts frostSpire on pad 0")
	runner.assertTrue(save.setFacilitySlot(0, "forgeFacility"), "sandbox slots forgeFacility in slot 0")
	runner.assertEq(save.equippedHero, "summonerHero", "summonerHero active while sandbox enabled")
	runner.assertTrue(save.equippedTroops.has("tankTroop"), "tankTroop active while sandbox enabled")
	runner.assertTrue(save.equippedSpells.has("meteorSpell"), "meteorSpell active while sandbox enabled")
	runner.assertEq(save.turretPads[0], "frostSpire", "frostSpire active while sandbox enabled")
	runner.assertEq(save.slottedFacilities[0], "forgeFacility", "forgeFacility active while sandbox enabled")

	save.setSandboxUnlockAll(false)
	runner.assertEq(save.equippedHero, "knightHero", "disabling sandbox reverts unowned hero immediately")
	runner.assertEq(save.equippedTroops.size(), 3, "disabling sandbox keeps 3 equipped troops")
	runner.assertTrue(not save.equippedTroops.has("tankTroop"), "disabling sandbox strips unowned troop")
	runner.assertEq(save.equippedSpells.size(), 2, "disabling sandbox keeps 2 equipped spells")
	runner.assertTrue(not save.equippedSpells.has("meteorSpell"), "disabling sandbox strips unowned spell")
	runner.assertEq(save.turretPads[0], "", "disabling sandbox clears unowned turret pad")
	runner.assertEq(save.slottedFacilities[0], "", "disabling sandbox clears unowned slotted facility")

	# Verify persisted disk state matches sanitized in-memory state after reload.
	runner.assertTrue(save.loadSave(testSavePath), "reload after disabling sandbox succeeds")
	runner.assertEq(save.equippedHero, "knightHero", "reloaded hero stays knightHero")
	runner.assertTrue(not save.equippedTroops.has("tankTroop"), "reloaded troops stay sanitized")
	runner.assertTrue(not save.equippedSpells.has("meteorSpell"), "reloaded spells stay sanitized")
	runner.assertEq(save.turretPads[0], "", "reloaded turret pad stays cleared")
	runner.assertEq(save.slottedFacilities[0], "", "reloaded facility slot stays cleared")

	save.savePath = save.defaultSavePath
	removeTempSave(testSavePath)

func testMetaUpgradesAndDuplicateTurrets(runner: SceneTree) -> void:
	var save: Node = getSave(runner)
	if save == null:
		runner.assertTrue(false, "saveManager autoload required")
		return

	save.savePath = testSavePath
	save.resetSave(false)

	# Insufficient gold must fail cleanly without mutating state.
	runner.assertTrue(not save.upgradeFortressTier(), "tier upgrade must fail at 0 gold")
	runner.assertEq(save.fortressTier, 1, "tier remains 1 after failed upgrade")
	runner.assertEq(save.turretPads.size(), 4, "pad count remains 4 after failed upgrade")

	# Grant gold and upgrade Fortress Tier 1 -> 2.
	save.addGold(500)
	runner.assertTrue(save.upgradeFortressTier(), "tier 1 -> 2 upgrade must succeed with 500G")
	runner.assertEq(save.fortressTier, 2, "fortressTier must be 2")
	runner.assertEq(save.gold, 280, "remaining gold after 220G tier 2 upgrade")
	runner.assertEq(save.turretPads.size(), 6, "tier 2 must unlock 6 turret pads")
	runner.assertEq(save.slottedFacilities.size(), 2, "tier 2 must unlock 2 facility slots")

	# Duplicate unlocked turrets can mount onto multiple pads.
	runner.assertTrue(save.setTurretPad(0, "archerTower"), "mount archerTower on pad 0")
	runner.assertTrue(save.setTurretPad(1, "archerTower"), "mount duplicate archerTower on pad 1")
	runner.assertEq(save.turretPads[0], "archerTower", "pad 0 is archerTower")
	runner.assertEq(save.turretPads[1], "archerTower", "pad 1 is archerTower")

	# Wall track upgrade & locked turret rejection.
	var wallCost: int = save.getWallUpgradeCost("wallReinforce")
	runner.assertTrue(wallCost > 0, "wallReinforce cost must be positive")
	runner.assertTrue(save.upgradeWallTrack("wallReinforce"), "wallReinforce Lv 0 -> 1 succeeds")
	runner.assertEq(save.wallReinforceLevel, 1, "wallReinforceLevel is 1")
	runner.assertTrue(not save.setTurretPad(2, "frostSpire"), "locked turret cannot be mounted")

	# Unlock facility & slot into slot 1, then verify persistence across reload.
	save.addGold(300)
	runner.assertTrue(save.upgradeOrUnlockFacility("forgeFacility"), "unlock forgeFacility")
	runner.assertTrue(save.setFacilitySlot(1, "forgeFacility"), "slot forgeFacility into slot 1")
	runner.assertTrue(save.upgradeOrUnlockFacility("barracksFacility"), "upgrade barracks Lv 1 -> 2")
	runner.assertEq(int(save.facilityLevels.get("barracksFacility", 0)), 2, "barracks upgraded to Lv 2")

	var expectedGold: int = save.gold
	save.saveToDisk(testSavePath)
	save.resetSave(false)
	save.loadSave(testSavePath)
	runner.assertEq(save.fortressTier, 2, "reloaded fortressTier is 2")
	runner.assertEq(save.gold, expectedGold, "reloaded gold matches")
	runner.assertEq(save.turretPads[1], "archerTower", "reloaded duplicate turret pad")
	runner.assertEq(save.slottedFacilities[1], "forgeFacility", "reloaded slotted facility")

	save.savePath = save.defaultSavePath
	removeTempSave(testSavePath)

func testCorruptedSaveRecovery(runner: SceneTree) -> void:
	var save: Node = getSave(runner)
	if save == null:
		runner.assertTrue(false, "saveManager autoload required")
		return

	save.savePath = testSavePath

	# Case 1: Malformed JSON text.
	var badFile: FileAccess = FileAccess.open(testSavePath, FileAccess.WRITE)
	badFile.store_string("{bad json")
	badFile.close()
	var loadedBad: bool = save.loadSave(testSavePath)
	runner.assertTrue(not loadedBad, "malformed JSON load must return false")
	runner.assertEq(save.fortressTier, 1, "malformed JSON recovers to tier 1")
	runner.assertEq(save.equippedHero, "knightHero", "malformed JSON recovers equippedHero")
	runner.assertEq(save.equippedTroops.size(), 3, "malformed JSON recovers 3 equipped troops")
	runner.assertEq(save.equippedSpells.size(), 2, "malformed JSON recovers 2 equipped spells")

	# Case 2: Partial JSON missing required fields + unknown equipped IDs.
	var partialPayload: Dictionary = {
		"gold": -50,
		"fortressTier": 99,
		"equippedHero": "notARealHero",
		"equippedTroops": ["fakeTroop", "warriorTroop"],
		"equippedSpells": ["unknownSpell"],
		"turretPads": ["phantomTurret", "archerTower"],
		"unlockedHeroes": ["ghostHero"]
	}
	var partialFile: FileAccess = FileAccess.open(testSavePath, FileAccess.WRITE)
	partialFile.store_string(JSON.stringify(partialPayload))
	partialFile.close()
	var loadedPartial: bool = save.loadSave(testSavePath)
	runner.assertTrue(loadedPartial, "partial JSON with omitted schemaVersion salvages and returns true")

	runner.assertEq(save.gold, 0, "negative gold clamped to 0")
	runner.assertEq(save.fortressTier, 3, "out-of-range fortressTier clamped to 3")
	runner.assertEq(save.equippedHero, "knightHero", "unknown hero falls back to knightHero")
	runner.assertEq(save.equippedTroops.size(), 3, "partial troops backfilled to 3")
	runner.assertTrue(save.equippedTroops.has("warriorTroop"), "valid troop preserved")
	runner.assertTrue(not save.equippedTroops.has("fakeTroop"), "invalid troop stripped")
	runner.assertEq(save.equippedSpells.size(), 2, "partial spells backfilled to 2")
	runner.assertTrue(not save.equippedSpells.has("unknownSpell"), "invalid spell stripped")
	runner.assertEq(save.turretPads.size(), 8, "turretPads resized to tier 3 count")
	runner.assertTrue(not save.turretPads.has("phantomTurret"), "unknown turret stripped from pads")
	runner.assertTrue(save.isUnlocked("hero", "knightHero"), "starter hero restored on partial save")
	runner.assertTrue(not save.isUnlocked("hero", "ghostHero"), "unknown hero stripped from unlocks")

	# Case 3: Mismatched schemaVersion values reject load and restore starter defaults.
	for badVersion in [99, "bad", 1.5, 0]:
		var badSchemaPayload: Dictionary = {
			"schemaVersion": badVersion,
			"gold": 777,
			"fortressTier": 3
		}
		var schemaFile: FileAccess = FileAccess.open(testSavePath, FileAccess.WRITE)
		schemaFile.store_string(JSON.stringify(badSchemaPayload))
		schemaFile.close()
		var loadedSchema: bool = save.loadSave(testSavePath)
		runner.assertTrue(not loadedSchema, "mismatched schemaVersion must return false: " + str(badVersion))
		runner.assertEq(save.gold, 0, "mismatched schemaVersion restores gold 0: " + str(badVersion))
		runner.assertEq(save.fortressTier, 1, "mismatched schemaVersion restores tier 1: " + str(badVersion))

	# Case 4: Non-Dictionary JSON root ([1, 2, 3]) returns false and recovers cleanly.
	var arrayRootFile: FileAccess = FileAccess.open(testSavePath, FileAccess.WRITE)
	arrayRootFile.store_string("[1, 2, 3]")
	arrayRootFile.close()
	var loadedArray: bool = save.loadSave(testSavePath)
	runner.assertTrue(not loadedArray, "array root JSON must return false")
	runner.assertEq(save.gold, 0, "array root JSON recovers gold 0")
	runner.assertEq(save.fortressTier, 1, "array root JSON recovers tier 1")
	runner.assertEq(save.equippedHero, "knightHero", "array root JSON recovers equippedHero")

	# Case 5: Wrong-typed scalar/container fields fall back cleanly without crashing.
	var wrongTypesPayload: Dictionary = {
		"schemaVersion": 1,
		"gold": "lots",
		"facilityLevels": [],
		"unlockedHeroes": 42,
		"tutorialCompleted": "yes",
		"masterVolume": "loud"
	}
	var wrongTypesFile: FileAccess = FileAccess.open(testSavePath, FileAccess.WRITE)
	wrongTypesFile.store_string(JSON.stringify(wrongTypesPayload))
	wrongTypesFile.close()
	var loadedWrongTypes: bool = save.loadSave(testSavePath)
	runner.assertTrue(loadedWrongTypes, "valid schema with wrong-typed fields still loads safely")
	runner.assertEq(save.gold, 0, "non-numeric gold falls back to 0")
	runner.assertTrue(save.isUnlocked("hero", "knightHero"), "non-array unlockedHeroes restores starter")
	runner.assertEq(int(save.facilityLevels.get("barracksFacility", 0)), 1, "non-dict facilityLevels restores barracks Lv 1")
	runner.assertTrue(not save.tutorialCompleted, "non-bool tutorialCompleted falls back to false")
	runner.assertApprox(save.masterVolume, 0.8, 0.001, "non-numeric masterVolume falls back to 0.8")

	save.savePath = save.defaultSavePath
	removeTempSave(testSavePath)
