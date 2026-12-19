extends RefCounted

# Unit test suite for Task 4: Reusable combat components.
# Covers healthComponent (Review Focus #3 armor clamp), statusEffectComponent,
# targetingComponent, and combatComponent math helpers without needing a scene tree.

const healthScriptPath: String = "res://scripts/components/healthComponent.gd"
const statusScriptPath: String = "res://scripts/components/statusEffectComponent.gd"
const targetingScriptPath: String = "res://scripts/components/targetingComponent.gd"
const combatScriptPath: String = "res://scripts/components/combatComponent.gd"

# Lightweight duck-typed Node2D stand-in for targeting tests.
class mockUnit extends Node2D:
	var alive: bool = true
	var flying: bool = false
	var hpRatio: float = 1.0
	var maxHp: float = 100.0
	var tauntRadius: float = 0.0

	func isAlive() -> bool:
		return alive

	func isFlyingUnit() -> bool:
		return flying

	func getHpRatio() -> float:
		return hpRatio

	func getMaxHp() -> float:
		return maxHp

	func getTauntRadius() -> float:
		return tauntRadius

func runSuite(runner: SceneTree) -> void:
	runner.runTestCase("testArmorClampAndShield", func(): testArmorClampAndShield(runner))
	runner.runTestCase("testStatusEffectsAndNonStackingAura", func(): testStatusEffectsAndNonStackingAura(runner))
	runner.runTestCase("testTargetingFlyingMinRangeAndTaunt", func(): testTargetingFlyingMinRangeAndTaunt(runner))
	runner.runTestCase("testCombatMathHelpers", func(): testCombatMathHelpers(runner))

# --- Helpers ---

func loadComponentScript(runner: SceneTree, path: String) -> Script:
	if not ResourceLoader.exists(path):
		runner.assertTrue(false, "component script must exist: " + path)
		return null
	var scriptObj: Script = load(path)
	if scriptObj == null:
		runner.assertTrue(false, "component script failed to load: " + path)
	return scriptObj

func makeMockUnit(pos: Vector2, aliveVal: bool = true, flyingVal: bool = false, hpRatioVal: float = 1.0, maxHpVal: float = 100.0, tauntVal: float = 0.0) -> mockUnit:
	var unit: mockUnit = mockUnit.new()
	unit.position = pos
	unit.alive = aliveVal
	unit.flying = flyingVal
	unit.hpRatio = hpRatioVal
	unit.maxHp = maxHpVal
	unit.tauntRadius = tauntVal
	return unit

# --- Test Cases ---

