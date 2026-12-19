class_name upgradeSystem
extends Node

# In-run roguelite XP progression, level-up choice rolling, and modifier/combo tracking.
# Supports all 8 stackable standard cards and all 6 unique purple Combo Synergy cards.

const baseXpNeeded: float = 65.0
const xpGrowthMult: float = 1.32
const minCooldownScale: float = 0.1

# --- State Properties ---
var level: int = 1
var currentXp: float = 0.0
var xpNeeded: float = baseXpNeeded
var cardStacks: Dictionary = {}
var ownedCombos: Dictionary = {}
var mods: Dictionary = {}
var rng: RandomNumberGenerator = null

# --- Lifecycle & Setup ---

func _init() -> void:
	rng = RandomNumberGenerator.new()
	rng.randomize()

func setup() -> void:
	level = 1
	currentXp = 0.0
	xpNeeded = baseXpNeeded
	cardStacks.clear()
	ownedCombos.clear()
	mods = {
		"turretFireRateMult": 1.0,
		"turretDamageMult": 1.0,
		"heroDamageMult": 1.0,
		"heroSpeedMult": 1.0,
		"troopHpMult": 1.0,
		"troopDamageMult": 1.0,
		"spellDamageMult": 1.0,
		"spellCooldownMult": 1.0,
		"energyRegenMult": 1.0,
		"heroUltChargeMult": 1.0
	}
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()

func getCatalog() -> Node:
	var mainLoop: MainLoop = Engine.get_main_loop()
	if mainLoop is SceneTree:
		return (mainLoop as SceneTree).root.get_node_or_null("gameCatalog")
	return get_node_or_null("/root/gameCatalog")

# --- XP & Level-Up Progression ---

func addXp(amount: float) -> bool:
	if amount <= 0.0:
		return false
	currentXp += amount
	if currentXp >= xpNeeded:
		currentXp = maxf(0.0, currentXp - xpNeeded)
		level += 1
		xpNeeded = roundf(xpNeeded * xpGrowthMult)
		return true
	return false

func getXpRatio() -> float:
	return clampf(currentXp / maxf(1.0, xpNeeded), 0.0, 1.0)

# --- Card Choice Rolling ---

# Returns up to 3 distinct cards below maxStacks; guarantees 1 combo card at Lv 2+ if any remain.
func rollThreeChoices(rngOverride: RandomNumberGenerator = null) -> Array[upgradeCardTemplate]:
	var catalog: Node = getCatalog()
	var choices: Array[upgradeCardTemplate] = []
	if catalog == null:
		return choices

	var activeRng: RandomNumberGenerator = rngOverride if rngOverride != null else rng
	if activeRng == null:
		activeRng = RandomNumberGenerator.new()
		activeRng.randomize()

	var allCards: Array[upgradeCardTemplate] = catalog.getAllUpgrades()
	var standardPool: Array[upgradeCardTemplate] = []
	var comboPool: Array[upgradeCardTemplate] = []

	for card in allCards:
		var stacks: int = int(cardStacks.get(card.id, 0))
		if stacks >= card.maxStacks:
			continue
		if card.isCombo:
			comboPool.append(card)
		else:
			standardPool.append(card)

	shuffleCardArray(standardPool, activeRng)
	shuffleCardArray(comboPool, activeRng)

	# Guarantee 1 unowned combo card at level 2+ whenever one is available.
	if level >= 2 and not comboPool.is_empty():
		choices.append(comboPool.pop_front())

	var remainingPool: Array[upgradeCardTemplate] = []
	remainingPool.assign(standardPool)
	for comboCard in comboPool:
		remainingPool.append(comboCard)
	shuffleCardArray(remainingPool, activeRng)

	for candidate in remainingPool:
		if choices.size() >= 3:
			break
		if not choices.has(candidate):
			choices.append(candidate)

	shuffleCardArray(choices, activeRng)
	return choices

