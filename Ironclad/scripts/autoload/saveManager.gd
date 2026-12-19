extends Node

# Persistent JSON save manager autoload for Ironclad Build 1.
# Handles starter defaults, schema validation/recovery, unlocks, loadout, and meta upgrades.
# Note: intentionally omits class_name to avoid colliding with the autoload singleton name.

const defaultSavePath: String = "user://ironclad_save.json"
const currentSchemaVersion: int = 1
const maxFortressTier: int = 3
const maxWallLevel: int = 3
const equippedTroopCount: int = 3
const equippedSpellCount: int = 2

const wallReinforceCosts: Array[int] = [80, 140, 220]
const wallSpikesCosts: Array[int] = [90, 160, 250]

const starterHeroes: Array[String] = ["knightHero"]
const starterTroops: Array[String] = ["warriorTroop", "archerTroop", "spearmanTroop"]
const starterTurrets: Array[String] = ["archerTower", "cannonTower"]
const starterSpells: Array[String] = ["fireNova", "fortressDefense"]
const starterFacilities: Array[String] = ["barracksFacility"]
const starterTurretPads: Array[String] = ["archerTower", "cannonTower", "archerTower", "cannonTower"]

# Active save path (tests can override to avoid touching user://ironclad_save.json).
var savePath: String = defaultSavePath

# --- Persisted Save State ---
var schemaVersion: int = currentSchemaVersion
var gold: int = 0
var fortressTier: int = 1
var wallReinforceLevel: int = 0
var wallSpikesLevel: int = 0
var tutorialCompleted: bool = false
var sandboxUnlockAll: bool = false
var defaultManualHero: bool = false
var masterVolume: float = 0.8

var unlockedHeroes: Array[String] = []
var unlockedTroops: Array[String] = []
var unlockedTurrets: Array[String] = []
var unlockedSpells: Array[String] = []
var unlockedFacilities: Array[String] = []

var facilityLevels: Dictionary = {}
var slottedFacilities: Array[String] = []
var turretPads: Array[String] = []

var equippedHero: String = "knightHero"
var equippedTroops: Array[String] = []
var equippedSpells: Array[String] = []
var clearedLevels: Array[String] = []

# --- Lifecycle ---

func _ready() -> void:
	applyStarterDefaults()
	loadSave()

func getCatalog() -> Node:
	return get_node_or_null("/root/gameCatalog")

# --- Defaults & Disk Persistence ---

func applyStarterDefaults() -> void:
	schemaVersion = currentSchemaVersion
	gold = 0
	fortressTier = 1
	wallReinforceLevel = 0
	wallSpikesLevel = 0
	tutorialCompleted = false
	sandboxUnlockAll = false
	defaultManualHero = false
	masterVolume = 0.8

	unlockedHeroes.assign(starterHeroes)
	unlockedTroops.assign(starterTroops)
	unlockedTurrets.assign(starterTurrets)
	unlockedSpells.assign(starterSpells)
	unlockedFacilities.assign(starterFacilities)

	facilityLevels = {"barracksFacility": 1}
	slottedFacilities.assign(["barracksFacility"])
	turretPads.assign(starterTurretPads)

	equippedHero = "knightHero"
	equippedTroops.assign(starterTroops)
	equippedSpells.assign(starterSpells)
	clearedLevels.clear()
	syncSlotsToTier()

func resetSave(persist: bool = false) -> void:
	applyStarterDefaults()
	if persist:
		saveToDisk()

func loadSave(pathOverride: String = "") -> bool:
	var targetPath: String = pathOverride if not pathOverride.is_empty() else savePath
	applyStarterDefaults()

	if not FileAccess.file_exists(targetPath):
		return false

	var file: FileAccess = FileAccess.open(targetPath, FileAccess.READ)
	if file == null:
		return false

	var rawText: String = file.get_as_text()
	file.close()

	var parser: JSON = JSON.new()
	if parser.parse(rawText) != OK or not (parser.data is Dictionary):
		applyStarterDefaults()
		return false

	var data: Dictionary = parser.data
	if not isValidSchemaVersion(data):
		applyStarterDefaults()
		return false

	applySanitizedData(data)
	return true

func saveToDisk(pathOverride: String = "") -> bool:
	var targetPath: String = pathOverride if not pathOverride.is_empty() else savePath
	var file: FileAccess = FileAccess.open(targetPath, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(serializeToDictionary(), "\t"))
	file.close()
	return true

