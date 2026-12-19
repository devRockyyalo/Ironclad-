extends RefCounted

# Unit and integration test suite for Task 8:
# All 8 Spells, 14 Roguelite Upgrades (6 Combos), and Central battleManager.

const spellSystemPath: String = "res://scripts/systems/spellSystem.gd"
const upgradeSystemPath: String = "res://scripts/systems/upgradeSystem.gd"
const battleManagerPath: String = "res://scripts/systems/battleManager.gd"
const enemyScenePath: String = "res://scenes/entities/enemyUnit.tscn"
const troopScenePath: String = "res://scenes/entities/troopUnit.tscn"

# Isolated in-memory save stand-in so headless tests never touch user://ironclad_save.json.
class mockSave extends RefCounted:
	var gold: int = 0
	var fortressTier: int = 1
	var wallReinforceLevel: int = 0
	var wallSpikesLevel: int = 0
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

func runSuite(runner: SceneTree) -> void:
	runner.runTestCase("testAllEightSpells", func(): testAllEightSpells(runner))
	runner.runTestCase("testUpgradeRollsAndAllSixCombos", func(): testUpgradeRollsAndAllSixCombos(runner))
	runner.runTestCase("testBattleEndPayoutAndEnergy", func(): testBattleEndPayoutAndEnergy(runner))

# --- Helpers ---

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

func makeBattle(runner: SceneTree, saveObj: mockSave = null, levelId: String = "level1_1") -> Node2D:
	var bmScript: Script = loadRequiredScript(runner, battleManagerPath)
	if bmScript == null:
		return null
	var activeSave: mockSave = saveObj if saveObj != null else mockSave.new()
	var bm: Node2D = bmScript.new()
	bm.startBattle(levelId, activeSave)
	# Freeze wave spawner in deterministic combat/spell checks unless a test explicitly runs waves.
	if bm.waveSys != null:
		bm.waveSys.allWavesSpawned = false
	return bm

func spawnTestEnemy(catalog: Node, enemyId: String, pos: Vector2) -> Node2D:
	var enemyScene: PackedScene = load(enemyScenePath)
	var enemy: Node2D = enemyScene.instantiate()
	var tpl: enemyTemplate = catalog.getEnemy(enemyId)
	enemy.setup(tpl, 1.0, pos)
	return enemy

func spawnTestTroop(catalog: Node, troopId: String, pos: Vector2, isSummon: bool = false) -> Node2D:
	var troopScene: PackedScene = load(troopScenePath)
	var unit: Node2D = troopScene.instantiate()
	var tpl: troopTemplate = catalog.getTroop(troopId)
	unit.setup(tpl, pos, {}, isSummon, "imp" if isSummon else "", -1.0)
	return unit

func clearSpawnedEnemies(bm: Node2D) -> void:
	for enemy in bm.enemies:
		if enemy != null and is_instance_valid(enemy):
			if enemy.get_parent() != null:
				enemy.get_parent().remove_child(enemy)
			enemy.free()
	bm.enemies.clear()

func addEnemyToBattle(bm: Node2D, enemy: Node2D) -> void:
	bm.enemyLayer.add_child(enemy)
	bm.enemies.append(enemy)

func addTroopToBattle(bm: Node2D, unit: Node2D, asSummon: bool = false) -> void:
	if asSummon:
		bm.registerSummonUnit(unit)
	else:
		bm.unitLayer.add_child(unit)
		bm.playerTroops.append(unit)

# --- Test 1: All 8 Spells ---