func testArmorClampAndShield(runner: SceneTree) -> void:
	var healthScript: Script = loadComponentScript(runner, healthScriptPath)
	if healthScript == null:
		return

	var hp: Node = healthScript.new()
	var damagedEvents: Array = []
	var healedEvents: Array = []
	var diedCount: Array[int] = [0]
	hp.damaged.connect(func(amount: float, remaining: float): damagedEvents.append([amount, remaining]))
	hp.healed.connect(func(amount: float, current: float): healedEvents.append([amount, current]))
	hp.died.connect(func(): diedCount[0] += 1)

	# Review Focus #3: stacked armor buffs (0.25 + 0.15 + 0.50 = 0.90, and 0.25 + 0.90 = 1.15) clamp at 0.85.
	hp.setup(100.0, 0.25)
	runner.assertApprox(hp.getEffectiveArmor(0.65, 0.0, 0.0), 0.85, 0.0001, "0.25 + 0.65 armor must clamp to 0.85")
	runner.assertApprox(hp.getEffectiveArmor(0.90, 0.0, 0.0), 0.85, 0.0001, "0.25 + 0.90 armor must clamp to 0.85")
	runner.assertApprox(hp.getEffectiveArmor(0.0, 1.0, 0.0), 0.0, 0.0001, "excess armor break must clamp to 0.0")

	var dealtCapped: float = hp.applyDamage(100.0, 0.0, 0.90, 0.0)
	runner.assertApprox(dealtCapped, 15.0, 0.0001, "100 raw dmg vs capped 0.85 armor must deal 15.0")
	runner.assertApprox(hp.currentHp, 85.0, 0.0001, "currentHp must be 85.0 after capped hit")
	runner.assertApprox(hp.lastMitigatedDamage, 15.0, 0.0001, "lastMitigatedDamage tracks mitigated hit")
	runner.assertEq(damagedEvents.size(), 1, "damaged signal emitted once for HP loss")

	# Armor pierce 0.40 on 0.50 armor -> 0.30 effective armor -> 70.0 damage from 100.0 raw.
	hp.setup(200.0, 0.50)
	runner.assertApprox(hp.getEffectiveArmor(0.0, 0.0, 0.40), 0.30, 0.0001, "0.40 pierce halves 0.50 armor to 0.30")
	var dealtPierced: float = hp.applyDamage(100.0, 0.40, 0.0, 0.0)
	runner.assertApprox(dealtPierced, 70.0, 0.0001, "100 raw dmg with 0.40 pierce vs 0.50 armor deals 70.0")
	runner.assertApprox(hp.currentHp, 130.0, 0.0001, "currentHp drops to 130.0")

	# Shield absorption: absorb 20 of 30 leaving 10, then 25 breaks 10 and deals 15 HP loss.
	hp.setup(100.0, 0.0)
	damagedEvents.clear()
	hp.grantShield(30.0)
	var absorbedHit: float = hp.applyDamage(20.0)
	runner.assertApprox(absorbedHit, 0.0, 0.0001, "full shield absorb returns 0.0 HP loss")
	runner.assertApprox(hp.shieldHp, 10.0, 0.0001, "shieldHp drops from 30.0 to 10.0")
	runner.assertApprox(hp.currentHp, 100.0, 0.0001, "currentHp unchanged when shield absorbs full hit")
	runner.assertEq(damagedEvents.size(), 0, "damaged signal not emitted on 0 HP loss")

	var overflowHit: float = hp.applyDamage(25.0)
	runner.assertApprox(overflowHit, 15.0, 0.0001, "25 dmg through 10 shield deals 15.0 HP loss")
	runner.assertApprox(hp.shieldHp, 0.0, 0.0001, "shieldHp depleted to 0.0")
	runner.assertApprox(hp.currentHp, 85.0, 0.0001, "currentHp drops to 85.0")

	# Invincibility blocks HP and shield loss completely and preserves longest remaining timer.
	hp.grantShield(10.0)
	hp.setInvincible(3.0)
	runner.assertTrue(hp.isInvincible(), "isInvincible must be true after setInvincible(3.0)")
	var blockedHit: float = hp.applyDamage(50.0)
	runner.assertApprox(blockedHit, 0.0, 0.0001, "invincible applyDamage returns 0.0")
	runner.assertApprox(hp.shieldHp, 10.0, 0.0001, "invincible hit does not consume shieldHp")
	runner.assertApprox(hp.currentHp, 85.0, 0.0001, "invincible hit does not reduce currentHp")
	hp.tick(2.0)
	hp.setInvincible(0.5)
	runner.assertApprox(hp.invincibleTimer, 1.0, 0.0001, "setInvincible keeps longer timer")
	hp.tick(1.5)
	runner.assertTrue(not hp.isInvincible(), "invincibility expires after ticking past timer")

	# Heal, increaseMaxHp, hpRatio, and death guard.
	var healedAmt: float = hp.heal(30.0)
	runner.assertApprox(healedAmt, 15.0, 0.0001, "heal clamps at maxHp and returns actual healed")
	runner.assertEq(healedEvents.size(), 1, "healed signal emitted once")
	hp.increaseMaxHp(50.0, true)
	runner.assertApprox(hp.maxHp, 150.0, 0.0001, "increaseMaxHp raises maxHp")
	runner.assertApprox(hp.currentHp, 150.0, 0.0001, "increaseMaxHp heals same amount when requested")
	hp.increaseMaxHp(50.0, false)
	runner.assertApprox(hp.maxHp, 200.0, 0.0001, "increaseMaxHp raises maxHp without healing")
	runner.assertApprox(hp.currentHp, 150.0, 0.0001, "currentHp stays 150.0 when healSameAmount is false")
	runner.assertApprox(hp.getHpRatio(), 0.75, 0.0001, "getHpRatio returns 150/200 = 0.75")

	hp.shieldHp = 0.0
	var lethalHit: float = hp.applyDamage(999.0)
	runner.assertApprox(lethalHit, 150.0, 0.0001, "lethal hit reports actual HP lost")
	runner.assertTrue(hp.isDead, "isDead must be true at 0 HP")
	runner.assertEq(diedCount[0], 1, "died signal emitted once")
	runner.assertApprox(hp.applyDamage(50.0), 0.0, 0.0001, "dead target ignores further damage")
	runner.assertApprox(hp.heal(50.0), 0.0, 0.0001, "dead target ignores heal")
	runner.assertEq(diedCount[0], 1, "died signal does not fire twice")

	hp.free()