func serializeToDictionary() -> Dictionary:
	return {
		"schemaVersion": currentSchemaVersion,
		"gold": gold,
		"fortressTier": fortressTier,
		"wallReinforceLevel": wallReinforceLevel,
		"wallSpikesLevel": wallSpikesLevel,
		"tutorialCompleted": tutorialCompleted,
		"sandboxUnlockAll": sandboxUnlockAll,
		"defaultManualHero": defaultManualHero,
		"masterVolume": masterVolume,
		"unlockedHeroes": unlockedHeroes.duplicate(),
		"unlockedTroops": unlockedTroops.duplicate(),
		"unlockedTurrets": unlockedTurrets.duplicate(),
		"unlockedSpells": unlockedSpells.duplicate(),
		"unlockedFacilities": unlockedFacilities.duplicate(),
		"facilityLevels": facilityLevels.duplicate(true),
		"slottedFacilities": slottedFacilities.duplicate(),
		"turretPads": turretPads.duplicate(),
		"equippedHero": equippedHero,
		"equippedTroops": equippedTroops.duplicate(),
		"equippedSpells": equippedSpells.duplicate(),
		"clearedLevels": clearedLevels.duplicate()
	}

# --- Save Validation & Recovery ---

func isValidSchemaVersion(data: Dictionary) -> bool:
	if not data.has("schemaVersion"):
		return true
	var rawVer: Variant = data["schemaVersion"]
	if typeof(rawVer) != TYPE_INT and typeof(rawVer) != TYPE_FLOAT:
		return false
	return float(rawVer) == float(currentSchemaVersion)

func applySanitizedData(data: Dictionary) -> void:
	schemaVersion = currentSchemaVersion
	gold = maxi(0, readInt(data, "gold", 0))
	fortressTier = clampi(readInt(data, "fortressTier", 1), 1, maxFortressTier)
	wallReinforceLevel = clampi(readInt(data, "wallReinforceLevel", 0), 0, maxWallLevel)
	wallSpikesLevel = clampi(readInt(data, "wallSpikesLevel", 0), 0, maxWallLevel)
	tutorialCompleted = readBool(data, "tutorialCompleted", false)
	sandboxUnlockAll = readBool(data, "sandboxUnlockAll", false)
	defaultManualHero = readBool(data, "defaultManualHero", false)
	masterVolume = clampf(readFloat(data, "masterVolume", 0.8), 0.0, 1.0)

	# Restore owned unlock arrays and guarantee starter items stay unlocked.
	unlockedHeroes = sanitizeIdArray(data.get("unlockedHeroes", []), "hero", starterHeroes)
	unlockedTroops = sanitizeIdArray(data.get("unlockedTroops", []), "troop", starterTroops)
	unlockedTurrets = sanitizeIdArray(data.get("unlockedTurrets", []), "turret", starterTurrets)
	unlockedSpells = sanitizeIdArray(data.get("unlockedSpells", []), "spell", starterSpells)
	unlockedFacilities = sanitizeIdArray(data.get("unlockedFacilities", []), "facility", starterFacilities)

	# Sanitize facility levels and ensure every owned facility is at least Lv 1.
	facilityLevels = {}
	var rawLevels: Variant = data.get("facilityLevels", {})
	if rawLevels is Dictionary:
		for key in rawLevels.keys():
			if typeof(key) != TYPE_STRING:
				continue
			var facId: String = key
			if not itemExistsInCatalog("facility", facId):
				continue
			var lvVal: int = readInt(rawLevels, facId, 1)
			facilityLevels[facId] = clampi(lvVal, 1, 3)
	for facId in unlockedFacilities:
		if not facilityLevels.has(facId):
			facilityLevels[facId] = 1

	# Sanitize turret pads (preserving duplicates) and slotted facilities (unique).
	var padCount: int = getTierPadCount(fortressTier)
	var rawPads: Variant = data.get("turretPads", null)
	if rawPads is Array:
		turretPads = []
		for i in range(padCount):
			var rawId: Variant = rawPads[i] if i < rawPads.size() else ""
			if typeof(rawId) == TYPE_STRING and not str(rawId).is_empty() and isUnlockedOrSandbox("turret", str(rawId)):
				turretPads.append(str(rawId))
			else:
				turretPads.append("")
	else:
		turretPads.assign(starterTurretPads)

	var slotCount: int = getTierFacilitySlotCount(fortressTier)
	var rawSlots: Variant = data.get("slottedFacilities", null)
	if rawSlots is Array:
		slottedFacilities = []
		var seenFacilities: Array[String] = []
		for i in range(slotCount):
			var rawSlot: Variant = rawSlots[i] if i < rawSlots.size() else ""
			var facId: String = str(rawSlot) if typeof(rawSlot) == TYPE_STRING else ""
			if not facId.is_empty() and isUnlockedOrSandbox("facility", facId) and not seenFacilities.has(facId):
				slottedFacilities.append(facId)
				seenFacilities.append(facId)
			else:
				slottedFacilities.append("")
	else:
		slottedFacilities.assign(["barracksFacility"])

	syncSlotsToTier()

	# Sanitize equipped loadout IDs and backfill invalid entries cleanly.
	var candidateHero: String = str(data.get("equippedHero", "")) if typeof(data.get("equippedHero", "")) == TYPE_STRING else ""
	if not candidateHero.is_empty() and isUnlockedOrSandbox("hero", candidateHero):
		equippedHero = candidateHero
	else:
		equippedHero = "knightHero"

	equippedTroops = sanitizeLoadoutArray(data.get("equippedTroops", []), "troop", equippedTroopCount, unlockedTroops, starterTroops)
	equippedSpells = sanitizeLoadoutArray(data.get("equippedSpells", []), "spell", equippedSpellCount, unlockedSpells, starterSpells)

	# Sanitize cleared level IDs against catalog.
	clearedLevels = []
	var rawCleared: Variant = data.get("clearedLevels", [])
	if rawCleared is Array:
		for entry in rawCleared:
			if typeof(entry) == TYPE_STRING and itemExistsInCatalog("level", str(entry)) and not clearedLevels.has(str(entry)):
				clearedLevels.append(str(entry))