func testAllEightSpells(runner: SceneTree) -> void:
	var spellScript: Script = loadRequiredScript(runner, spellSystemPath)
	var bm: Node2D = makeBattle(runner)
	var catalog: Node = getCatalogNode(runner)
	if spellScript == null or bm == null or catalog == null:
		return

	clearSpawnedEnemies(bm)
	# Keep fortress full and wave idle during isolated spell assertions.
	bm.waveSys.spawnTimer = 999.0

	var targetSpot: Vector2 = Vector2(1200.0, 420.0)
	var groundTarget: Node2D = spawnTestEnemy(catalog, "ironRamBoss", targetSpot)
	var regularEnemy: Node2D = spawnTestEnemy(catalog, "armoredOrc", targetSpot + Vector2(30.0, 0.0))
	var flyingEnemy: Node2D = spawnTestEnemy(catalog, "harpyScout", targetSpot + Vector2(20.0, 0.0))
	# Zero armor so spell raw damage numbers assert cleanly.
	groundTarget.health.baseArmor = 0.0
	regularEnemy.health.baseArmor = 0.0
	flyingEnemy.health.baseArmor = 0.0
	addEnemyToBattle(bm, groundTarget)
	addEnemyToBattle(bm, regularEnemy)
	addEnemyToBattle(bm, flyingEnemy)

	# 1. frostBlast: 35 dmg, freeze 2.8s (boss 1.2s), slow 0.45 for 3.5s, hits flying (105px).
	var hpBeforeBoss: float = groundTarget.health.currentHp
	var hpBeforeOrc: float = regularEnemy.health.currentHp
	var hpBeforeFly: float = flyingEnemy.health.currentHp
	runner.assertTrue(bm.castSpellAt("frostBlast", targetSpot), "frostBlast must cast cleanly")
	runner.assertTrue(not bm.spellSys.canCast("frostBlast"), "frostBlast must enter cooldown after cast")
	runner.assertApprox(bm.spellSys.getCooldownRemaining("frostBlast"), 8.0, 0.05, "frostBlast cooldown starts at 8.0s")
	runner.assertTrue(not bm.castSpellAt("frostBlast", targetSpot), "frostBlast cannot recast while on cooldown")
	runner.assertApprox(hpBeforeBoss - groundTarget.health.currentHp, 35.0, 0.1, "frostBlast deals 35 dmg to boss")
	runner.assertApprox(hpBeforeOrc - regularEnemy.health.currentHp, 35.0, 0.1, "frostBlast deals 35 dmg to ground orc")
	runner.assertApprox(hpBeforeFly - flyingEnemy.health.currentHp, 35.0, 0.1, "frostBlast hits flying harpy")
	runner.assertApprox(regularEnemy.statusEffects.freezeTimer, 2.8, 0.05, "frostBlast freezes regular foe 2.8s")
	runner.assertApprox(groundTarget.statusEffects.freezeTimer, 1.2, 0.05, "frostBlast scales freeze to 1.2s on boss")
	runner.assertApprox(regularEnemy.statusEffects.slowPower, 0.45, 0.01, "frostBlast slows 0.45")
	runner.assertApprox(regularEnemy.statusEffects.slowTimer, 3.5, 0.05, "frostBlast slow lasts 3.5s")

	# 2. fireNova: 68 dmg + burn 12 dps for 3.0s inside 90px, ground only.
	var fireSpot: Vector2 = Vector2(1380.0, 620.0)
	var fireOrc: Node2D = spawnTestEnemy(catalog, "armoredOrc", fireSpot)
	var fireFly: Node2D = spawnTestEnemy(catalog, "harpyScout", fireSpot)
	fireOrc.health.baseArmor = 0.0
	fireFly.health.baseArmor = 0.0
	addEnemyToBattle(bm, fireOrc)
	addEnemyToBattle(bm, fireFly)
	var fireOrcHp: float = fireOrc.health.currentHp
	var fireFlyHp: float = fireFly.health.currentHp
	runner.assertTrue(bm.castSpellAt("fireNova", fireSpot), "fireNova must cast cleanly")
	runner.assertApprox(fireOrcHp - fireOrc.health.currentHp, 68.0, 0.1, "fireNova deals 68 dmg to ground orc")
	runner.assertApprox(fireOrc.statusEffects.burnDps, 12.0, 0.1, "fireNova applies 12 dps burn")
	runner.assertApprox(fireOrc.statusEffects.burnTimer, 3.0, 0.05, "fireNova burn lasts 3.0s")
	runner.assertApprox(fireFly.health.currentHp, fireFlyHp, 0.01, "fireNova does not hit flying enemy")

	# 3. meteorSpell: 0.8s telegraph deals 0 before 0.8s and 165 + stun 1.2s after 0.8s.
	var meteorSpot: Vector2 = Vector2(400.0, 650.0)
	var meteorBoss: Node2D = spawnTestEnemy(catalog, "ironRamBoss", meteorSpot)
	meteorBoss.health.baseArmor = 0.0
	addEnemyToBattle(bm, meteorBoss)
	var meteorHp0: float = meteorBoss.health.currentHp
	runner.assertTrue(bm.castSpellAt("meteorSpell", meteorSpot), "meteorSpell must cast cleanly")
	runner.assertApprox(meteorBoss.health.currentHp, meteorHp0, 0.01, "meteorSpell deals 0 damage on cast")
	bm.spellSys.tick(0.5, bm)
	runner.assertApprox(meteorBoss.health.currentHp, meteorHp0, 0.01, "meteorSpell deals 0 damage at 0.5s")
	bm.spellSys.tick(0.35, bm)
	runner.assertApprox(meteorHp0 - meteorBoss.health.currentHp, 165.0, 0.1, "meteorSpell deals 165 dmg after 0.8s telegraph")
	runner.assertTrue(meteorBoss.statusEffects.isStunned(), "meteorSpell stuns enemy on detonation")
	runner.assertApprox(meteorBoss.statusEffects.stunTimer, 1.2 * (1.2 / 2.8), 0.05, "meteorSpell scales stun on boss")

	# 4. arrowShower: 3.0s rain zone hitting flying enemy for 24 DPS (72 total).
	var showerSpot: Vector2 = Vector2(220.0, 220.0)
	var showerFly: Node2D = spawnTestEnemy(catalog, "harpyScout", showerSpot + Vector2(40.0, 0.0))
	showerFly.health.baseArmor = 0.0
	addEnemyToBattle(bm, showerFly)
	var showerHp0: float = showerFly.health.currentHp
	runner.assertTrue(bm.castSpellAt("arrowShower", showerSpot), "arrowShower must cast cleanly")
	bm.spellSys.tick(1.0, bm)
	var dmgAfter1s: float = showerHp0 - showerFly.health.currentHp
	runner.assertApprox(dmgAfter1s, 24.0, 0.5, "arrowShower deals ~24 dmg after 1.0s to flying foe")
	bm.spellSys.tick(2.1, bm)
	runner.assertApprox(showerHp0 - showerFly.health.currentHp, 72.0, 0.5, "arrowShower deals 72 total dmg over 3.0s")
	runner.assertEq(bm.spellSys.pendingZones.size(), 0, "arrowShower zone clears after 3.0s")

	# 5. fortressDefense: +0.50 fortressArmor and +15.0 fortressThorns for 6.0s.
	runner.assertTrue(bm.castSpellAt("fortressDefense", Vector2.ZERO), "fortressDefense must cast cleanly")
	runner.assertApprox(bm.fortress.statusEffects.getBuffBonus("fortressArmor"), 0.50, 0.01, "fortressDefense grants +50% armor")
	runner.assertApprox(bm.fortress.statusEffects.getBuffBonus("fortressThorns"), 15.0, 0.1, "fortressDefense grants +15 thorns")
	runner.assertApprox(bm.fortress.getThornsDamage(), 15.0, 0.1, "fortress getThornsDamage reflects active spell thorns")

	# 6. turretOverclock: +0.55 turretSpeed for 6.0s on all mounted turrets.
	runner.assertTrue(bm.fortress.mountedTurrets.size() > 0, "test fortress has mounted turrets")
	runner.assertTrue(bm.castSpellAt("turretOverclock", Vector2.ZERO), "turretOverclock must cast cleanly")
	for turret in bm.fortress.mountedTurrets:
		runner.assertApprox(turret.statusEffects.getBuffBonus("turretSpeed"), 0.55, 0.01, "turretOverclock boosts turret speed by +55%")

	# 7. battleEnrage: +0.40 allyEnrage AND +0.30 allySpeed for 6.0s on Hero, Troops, and Summons.
	var troopA: Node2D = spawnTestTroop(catalog, "warriorTroop", Vector2(760.0, 520.0), false)
	var summonA: Node2D = spawnTestTroop(catalog, "warriorTroop", Vector2(820.0, 520.0), true)
	addTroopToBattle(bm, troopA, false)
	addTroopToBattle(bm, summonA, true)
	runner.assertTrue(bm.castSpellAt("battleEnrage", Vector2.ZERO), "battleEnrage must cast cleanly")
	for ally in [bm.hero, troopA, summonA]:
		runner.assertApprox(ally.statusEffects.getBuffBonus("allyEnrage"), 0.40, 0.01, "battleEnrage grants +40% damage")
		runner.assertApprox(ally.statusEffects.getBuffBonus("allySpeed"), 0.30, 0.01, "battleEnrage grants +30% speed")

	# 8. divineBlessing: 3.0s invincibility on active Troops and Summons (not Hero).
	runner.assertTrue(bm.castSpellAt("divineBlessing", Vector2.ZERO), "divineBlessing must cast cleanly")
	runner.assertTrue(troopA.health.isInvincible(), "divineBlessing grants invincibility to troops")
	runner.assertApprox(troopA.health.invincibleTimer, 3.0, 0.05, "divineBlessing lasts 3.0s on troops")
	runner.assertTrue(summonA.health.isInvincible(), "divineBlessing grants invincibility to summons")
	runner.assertApprox(troopA.applyIncomingDamage(999.0), 0.0, 0.01, "invincible troop takes 0 damage")
	runner.assertTrue(not bm.hero.health.isInvincible(), "divineBlessing applies to troops/summons, not Hero")

	# Cooldown reduction helper clamps >= 0.0.
	bm.spellSys.reduceAllCooldowns(5.0)
	runner.assertApprox(bm.spellSys.getCooldownRemaining("frostBlast"), 0.0, 0.01, "reduceAllCooldowns clamps >= 0.0")

	bm.free()