func shuffleCardArray(items: Array[upgradeCardTemplate], activeRng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var swapIdx: int = activeRng.randi_range(0, i)
		var temp: upgradeCardTemplate = items[i]
		items[i] = items[swapIdx]
		items[swapIdx] = temp

# --- Upgrade Application & Queries ---

func applyUpgrade(card: upgradeCardTemplate, battleRef: Object = null) -> void:
	if card == null:
		return
	if mods.is_empty():
		setup()

	cardStacks[card.id] = int(cardStacks.get(card.id, 0)) + 1
	var statMods: Dictionary = card.statModifiers

	if statMods.has("turretFireRateBonus"):
		mods["turretFireRateMult"] = float(mods["turretFireRateMult"]) + float(statMods["turretFireRateBonus"])
	if statMods.has("turretDamageBonus"):
		mods["turretDamageMult"] = float(mods["turretDamageMult"]) + float(statMods["turretDamageBonus"])
	if statMods.has("heroDamageBonus"):
		mods["heroDamageMult"] = float(mods["heroDamageMult"]) + float(statMods["heroDamageBonus"])
	if statMods.has("heroSpeedBonus"):
		mods["heroSpeedMult"] = float(mods["heroSpeedMult"]) + float(statMods["heroSpeedBonus"])
	if statMods.has("troopHpBonus"):
		mods["troopHpMult"] = float(mods["troopHpMult"]) + float(statMods["troopHpBonus"])
	if statMods.has("troopDamageBonus"):
		mods["troopDamageMult"] = float(mods["troopDamageMult"]) + float(statMods["troopDamageBonus"])
	if statMods.has("spellDamageBonus"):
		mods["spellDamageMult"] = float(mods["spellDamageMult"]) + float(statMods["spellDamageBonus"])
	if statMods.has("spellCooldownReduction"):
		mods["spellCooldownMult"] = maxf(minCooldownScale, float(mods["spellCooldownMult"]) - float(statMods["spellCooldownReduction"]))
	if statMods.has("energyRegenBonus"):
		mods["energyRegenMult"] = float(mods["energyRegenMult"]) + float(statMods["energyRegenBonus"])
	if statMods.has("heroUltChargeBonus"):
		mods["heroUltChargeMult"] = float(mods["heroUltChargeMult"]) + float(statMods["heroUltChargeBonus"])

	# Instant Fortress HP expansion and repair (fortressRepairHp).
	if battleRef != null and "fortress" in battleRef and battleRef.fortress != null and is_instance_valid(battleRef.fortress):
		var fortHealth: healthComponent = battleRef.fortress.health
		if fortHealth != null and is_instance_valid(fortHealth):
			var bonusMaxHp: float = float(statMods.get("fortressMaxHpBonus", 0.0))
			var healAmt: float = float(statMods.get("fortressHealInstant", 0.0))
			if bonusMaxHp > 0.0:
				fortHealth.increaseMaxHp(bonusMaxHp, false)
			if healAmt > 0.0:
				fortHealth.heal(healAmt)

	# Instant Hero percentage heal (heroMightHeal).
	if battleRef != null and "hero" in battleRef and battleRef.hero != null and is_instance_valid(battleRef.hero):
		var heroHealth: healthComponent = battleRef.hero.health
		if heroHealth != null and is_instance_valid(heroHealth):
			var healPct: float = float(statMods.get("heroHealPercent", 0.0))
			if healPct > 0.0:
				heroHealth.heal(heroHealth.maxHp * healPct)

	if card.isCombo and not card.synergyFlagId.is_empty():
		ownedCombos[card.synergyFlagId] = true

func getMods() -> Dictionary:
	if mods.is_empty():
		setup()
	return mods.duplicate()

func hasCombo(synergyId: String) -> bool:
	return bool(ownedCombos.get(synergyId, false))

func getOwnedComboList() -> Array[String]:
	var result: Array[String] = []
	for key in ownedCombos.keys():
		if bool(ownedCombos[key]):
			result.append(str(key))
	return result