func sanitizeIdArray(rawVal: Variant, category: String, guaranteedStarter: Array[String]) -> Array[String]:
	var cleaned: Array[String] = []
	for starterId in guaranteedStarter:
		if not cleaned.has(starterId):
			cleaned.append(starterId)
	if rawVal is Array:
		for entry in rawVal:
			if typeof(entry) != TYPE_STRING:
				continue
			var idStr: String = str(entry)
			if itemExistsInCatalog(category, idStr) and not cleaned.has(idStr):
				cleaned.append(idStr)
	return cleaned

func sanitizeLoadoutArray(rawVal: Variant, category: String, targetSize: int, unlockedPool: Array[String], fallbackPool: Array[String]) -> Array[String]:
	var result: Array[String] = []
	if rawVal is Array:
		for entry in rawVal:
			if result.size() >= targetSize:
				break
			if typeof(entry) != TYPE_STRING:
				continue
			var idStr: String = str(entry)
			if isUnlockedOrSandbox(category, idStr) and not result.has(idStr):
				result.append(idStr)
	for candidate in unlockedPool:
		if result.size() >= targetSize:
			break
		if not result.has(candidate):
			result.append(candidate)
	for candidate in fallbackPool:
		if result.size() >= targetSize:
			break
		if not result.has(candidate):
			result.append(candidate)
	return result

func readInt(dict: Dictionary, key: String, fallback: int) -> int:
	if not dict.has(key):
		return fallback
	var val: Variant = dict[key]
	if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
		return int(val)
	return fallback

func readFloat(dict: Dictionary, key: String, fallback: float) -> float:
	if not dict.has(key):
		return fallback
	var val: Variant = dict[key]
	if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
		return float(val)
	return fallback

func readBool(dict: Dictionary, key: String, fallback: bool) -> bool:
	if not dict.has(key):
		return fallback
	var val: Variant = dict[key]
	if typeof(val) == TYPE_BOOL:
		return bool(val)
	return fallback

# --- Economy ---

func addGold(amount: int) -> void:
	if amount <= 0:
		return
	gold += amount
	saveToDisk()

func spendGold(amount: int) -> bool:
	if amount < 0 or gold < amount:
		return false
	gold -= amount
	saveToDisk()
	return true

# --- Unlocks & Sandbox ---