# --- Test 2: Upgrade Rolls & All 6 Combo Synergies ---

func testUpgradeRollsAndAllSixCombos(runner: SceneTree) -> void:
	var upgScript: Script = loadRequiredScript(runner, upgradeSystemPath)
	var bm: Node2D = makeBattle(runner)
	var catalog: Node = getCatalogNode(runner)
	if upgScript == null or bm == null or catalog == null:
		return

	var upg: Node = bm.upgradeSys
	upg.setup()
	runner.assertEq(upg.level, 1, "upgradeSystem starts at level 1")
	runner.assertApprox(upg.xpNeeded, 65.0, 0.01, "level 1 xpNeeded starts at 65")

	var leveled: bool = upg.addXp(65.0)
	runner.assertTrue(leveled, "addXp(65) triggers level-up from level 1")
	runner.assertEq(upg.level, 2, "level becomes 2 after gaining 65 XP")
	runner.assertApprox(upg.currentXp, 0.0, 0.01, "currentXp resets cleanly after exact level-up")
	runner.assertApprox(upg.xpNeeded, roundf(65.0 * 1.32), 0.01, "xpNeeded scales by 1.32 rounded")

	# Roll 3 distinct cards with guaranteed combo card at Lv 2+.
	var detRng: RandomNumberGenerator = RandomNumberGenerator.new()
	detRng.seed = 1337
	var choices: Array = upg.rollThreeChoices(detRng)
	runner.assertEq(choices.size(), 3, "rollThreeChoices returns 3 cards")
	var idsSeen: Array[String] = []
	var hasComboCard: bool = false
	for card in choices:
		runner.assertTrue(not idsSeen.has(card.id), "rolled upgrade cards must be distinct")
		idsSeen.append(card.id)
		if card.isCombo:
			hasComboCard = true
	runner.assertTrue(hasComboCard, "Lv 2+ roll must guarantee at least 1 unowned combo card")

	# Respect maxStacks when a standard card reaches 3 stacks.
	var fireRateCard: upgradeCardTemplate = catalog.getUpgrade("turretFireRate")
	for i in range(fireRateCard.maxStacks):
		upg.applyUpgrade(fireRateCard, bm)
	for trial in range(10):
		var rollCheck: Array = upg.rollThreeChoices(detRng)
		for card in rollCheck:
			runner.assertTrue(card.id != "turretFireRate", "maxed card must never reappear in rollThreeChoices")

	# Standard cards: fortressRepairHp (+120 maxHp, +150 heal), heroMightHeal (+20% dmg, 40% heal), spellArcaneSurge.
	bm.fortress.health.currentHp = 200.0
	var fortMaxBefore: float = bm.fortress.health.maxHp
	upg.applyUpgrade(catalog.getUpgrade("fortressRepairHp"), bm)
	runner.assertApprox(bm.fortress.health.maxHp, fortMaxBefore + 120.0, 0.1, "fortressRepairHp adds 120 maxHp")
	runner.assertApprox(bm.fortress.health.currentHp, 350.0, 0.1, "fortressRepairHp heals 150 HP")

	bm.hero.health.currentHp = 100.0
	upg.applyUpgrade(catalog.getUpgrade("heroMightHeal"), bm)
	runner.assertApprox(bm.upgradeSys.getMods()["heroDamageMult"], 1.20, 0.01, "heroMightHeal adds +20% heroDamageMult")
	runner.assertApprox(bm.hero.health.currentHp, 100.0 + bm.hero.health.maxHp * 0.40, 0.1, "heroMightHeal heals 40% hero maxHp")

	upg.applyUpgrade(catalog.getUpgrade("spellArcaneSurge"), bm)
	runner.assertApprox(bm.upgradeSys.getMods()["spellDamageMult"], 1.20, 0.01, "spellArcaneSurge adds +20% spellDamageMult")
	runner.assertApprox(bm.upgradeSys.getMods()["spellCooldownMult"], 0.88, 0.01, "spellArcaneSurge cuts cooldown mult by 0.12")

	# --- Verify ALL 6 Combo Synergies ---
	clearSpawnedEnemies(bm)
	bm.waveSys.spawnTimer = 999.0

	# Combo 1: blazingVolleys (casting a spell activates 6.0s blazingVolleyActive).
	upg.applyUpgrade(catalog.getUpgrade("blazingVolleys"), bm)
	runner.assertTrue(bm.hasCombo("blazingVolleys"), "blazingVolleys combo recorded")
	bm.castSpellAt("fireNova", Vector2(1200.0, 200.0))
	runner.assertApprox(bm.blazingVolleyTimer, 6.0, 0.05, "blazingVolleys sets 6.0s timer on spell cast")
	runner.assertTrue(bool(bm.getCombinedMods()["blazingVolleyActive"]), "combinedMods exposes blazingVolleyActive")
	bm.blazingVolleyTimer = 0.0

	# Combo 2: shatterFocus (chilled foe takes 1.6x damage from projectileUnit).
	upg.applyUpgrade(catalog.getUpgrade("shatterFocus"), bm)
	runner.assertTrue(bool(bm.getCombinedMods()["shatterFocusActive"]), "combinedMods exposes shatterFocusActive")
	var chillOrc: Node2D = spawnTestEnemy(catalog, "armoredOrc", Vector2(960.0, 395.0))
	chillOrc.health.baseArmor = 0.0
	chillOrc.statusEffects.applySlow(0.35, 3.0)
	addEnemyToBattle(bm, chillOrc)
	var hitRes: Dictionary = projectileUnit.applyHitToTarget({"damage": 20.0, "damageMult": 1.0}, chillOrc, bm.getCombinedMods())
	runner.assertTrue(bool(hitRes["isChilledCrit"]), "shatterFocus triggers chilled crit flag")
	runner.assertApprox(float(hitRes["damage"]), 32.0, 0.1, "shatterFocus deals 1.6x (32) dmg to chilled enemy")

	# Combo 3: vanguardRally (deploying troop heals Hero +45 HP and deals 40 dmg in 95px around Hero).
	upg.applyUpgrade(catalog.getUpgrade("vanguardRally"), bm)
	bm.hero.global_position = Vector2(800.0, 520.0)
	bm.hero.health.currentHp = 100.0
	var nearHeroFoe: Node2D = spawnTestEnemy(catalog, "armoredOrc", Vector2(860.0, 520.0))
	var farHeroFoe: Node2D = spawnTestEnemy(catalog, "armoredOrc", Vector2(940.0, 520.0))
	nearHeroFoe.health.baseArmor = 0.0
	farHeroFoe.health.baseArmor = 0.0
	addEnemyToBattle(bm, nearHeroFoe)
	addEnemyToBattle(bm, farHeroFoe)
	var nearHp0: float = nearHeroFoe.health.currentHp
	var farHp0: float = farHeroFoe.health.currentHp
	bm.energy = 100.0
	runner.assertTrue(bm.deployTroop("warriorTroop", Vector2(800.0, 560.0)), "deployTroop succeeds for vanguardRally")
	runner.assertApprox(bm.hero.health.currentHp, 145.0, 0.1, "vanguardRally heals Hero by 45 HP")
	runner.assertApprox(nearHp0 - nearHeroFoe.health.currentHp, 40.0, 0.1, "vanguardRally deals 40 shockwave dmg within 95px")
	runner.assertApprox(farHeroFoe.health.currentHp, farHp0, 0.01, "vanguardRally does not hit enemy beyond 95px")

	# Combo 4: blessedSteel (instantGlobal spell grants +45 shield to Troops & Summons; dragAoe does not).
	var summonB: Node2D = spawnTestTroop(catalog, "warriorTroop", Vector2(820.0, 560.0), true)
	addTroopToBattle(bm, summonB, true)
	upg.applyUpgrade(catalog.getUpgrade("blessedSteel"), bm)
	bm.castSpellAt("frostBlast", Vector2(200.0, 200.0))
	runner.assertApprox(summonB.health.shieldHp, 0.0, 0.01, "blessedSteel does NOT trigger on dragAoe spell")
	bm.castSpellAt("fortressDefense", Vector2.ZERO)
	runner.assertApprox(summonB.health.shieldHp, 45.0, 0.1, "blessedSteel grants +45 shield to summon on instantGlobal spell")
	runner.assertApprox(bm.playerTroops[0].health.shieldHp, 45.0, 0.1, "blessedSteel grants +45 shield to active troop")

	# Combo 5: overchargedSummons (onHeroSkillHit cuts all spell cooldowns by 1.0s).
	upg.applyUpgrade(catalog.getUpgrade("overchargedSummons"), bm)
	var cdBefore: float = bm.spellSys.getCooldownRemaining("fortressDefense")
	bm.onHeroSkillHit()
	runner.assertApprox(bm.spellSys.getCooldownRemaining("fortressDefense"), cdBefore - 1.0, 0.05, "overchargedSummons reduces spell cooldown by 1.0s")

	# Combo 6: siegeThorns (Fortress hit grants +12 Energy with 2.0s internal CD).
	upg.applyUpgrade(catalog.getUpgrade("siegeThorns"), bm)
	bm.siegeThornsCooldown = 0.0
	bm.energy = 40.0
	bm.fortress.applyHit(10.0, null, false)
	runner.assertApprox(bm.energy, 52.0, 0.1, "siegeThorns grants +12 Energy on Fortress hit")
	runner.assertApprox(bm.siegeThornsCooldown, 2.0, 0.05, "siegeThorns starts 2.0s internal cooldown")
	bm.fortress.applyHit(10.0, null, false)
	runner.assertApprox(bm.energy, 52.0, 0.1, "siegeThorns does not retrigger during 2.0s cooldown")
	bm.tickBattle(2.05)
	var energyAfterWait: float = bm.energy
	bm.fortress.applyHit(10.0, null, false)
	runner.assertApprox(bm.energy, minf(bm.maxEnergy, energyAfterWait + 12.0), 0.1, "siegeThorns triggers again after 2.0s cooldown")

	bm.free()