func testStatusEffectsAndNonStackingAura(runner: SceneTree) -> void:
	var statusScript: Script = loadComponentScript(runner, statusScriptPath)
	if statusScript == null:
		return

	var status: Node = statusScript.new()

	# Normal freeze stays 2.8s.
	status.applyFreeze(2.8, false)
	runner.assertTrue(status.isFrozen(), "normal freeze active")
	runner.assertTrue(status.isImmobilized(), "freeze immobilizes unit")
	runner.assertTrue(status.isChilledOrFrozen(), "freeze sets chilledOrFrozen")
	runner.assertApprox(status.getSpeedMultiplier(), 0.0, 0.0001, "frozen speed multiplier is 0.0")
	runner.assertApprox(status.freezeTimer, 2.8, 0.001, "normal freeze duration is 2.8s")
	status.tick(2.9)
	runner.assertTrue(not status.isFrozen(), "normal freeze expires cleanly")
	runner.assertApprox(status.getSpeedMultiplier(), 1.0, 0.0001, "speed returns to 1.0 after freeze")

	# Boss freeze & stun scale 2.8s -> 1.2s.
	status.applyFreeze(2.8, true)
	runner.assertApprox(status.freezeTimer, 1.2, 0.001, "boss freeze scales 2.8s to 1.2s")
	status.tick(1.3)
	runner.assertTrue(not status.isFrozen(), "boss freeze expires after 1.3s")

	status.applyStun(2.8, true)
	runner.assertTrue(status.isStunned(), "boss stun active")
	runner.assertTrue(status.isImmobilized(), "stun immobilizes unit")
	runner.assertApprox(status.stunTimer, 1.2, 0.001, "boss stun scales 2.8s to 1.2s")
	status.tick(1.3)
	runner.assertTrue(not status.isStunned(), "boss stun expires cleanly")

	# Slow clamps at 0.85 and retains strongest active slow.
	status.applySlow(0.30, 1.0)
	status.applySlow(0.95, 2.0)
	runner.assertTrue(status.isChilledOrFrozen(), "slow sets chilledOrFrozen")
	runner.assertApprox(status.getSpeedMultiplier(), 0.15, 0.0001, "slow clamps to 0.85 leaving 0.15 speed")
	status.applySlow(0.20, 0.5)
	runner.assertApprox(status.getSpeedMultiplier(), 0.15, 0.0001, "weaker slow does not overwrite stronger slow")
	status.tick(2.1)
	runner.assertApprox(status.getSpeedMultiplier(), 1.0, 0.0001, "slow expires and restores speed")

	# Burn ticks 10.0 dps for 2.0s (5.0 dmg per 0.5s tick) and stops after expiring.
	status.applyBurn(10.0, 2.0)
	runner.assertTrue(status.isBurning(), "burn active after applyBurn")
	var totalBurn: float = 0.0
	for _i in range(4):
		var tickDmg: float = status.tick(0.5)
		runner.assertApprox(tickDmg, 5.0, 0.0001, "burn tick deals 5.0 over 0.5s")
		totalBurn += tickDmg
	runner.assertApprox(totalBurn, 20.0, 0.0001, "total burn over 2.0s equals 20.0")
	runner.assertTrue(not status.isBurning(), "burn expires after 2.0s")
	runner.assertApprox(status.tick(0.5), 0.0, 0.0001, "expired burn deals 0.0")

	# Partial final burn tick caps to remaining duration.
	status.applyBurn(10.0, 0.2)
	runner.assertApprox(status.tick(0.5), 2.0, 0.0001, "partial burn tick caps at remaining duration")

	# Armor break lifecycle.
	status.applyArmorBreak(0.15, 1.5)
	runner.assertApprox(status.getArmorBreak(), 0.15, 0.0001, "armorBreak returns active amount")
	status.tick(1.6)
	runner.assertApprox(status.getArmorBreak(), 0.0, 0.0001, "armorBreak resets after expiring")

	# Non-stacking aura + timed buff combined cleanly.
	status.setAuraBonus("turretSpeed", 0.20)
	status.setAuraBonus("turretSpeed", 0.20)
	status.setAuraBonus("turretSpeed", 0.15)
	runner.assertApprox(status.getBuffBonus("turretSpeed"), 0.20, 0.0001, "duplicate banner auras do not stack")
	status.applyTimedBuff("turretSpeed", 0.55, 6.0)
	runner.assertApprox(status.getBuffBonus("turretSpeed"), 0.75, 0.0001, "timed buff adds to non-stacking aura")
	status.clearFrameAuras()
	runner.assertApprox(status.getBuffBonus("turretSpeed"), 0.55, 0.0001, "clearFrameAuras resets aura while keeping timed buff")
	status.tick(6.1)
	runner.assertApprox(status.getBuffBonus("turretSpeed"), 0.0, 0.0001, "timed buff expires cleanly")

	# resetAll clears all state.
	status.applyFreeze(2.0)
	status.applyBurn(5.0, 2.0)
	status.setAuraBonus("allyDamage", 0.20)
	status.resetAll()
	runner.assertTrue(not status.isImmobilized(), "resetAll clears freeze/stun")
	runner.assertTrue(not status.isBurning(), "resetAll clears burn")
	runner.assertApprox(status.getBuffBonus("allyDamage"), 0.0, 0.0001, "resetAll clears auras")

	status.free()