func getUnlockedArrayForCategory(category: String) -> Variant:
	match category.to_lower():
		"hero", "heroes":
			return unlockedHeroes
		"troop", "troops":
			return unlockedTroops
		"turret", "turrets":
			return unlockedTurrets
		"spell", "spells":
			return unlockedSpells
		"facility", "facilities":
			return unlockedFacilities
	return null

func itemExistsInCatalog(category: String, id: String) -> bool:
	if id.is_empty():
		return false
	var catalog: Node = getCatalog()
	if catalog == null:
		return true
	match category.to_lower():
		"hero", "heroes":
			return catalog.getHero(id) != null
		"troop", "troops":
			return catalog.getTroop(id) != null
		"turret", "turrets":
			return catalog.getTurret(id) != null
		"spell", "spells":
			return catalog.getSpell(id) != null
		"facility", "facilities":
			return catalog.getFacility(id) != null
		"level", "levels":
			return catalog.getLevel(id) != null
	return false

func isUnlocked(category: String, id: String) -> bool:
	var list: Variant = getUnlockedArrayForCategory(category)
	if list is Array:
		return list.has(id)
	return false

func getEffectiveUnlocked(category: String, id: String) -> bool:
	if sandboxUnlockAll and itemExistsInCatalog(category, id):
		return true
	return isUnlocked(category, id)

func isUnlockedOrSandbox(category: String, id: String) -> bool:
	if not itemExistsInCatalog(category, id):
		return false
	return getEffectiveUnlocked(category, id)

func unlockItem(category: String, id: String, cost: int) -> bool:
	var list: Variant = getUnlockedArrayForCategory(category)
	if not (list is Array):
		return false
	if not itemExistsInCatalog(category, id):
		return false
	if list.has(id) or cost < 0 or gold < cost:
		return false
	gold -= cost
	list.append(id)
	if category.to_lower() == "facility" or category.to_lower() == "facilities":
		facilityLevels[id] = maxi(1, int(facilityLevels.get(id, 1)))
	saveToDisk()
	return true

func setSandboxUnlockAll(enabled: bool) -> void:
	sandboxUnlockAll = enabled
	if not enabled:
		sanitizeActiveSelections()
	saveToDisk()

func sanitizeActiveSelections() -> void:
	syncSlotsToTier()

	for i in range(turretPads.size()):
		var turretId: String = turretPads[i]
		if not turretId.is_empty() and not isUnlockedOrSandbox("turret", turretId):
			turretPads[i] = ""

	var seenFacilities: Array[String] = []
	for i in range(slottedFacilities.size()):
		var facId: String = slottedFacilities[i]
		if not facId.is_empty() and isUnlockedOrSandbox("facility", facId) and not seenFacilities.has(facId):
			seenFacilities.append(facId)
		else:
			slottedFacilities[i] = ""

	if equippedHero.is_empty() or not isUnlockedOrSandbox("hero", equippedHero):
		equippedHero = "knightHero"

	equippedTroops = sanitizeLoadoutArray(equippedTroops, "troop", equippedTroopCount, unlockedTroops, starterTroops)
	equippedSpells = sanitizeLoadoutArray(equippedSpells, "spell", equippedSpellCount, unlockedSpells, starterSpells)

# --- Fortress, Wall & Facility Upgrades ---

func getTierPadCount(tierNum: int) -> int:
	var catalog: Node = getCatalog()
	if catalog != null:
		var tierData: fortressTierTemplate = catalog.getFortressTier(tierNum)
		if tierData != null:
			return tierData.turretPadCount
	return 4 if tierNum == 1 else (6 if tierNum == 2 else 8)

func getTierFacilitySlotCount(tierNum: int) -> int:
	var catalog: Node = getCatalog()
	if catalog != null:
		var tierData: fortressTierTemplate = catalog.getFortressTier(tierNum)
		if tierData != null:
			return tierData.facilitySlotCount
	return clampi(tierNum, 1, 3)

func syncSlotsToTier() -> void:
	var desiredPads: int = getTierPadCount(fortressTier)
	while turretPads.size() < desiredPads:
		turretPads.append("")
	if turretPads.size() > desiredPads:
		turretPads.resize(desiredPads)

	var desiredSlots: int = getTierFacilitySlotCount(fortressTier)
	while slottedFacilities.size() < desiredSlots:
		slottedFacilities.append("")
	if slottedFacilities.size() > desiredSlots:
		slottedFacilities.resize(desiredSlots)