# --- Test 3: Pop Cap, Aura Order, Enemy Rewards, XP Magnet, Payouts ---

func testBattleEndPayoutAndEnergy(runner: SceneTree) -> void:
	var saveFirst: mockSave = mockSave.new()
	var bm: Node2D = makeBattle(runner, saveFirst, "level1_1")
	var catalog: Node = getCatalogNode(runner)
	if bm == null or catalog == null:
		return

	clearSpawnedEnemies(bm)
	bm.waveSys.spawnTimer = 999.0

	# 1. Troop cap (16) ignores summons & respects Energy cost.
	bm.energy = 1000.0
	bm.maxEnergy = 1000.0
	addTroopToBattle(bm, spawnTestTroop(catalog, "warriorTroop", Vector2(780.0, 520.0), true), true)
	for i in range(8):
		runner.assertTrue(bm.deployTroop("warriorTroop", Vector2(800.0, 540.0)), "deploy squad %d succeeds below 16 cap" % i)
	runner.assertEq(troopUnit.countActivePlayerTroops(bm.playerTroops), 16, "playerTroops capped at exactly 16")
	runner.assertTrue(not bm.canSpawnPlayerTroop(), "canSpawnPlayerTroop returns false at 16 cap")
	runner.assertTrue(not bm.deployTroop("warriorTroop", Vector2(800.0, 540.0)), "deployTroop fails at 16 cap")
	runner.assertEq(bm.summons.size(), 1, "summons tracked separately from playerTroops")
	bm.maxEnergy = 100.0
	bm.energy = 50.0

	# 2. Aura refresh order clears frameAuras before Banner Tower reapplies (no stacking across ticks).
	var bannerData: turretTemplate = catalog.getTurret("bannerTower")
	var bannerTurret: turretUnit = bm.fortress.mountedTurrets[2]
	var origTpl: turretTemplate = bannerTurret.template
	bannerTurret.setup(bannerData, 2)
	bm.hero.global_position = bannerTurret.global_position + Vector2(60.0, 20.0)
	bm.hero.rallyPoint = bm.hero.global_position
	bm.tickBattle(0.05)
	var firstBonus: float = bm.hero.statusEffects.getBuffBonus("allyDamage")
	runner.assertApprox(firstBonus, 0.20, 0.001, "Banner aura applies +0.20 allyDamage to nearby Hero")
	bm.tickBattle(0.05)
	runner.assertApprox(bm.hero.statusEffects.getBuffBonus("allyDamage"), 0.20, 0.001, "Banner aura does not stack across ticks")
	bannerTurret.setup(origTpl, 2)
	bm.tickBattle(0.05)
	runner.assertApprox(bm.hero.statusEffects.getBuffBonus("allyDamage"), 0.0, 0.001, "Banner aura clears when emitter removed")

	# 3. Reinforcement clamping inside Rect2(16, 16, 1568, 868) & ranged enemy projectile is non-melee.
	bm.spawnReinforcementEnemy("goblinRaider", Vector2(-50.0, 999.0))
	var clampedEnemy: Node2D = bm.enemies[bm.enemies.size() - 1]
	runner.assertApprox(clampedEnemy.global_position.x, 16.0, 0.1, "reinforcement X clamped >= 16")
	runner.assertApprox(clampedEnemy.global_position.y, 884.0, 0.1, "reinforcement Y clamped <= 884")

	bm.fortress.wallSpikesLevel = 3
	# Place shooter outside turret/troop range so only non-melee projectile thorn behavior is tested.
	var shooter: Node2D = spawnTestEnemy(catalog, "hexArcher", Vector2(1500.0, 80.0))
	addEnemyToBattle(bm, shooter)
	var shooterHp0: float = shooter.health.currentHp
	var fortHp0: float = bm.fortress.health.currentHp
	bm.spawnEnemyProjectile({
		"startPos": bm.fortress.global_position + Vector2(60.0, 0.0),
		"targetPos": bm.fortress.global_position,
		"target": bm.fortress,
		"targetKind": "fortress",
		"damage": 14.0,
		"speed": 600.0,
		"isMelee": false,
		"attacker": shooter,
		"enemyId": "hexArcher"
	})
	bm.tickBattle(0.3)
	runner.assertTrue(bm.fortress.health.currentHp < fortHp0, "enemy projectile damages Fortress")
	runner.assertApprox(shooter.health.currentHp, shooterHp0, 0.01, "ranged enemy projectile does NOT trigger wall thorns")

	# 4. Enemy kill awards energy + kill gold + XP gem auto-magnet -> level-up -> resume.
	var levelUpTriggered: Array = [false]
	var levelUpChoiceCount: Array = [0]
	bm.levelUpRequested.connect(func(choices: Array):
		levelUpTriggered[0] = true
		levelUpChoiceCount[0] = choices.size()
	)
	var bossLoot: Node2D = spawnTestEnemy(catalog, "ironRamBoss", Vector2(920.0, 395.0))
	var bossEnergyDrop: float = bossLoot.template.energyDrop
	var bossGoldDrop: int = bossLoot.template.goldDrop
	addEnemyToBattle(bm, bossLoot)
	var energyBeforeKill: float = bm.energy
	var killsBefore: int = bm.kills
	var goldBefore: int = bm.killGoldCollected
	bossLoot.applyIncomingDamage(99999.0)
	bm.tickBattle(0.1)
	runner.assertEq(bm.kills, killsBefore + 1, "dead enemy increments kills")
	runner.assertApprox(bm.energy, minf(bm.maxEnergy, energyBeforeKill + bossEnergyDrop), 1.0, "enemy kill drops Energy")
	runner.assertEq(bm.killGoldCollected, goldBefore + bossGoldDrop, "enemy kill collects goldDrop")
	runner.assertTrue(bm.xpGems.size() >= 1, "enemy kill spawns XP gem")
	# Tick past 0.35s pop + travel time into Fortress.
	for step in range(12):
		if bm.battleState == "levelup":
			break
		bm.tickBattle(0.1)
	runner.assertTrue(bool(levelUpTriggered[0]), "XP gem auto-magnet triggers levelUpRequested signal")
	runner.assertEq(int(levelUpChoiceCount[0]), 3, "levelUpRequested offers 3 cards")
	runner.assertEq(bm.battleState, "levelup", "battleState switches to levelup")
	bm.chooseUpgrade(bm.pendingUpgradeChoices[0])
	runner.assertEq(bm.battleState, "playing", "chooseUpgrade resumes playing state")

	# 5. Victory first-clear payout & saveManager commit.
	var levelData: levelTemplate = catalog.getLevel("level1_1")
	var expectedFirstClear: int = bm.killGoldCollected + levelData.firstClearGold
	runner.assertEq(bm.computeEndGoldPayout(true, false), expectedFirstClear, "first clear payout = killGold + firstClearGold")
	runner.assertEq(bm.computeEndGoldPayout(true, true), bm.killGoldCollected + levelData.replayGold, "replay payout = killGold + replayGold")
	bm.finalizeBattle(true)
	runner.assertEq(bm.battleState, "victory", "finalizeBattle(true) sets victory")
	runner.assertEq(saveFirst.gold, expectedFirstClear, "first-clear gold committed to save")
	runner.assertTrue(saveFirst.clearedLevels.has("level1_1"), "level1_1 marked cleared on victory")
	bm.free()

	# 6. Victory replay payout.
	var bmReplay: Node2D = makeBattle(runner, saveFirst, "level1_1")
	bmReplay.killGoldCollected = 25
	var prevGold: int = saveFirst.gold
	bmReplay.finalizeBattle(true)
	runner.assertEq(saveFirst.gold, prevGold + 25 + levelData.replayGold, "replay victory commits replayGold + killGold")
	bmReplay.free()

	# 7. Defeat partial wave payout without marking cleared.
	var saveDefeat: mockSave = mockSave.new()
	var bmDefeat: Node2D = makeBattle(runner, saveDefeat, "level1_1")
	bmDefeat.killGoldCollected = 17
	bmDefeat.waveSys.currentWaveIndex = 2
	bmDefeat.waveSys.spawnedInWave = 0
	var expectedDefeatGold: int = 17 + int(round(float(levelData.replayGold) * 0.25 * 0.5))
	runner.assertEq(bmDefeat.computeEndGoldPayout(false, false), expectedDefeatGold, "defeat payout uses replayGold * 0.25 * waveProgressRatio")
	bmDefeat.finalizeBattle(false)
	runner.assertEq(bmDefeat.battleState, "defeat", "finalizeBattle(false) sets defeat")
	runner.assertEq(saveDefeat.gold, expectedDefeatGold, "defeat commits partial gold to save")
	runner.assertTrue(not saveDefeat.clearedLevels.has("level1_1"), "defeat does NOT mark level cleared")
	bmDefeat.free()

	# 8. Fix Round 1 regressions: multi-gem queuing, defeat-before-XP-gem, and rally keep clamp.
	var bmEdge: Node2D = makeBattle(runner, mockSave.new(), "level1_1")
	clearSpawnedEnemies(bmEdge)
	bmEdge.waveSys.spawnTimer = 999.0
	var edgeLevelUpCount: Array = [0]
	var firstChoiceIds: Array[String] = []
	bmEdge.levelUpRequested.connect(func(choices: Array):
		edgeLevelUpCount[0] = int(edgeLevelUpCount[0]) + 1
		if int(edgeLevelUpCount[0]) == 1:
			for c in choices:
				firstChoiceIds.append(c.id)
	)
	var fortCenter: Vector2 = bmEdge.fortress.global_position

	# 8a. Two large XP gems arriving on the same tick fire only 1 levelUpRequested and queue gem #2.
	bmEdge.xpGems.append({"pos": fortCenter, "startPos": fortCenter, "xp": 120.0, "age": 0.5, "popDelay": 0.35, "speed": 420.0})
	bmEdge.xpGems.append({"pos": fortCenter, "startPos": fortCenter, "xp": 120.0, "age": 0.5, "popDelay": 0.35, "speed": 420.0})
	bmEdge.tickBattle(0.05)
	runner.assertEq(int(edgeLevelUpCount[0]), 1, "simultaneous gems emit levelUpRequested only once")
	runner.assertEq(bmEdge.battleState, "levelup", "battleState enters levelup on first gem")
	runner.assertEq(bmEdge.xpGems.size(), 1, "second gem remains queued until after chooseUpgrade")
	var preservedIds: Array[String] = []
	for c in bmEdge.pendingUpgradeChoices:
		preservedIds.append(c.id)
	runner.assertEq(preservedIds, firstChoiceIds, "pendingUpgradeChoices preserved without overwrite")
	bmEdge.chooseUpgrade(bmEdge.pendingUpgradeChoices[0])
	bmEdge.tickBattle(0.05)
	runner.assertEq(int(edgeLevelUpCount[0]), 2, "second queued gem triggers next level-up after resuming")
	runner.assertEq(bmEdge.xpGems.size(), 0, "second queued gem consumed after resuming")
	bmEdge.chooseUpgrade(bmEdge.pendingUpgradeChoices[0])

	# 8b. commandHeroRally clamps outside Fortress keep collision radius and ignores paused state.
	bmEdge.commandHeroRally(fortCenter)
	var rallyDist: float = bmEdge.hero.rallyPoint.distance_to(fortCenter)
	runner.assertTrue(rallyDist >= bmEdge.fortress.fortressCollisionRadius + 7.9, "commandHeroRally pushes rallyPoint outside keep collision radius")
	var rallyBeforePause: Vector2 = bmEdge.hero.rallyPoint
	bmEdge.setPaused(true)
	bmEdge.commandHeroRally(fortCenter + Vector2(300.0, 0.0))
	runner.assertEq(bmEdge.hero.rallyPoint, rallyBeforePause, "commandHeroRally ignored while paused")
	bmEdge.setPaused(false)

	# 8c. Defeat tick runs before tickXpGems so no spurious levelUpRequested fires on Fortress death.
	var defeatLevelUps: Array = [0]
	var bmDeathGem: Node2D = makeBattle(runner, mockSave.new(), "level1_1")
	clearSpawnedEnemies(bmDeathGem)
	bmDeathGem.waveSys.spawnTimer = 999.0
	bmDeathGem.levelUpRequested.connect(func(_choices: Array):
		defeatLevelUps[0] = int(defeatLevelUps[0]) + 1
	)
	var dCenter: Vector2 = bmDeathGem.fortress.global_position
	bmDeathGem.xpGems.append({"pos": dCenter, "startPos": dCenter, "xp": 120.0, "age": 0.5, "popDelay": 0.35, "speed": 420.0})
	bmDeathGem.fortress.applyHit(99999.0, null, false)
	bmDeathGem.tickBattle(0.05)
	runner.assertEq(bmDeathGem.battleState, "defeat", "Fortress death transitions to defeat")
	runner.assertEq(int(defeatLevelUps[0]), 0, "levelUpRequested must NOT emit on defeat tick")

	bmDeathGem.free()
	bmEdge.free()

	# 8d. Freed-instance regressions (mid-flight projectile target/attacker freed) + combat/HUD polish.
	var bmFreed: Node2D = makeBattle(runner, mockSave.new(), "level1_1")
	clearSpawnedEnemies(bmFreed)
	bmFreed.waveSys.spawnTimer = 999.0

	var freedFoe: enemyUnit = enemyUnit.new()
	freedFoe.setup(catalog.getEnemy("goblinRaider"), 1.0, Vector2(1040.0, 395.0))
	var freedCfg: Dictionary = {
		"turretId": "archerTower",
		"startPos": Vector2(800.0, 395.0),
		"targetPos": freedFoe.global_position,
		"target": freedFoe,
		"ownerHero": freedFoe,
		"speed": 500.0,
		"damage": 20.0,
		"damageMult": 1.0,
		"splashRadius": 0.0,
		"pierceCount": 1,
		"canHitFlying": true
	}
	var liveProj: projectileUnit = bmFreed.spawnProjectile(freedCfg)
	freedFoe.free()
	var staticHits: Array = projectileUnit.resolveImpactAt(freedCfg, Vector2(1040.0, 395.0), [], {})
	runner.assertEq(staticHits.size(), 0, "resolveImpactAt with freed target returns empty hits cleanly")
	var arrivedFreed: bool = false
	for _step in range(12):
		if liveProj.tickProjectile(0.1, [], {}):
			arrivedFreed = true
			break
	runner.assertTrue(arrivedFreed, "Homing projectile finishes cleanly after target is freed")

	# Enemy ranged projectile with freed target troop AND freed attacker settles cleanly.
	var freedTroop: troopUnit = troopUnit.new()
	freedTroop.setup(catalog.getTroop("warriorTroop"), Vector2(900.0, 395.0))
	var freedArcher: enemyUnit = enemyUnit.new()
	freedArcher.setup(catalog.getEnemy("hexArcher"), 1.0, Vector2(1100.0, 395.0))
	bmFreed.spawnEnemyProjectile({
		"startPos": Vector2(1100.0, 395.0),
		"targetPos": Vector2(900.0, 395.0),
		"target": freedTroop,
		"targetKind": "defender",
		"damage": 12.0,
		"speed": 600.0,
		"attacker": freedArcher
	})
	freedTroop.free()
	freedArcher.free()
	for _ep in range(8):
		bmFreed.tickEnemyProjectiles(0.1)
	runner.assertEq(bmFreed.enemyProjectiles.size(), 0, "Enemy projectile with freed target & attacker settles without error")

	# Hero Aegis Overdrive & Battle Enrage boost Hero and Troop attack speed.
	var baseAtkInterval: float = combatComponent.computeAttackInterval(bmFreed.hero.template.attackRate, 1.0)
	bmFreed.hero.ultimateCharge = 100.0
	bmFreed.hero.tryCastUltimate([], {}, bmFreed)
	var dummyFoe: enemyUnit = enemyUnit.new()
	bmFreed.enemyLayer.add_child(dummyFoe)
	dummyFoe.setup(catalog.getEnemy("armoredOrc"), 2.0, bmFreed.hero.global_position + Vector2(24.0, 0.0))
	bmFreed.enemies.append(dummyFoe)
	bmFreed.hero.attackCooldown = 0.0
	bmFreed.hero.tickHero(0.05, Vector2.ZERO, bmFreed.enemies, bmFreed.getCombinedMods(), bmFreed)
	runner.assertTrue(bmFreed.hero.attackCooldown < baseAtkInterval - 0.1, "Aegis Overdrive reduces Hero attackCooldown (+35% attack speed)")

	# Hero Hall cached respawn multiplier applies even when killed without passing mods.
	bmFreed.hero.tickHero(0.05, Vector2.ZERO, [], {"heroRespawnMult": 0.5}, bmFreed)
	bmFreed.hero.applyIncomingDamage(99999.0)
	runner.assertTrue(bmFreed.hero.isRespawning, "Hero enters respawn on lethal untagged hit")
	runner.assertApprox(bmFreed.hero.respawnTimer, bmFreed.hero.template.respawnTime * 0.5, 0.05, "Hero respawn honors cached Hero Hall respawn multiplier")

	# battleHudUi prevents multi-touch double-pick on Level-Up modal and caches ULT StyleBox.
	var hudCheck: battleHudUi = battleHudUi.new()
	hudCheck.ensureUiBuilt()
	var pickCounts: Array = [0]
	hudCheck.upgradeCardChosen.connect(func(_c: upgradeCardTemplate):
		pickCounts[0] = int(pickCounts[0]) + 1
	)
	var sampleChoices: Array = [catalog.getUpgrade("turretDamage"), catalog.getUpgrade("turretFireRate")]
	hudCheck.showLevelUpModal(sampleChoices)
	var cardBtns: Array[Node] = hudCheck.upgradeCardsRow.get_children()
	runner.assertEq(cardBtns.size(), 2, "showLevelUpModal builds choice buttons")
	(cardBtns[0] as Button).pressed.emit()
	(cardBtns[1] as Button).pressed.emit()
	runner.assertEq(int(pickCounts[0]), 1, "Multi-touch second upgrade press in same modal is ignored")
	hudCheck.updateFromSnapshot(bmFreed.getHudSnapshot(), 0.0)
	var firstUltStyle: StyleBox = hudCheck.ultButton.get_theme_stylebox("normal")
	hudCheck.updateFromSnapshot(bmFreed.getHudSnapshot(), 0.0)
	var secondUltStyle: StyleBox = hudCheck.ultButton.get_theme_stylebox("normal")
	runner.assertTrue(firstUltStyle == secondUltStyle, "HUD reuses cached ULT StyleBox across frames without per-frame allocation")

	hudCheck.free()
	bmFreed.free()