func testTargetingFlyingMinRangeAndTaunt(runner: SceneTree) -> void:
	var targetingScript: Script = loadComponentScript(runner, targetingScriptPath)
	if targetingScript == null:
		return

	var origin: Vector2 = Vector2.ZERO
	var unitsToFree: Array[Node] = []

	# Flying filter check.
	var flyer: mockUnit = makeMockUnit(Vector2(100, 0), true, true, 1.0, 80.0)
	var ground: mockUnit = makeMockUnit(Vector2(150, 0), true, false, 1.0, 100.0)
	var deadGround: mockUnit = makeMockUnit(Vector2(40, 0), false, false, 0.0, 100.0)
	unitsToFree.append_array([flyer, ground, deadGround])

	var groundPick: Node2D = targetingScript.selectTarget(origin, [flyer, ground, deadGround], 300.0, 0.0, false, "nearest", false)
	runner.assertEq(groundPick, ground, "ground-only turret skips flying and dead targets")
	var airPick: Node2D = targetingScript.selectTarget(origin, [flyer, ground], 300.0, 0.0, true, "nearest", false)
	runner.assertEq(airPick, flyer, "anti-air turret picks nearest flying target")

	# Mortar minRange blind zone check.
	var tooClose: mockUnit = makeMockUnit(Vector2(80, 0), true, false, 1.0, 100.0)
	var mortarTarget: mockUnit = makeMockUnit(Vector2(220, 0), true, false, 1.0, 100.0)
	unitsToFree.append_array([tooClose, mortarTarget])
	var mortarPick: Node2D = targetingScript.selectTarget(origin, [tooClose, mortarTarget], 410.0, 140.0, false, "nearest", false)
	runner.assertEq(mortarPick, mortarTarget, "mortar skips 80px target inside 140px minRange")

	# Healer lowestAllyHp priority check.
	var healthyClose: mockUnit = makeMockUnit(Vector2(40, 0), true, false, 0.90, 100.0)
	var hurtFar: mockUnit = makeMockUnit(Vector2(150, 0), true, false, 0.30, 100.0)
	unitsToFree.append_array([healthyClose, hurtFar])
	var healPick: Node2D = targetingScript.selectTarget(origin, [healthyClose, hurtFar], 200.0, 0.0, true, "lowestAllyHp", false)
	runner.assertEq(healPick, hurtFar, "healer picks 30% HP ally over closer 90% HP ally")

	# Strongest priority check.
	var weakClose: mockUnit = makeMockUnit(Vector2(50, 0), true, false, 1.0, 50.0)
	var bossFar: mockUnit = makeMockUnit(Vector2(180, 0), true, false, 1.0, 1100.0)
	unitsToFree.append_array([weakClose, bossFar])
	var strongPick: Node2D = targetingScript.selectTarget(origin, [weakClose, bossFar], 250.0, 0.0, true, "strongest", false)
	runner.assertEq(strongPick, bossFar, "strongest priority selects highest maxHp target")

	# Taunt override check.
	var warriorClose: mockUnit = makeMockUnit(Vector2(45, 0), true, false, 1.0, 100.0, 0.0)
	var tankTaunt: mockUnit = makeMockUnit(Vector2(110, 0), true, false, 1.0, 320.0, 135.0)
	var tankOutOfTaunt: mockUnit = makeMockUnit(Vector2(160, 0), true, false, 1.0, 320.0, 135.0)
	unitsToFree.append_array([warriorClose, tankTaunt, tankOutOfTaunt])
	var tauntedPick: Node2D = targetingScript.selectTarget(origin, [warriorClose, tankTaunt], 300.0, 0.0, false, "nearest", true)
	runner.assertEq(tauntedPick, tankTaunt, "taunt override selects tank at 110px (tauntRadius 135px) over warrior at 45px")
	var noTauntReachPick: Node2D = targetingScript.selectTarget(origin, [warriorClose, tankOutOfTaunt], 300.0, 0.0, false, "nearest", true)
	runner.assertEq(noTauntReachPick, warriorClose, "tank outside tauntRadius falls back to nearest warrior")

	# findTargetsInRadius check.
	var inRad: Array = targetingScript.findTargetsInRadius(origin, [flyer, ground, deadGround, warriorClose], 120.0, false)
	runner.assertEq(inRad.size(), 1, "findTargetsInRadius excludes dead, flying, and out-of-range targets")
	runner.assertEq(inRad[0], warriorClose, "findTargetsInRadius returns ground warrior inside 120px")

	# findChainTargets check (up to 3 unique enemies).
	var c1: mockUnit = makeMockUnit(Vector2(0, 0))
	var c2: mockUnit = makeMockUnit(Vector2(60, 0))
	var c3: mockUnit = makeMockUnit(Vector2(120, 0))
	var c4: mockUnit = makeMockUnit(Vector2(180, 0))
	var cFar: mockUnit = makeMockUnit(Vector2(500, 0))
	unitsToFree.append_array([c1, c2, c3, c4, cFar])
	var chain: Array = targetingScript.findChainTargets(c1, [c1, c2, c3, c4, cFar], 3, 90.0, true)
	runner.assertEq(chain.size(), 3, "findChainTargets returns exactly 3 enemies")
	runner.assertEq(chain[0], c1, "chain starts at startTarget")
	runner.assertEq(chain[1], c2, "chain jumps to nearest second target")
	runner.assertEq(chain[2], c3, "chain jumps to unique third target")

	for unit in unitsToFree:
		unit.free()