func upgradeFortressTier() -> bool:
	if fortressTier >= maxFortressTier:
		return false
	var catalog: Node = getCatalog()
	if catalog == null:
		return false
	var nextTierData: fortressTierTemplate = catalog.getFortressTier(fortressTier + 1)
	if nextTierData == null or gold < nextTierData.upgradeGoldCost:
		return false
	gold -= nextTierData.upgradeGoldCost
	fortressTier += 1
	syncSlotsToTier()
	saveToDisk()
	return true

func getWallUpgradeCost(trackId: String) -> int:
	match trackId:
		"wallReinforce":
			if wallReinforceLevel >= maxWallLevel:
				return 0
			return wallReinforceCosts[wallReinforceLevel]
		"wallSpikes":
			if wallSpikesLevel >= maxWallLevel:
				return 0
			return wallSpikesCosts[wallSpikesLevel]
	return -1

func upgradeWallTrack(trackId: String) -> bool:
	var cost: int = getWallUpgradeCost(trackId)
	if cost <= 0 or gold < cost:
		return false
	gold -= cost
	if trackId == "wallReinforce":
		wallReinforceLevel += 1
	elif trackId == "wallSpikes":
		wallSpikesLevel += 1
	saveToDisk()
	return true

func upgradeOrUnlockFacility(facilityId: String) -> bool:
	var catalog: Node = getCatalog()
	if catalog == null:
		return false
	var facData: facilityTemplate = catalog.getFacility(facilityId)
	if facData == null:
		return false
	if not isUnlocked("facility", facilityId):
		return unlockItem("facility", facilityId, facData.unlockCostGold)

	var currentLv: int = int(facilityLevels.get(facilityId, 1))
	if currentLv >= facData.maxLevel:
		return false
	var costIdx: int = currentLv - 1
	if costIdx < 0 or costIdx >= facData.upgradeCosts.size():
		return false
	var cost: int = facData.upgradeCosts[costIdx]
	if gold < cost:
		return false
	gold -= cost
	facilityLevels[facilityId] = currentLv + 1
	saveToDisk()
	return true

# --- Slots, Turret Pads & Loadout ---

func setFacilitySlot(slotIndex: int, facilityId: String) -> bool:
	syncSlotsToTier()
	if slotIndex < 0 or slotIndex >= slottedFacilities.size():
		return false
	if facilityId.is_empty():
		slottedFacilities[slotIndex] = ""
		saveToDisk()
		return true
	if not isUnlockedOrSandbox("facility", facilityId):
		return false
	for i in range(slottedFacilities.size()):
		if slottedFacilities[i] == facilityId:
			slottedFacilities[i] = ""
	slottedFacilities[slotIndex] = facilityId
	saveToDisk()
	return true

func setTurretPad(padIndex: int, turretId: String) -> bool:
	syncSlotsToTier()
	if padIndex < 0 or padIndex >= turretPads.size():
		return false
	if turretId.is_empty():
		turretPads[padIndex] = ""
		saveToDisk()
		return true
	if not isUnlockedOrSandbox("turret", turretId):
		return false
	turretPads[padIndex] = turretId
	saveToDisk()
	return true

func setEquippedHero(heroId: String) -> bool:
	if not isUnlockedOrSandbox("hero", heroId):
		return false
	equippedHero = heroId
	saveToDisk()
	return true

func setEquippedTroops(troopIds: Array[String]) -> bool:
	if troopIds.size() != equippedTroopCount:
		return false
	var seen: Array[String] = []
	for idStr in troopIds:
		if not isUnlockedOrSandbox("troop", idStr) or seen.has(idStr):
			return false
		seen.append(idStr)
	equippedTroops.assign(seen)
	saveToDisk()
	return true

func setEquippedSpells(spellIds: Array[String]) -> bool:
	if spellIds.size() != equippedSpellCount:
		return false
	var seen: Array[String] = []
	for idStr in spellIds:
		if not isUnlockedOrSandbox("spell", idStr) or seen.has(idStr):
			return false
		seen.append(idStr)
	equippedSpells.assign(seen)
	saveToDisk()
	return true

# --- Progression Flags ---

func markTutorialDone() -> void:
	tutorialCompleted = true
	saveToDisk()

func markLevelCleared(levelId: String) -> void:
	if not itemExistsInCatalog("level", levelId):
		return
	if not clearedLevels.has(levelId):
		clearedLevels.append(levelId)
	saveToDisk()