func testCombatMathHelpers(runner: SceneTree) -> void:
	var combatScript: Script = loadComponentScript(runner, combatScriptPath)
	if combatScript == null:
		return

	# Shatter Focus 1.6x crit & Ballista 1.5x boss multipliers.
	runner.assertApprox(combatScript.computeDamage(20.0), 20.0, 0.0001, "base damage unaltered")
	runner.assertApprox(combatScript.computeDamage(20.0, 1.0, true, false, 1.0), 32.0, 0.0001, "Shatter Focus applies 1.6x crit")
	runner.assertApprox(combatScript.computeDamage(45.0, 1.0, false, true, 1.5), 67.5, 0.0001, "Ballista applies 1.5x boss multiplier")
	runner.assertApprox(combatScript.computeDamage(45.0, 1.0, true, true, 1.5), 108.0, 0.0001, "chilled crit and boss mult combine cleanly")
	runner.assertApprox(combatScript.computeDamage(-5.0), 0.0, 0.0001, "negative base damage clamps to 0.0")

	# Lifesteal 25% helper.
	runner.assertApprox(combatScript.computeLifesteal(80.0, 0.25), 20.0, 0.0001, "25% lifesteal on 80 HP dmg equals 20.0")
	runner.assertApprox(combatScript.computeLifesteal(0.0, 0.25), 0.0, 0.0001, "lifesteal on 0 dmg equals 0.0")

	# Safe attack interval clamp avoiding divide-by-zero.
	runner.assertApprox(combatScript.computeAttackInterval(2.0, 1.0), 0.5, 0.0001, "2.0 attack rate yields 0.5s interval")
	runner.assertApprox(combatScript.computeAttackInterval(0.0, 1.0), 20.0, 0.0001, "zero base rate clamps safely to 0.05 (20.0s)")
	runner.assertApprox(combatScript.computeAttackInterval(2.0, 0.0), 20.0, 0.0001, "zero rate multiplier clamps safely to 0.05 (20.0s)")

	# Elemental Mage 3-element cycle: fire -> frost -> lightning -> fire.
	var step0: Dictionary = combatScript.computeElementCycleNext(0)
	var step1: Dictionary = combatScript.computeElementCycleNext(1)
	var step2: Dictionary = combatScript.computeElementCycleNext(2)
	var step3: Dictionary = combatScript.computeElementCycleNext(3)
	runner.assertEq(step0.get("element", ""), "fire", "cycle 0 is fire")
	runner.assertEq(step0.get("status", ""), "burn", "cycle 0 status is burn")
	runner.assertEq(step0.get("nextIndex", -1), 1, "cycle 0 nextIndex is 1")
	runner.assertEq(step1.get("element", ""), "frost", "cycle 1 is frost")
	runner.assertEq(step1.get("status", ""), "slow", "cycle 1 status is slow")
	runner.assertEq(step1.get("nextIndex", -1), 2, "cycle 1 nextIndex is 2")
	runner.assertEq(step2.get("element", ""), "lightning", "cycle 2 is lightning")
	runner.assertEq(step2.get("status", ""), "miniChain", "cycle 2 status is miniChain")
	runner.assertEq(step2.get("nextIndex", -1), 0, "cycle 2 nextIndex wraps to 0")
	runner.assertEq(step3.get("element", ""), "fire", "cycle 3 wraps to fire")
