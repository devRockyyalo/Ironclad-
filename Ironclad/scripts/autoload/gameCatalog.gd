extends Node

# Central data catalog autoload for Ironclad Build 1.
# Holds all typed Resource templates with deterministic ordering and optional .tres overrides.
# Note: intentionally omits class_name to avoid colliding with the autoload singleton name.

var heroes: Dictionary = {}
var heroOrder: Array[String] = []

var troops: Dictionary = {}
var troopOrder: Array[String] = []

var turrets: Dictionary = {}
var turretOrder: Array[String] = []

var spells: Dictionary = {}
var spellOrder: Array[String] = []

var fortressTiers: Dictionary = {}
var fortressTierOrder: Array[int] = []

var facilities: Dictionary = {}
var facilityOrder: Array[String] = []

var enemies: Dictionary = {}
var enemyOrder: Array[String] = []

var levels: Dictionary = {}
var levelOrder: Array[String] = []

var upgrades: Dictionary = {}
var upgradeOrder: Array[String] = []

var initialized: bool = false

# --- Lifecycle ---

func _ready() -> void:
	ensureInitialized()

func ensureInitialized() -> void:
	if initialized:
		return
	initialized = true
	buildHeroes()
	buildTroops()
	buildTurrets()
	buildSpells()
	buildFortressTiers()
	buildFacilities()
	buildEnemies()
	buildLevels()
	buildUpgrades()
	applyOptionalTresOverrides()

# --- Public Lookup API ---

func getHero(id: String) -> heroTemplate:
	ensureInitialized()
	return heroes.get(id, null)

func getTroop(id: String) -> troopTemplate:
	ensureInitialized()
	return troops.get(id, null)

func getTurret(id: String) -> turretTemplate:
	ensureInitialized()
	return turrets.get(id, null)

func getSpell(id: String) -> spellTemplate:
	ensureInitialized()
	return spells.get(id, null)

func getFortressTier(tier: int) -> fortressTierTemplate:
	ensureInitialized()
	return fortressTiers.get(tier, null)

func getFacility(id: String) -> facilityTemplate:
	ensureInitialized()
	return facilities.get(id, null)

func getEnemy(id: String) -> enemyTemplate:
	ensureInitialized()
	return enemies.get(id, null)

func getLevel(id: String) -> levelTemplate:
	ensureInitialized()
	return levels.get(id, null)

func getUpgrade(id: String) -> upgradeCardTemplate:
	ensureInitialized()
	return upgrades.get(id, null)

func getAllHeroes() -> Array[heroTemplate]:
	ensureInitialized()
	var list: Array[heroTemplate] = []
	for id in heroOrder:
		list.append(heroes[id])
	return list

func getAllTroops() -> Array[troopTemplate]:
	ensureInitialized()
	var list: Array[troopTemplate] = []
	for id in troopOrder:
		list.append(troops[id])
	return list

func getAllTurrets() -> Array[turretTemplate]:
	ensureInitialized()
	var list: Array[turretTemplate] = []
	for id in turretOrder:
		list.append(turrets[id])
	return list

func getAllSpells() -> Array[spellTemplate]:
	ensureInitialized()
	var list: Array[spellTemplate] = []
	for id in spellOrder:
		list.append(spells[id])
	return list

func getAllFortressTiers() -> Array[fortressTierTemplate]:
	ensureInitialized()
	var list: Array[fortressTierTemplate] = []
	for tierNum in fortressTierOrder:
		list.append(fortressTiers[tierNum])
	return list

func getAllFacilities() -> Array[facilityTemplate]:
	ensureInitialized()
	var list: Array[facilityTemplate] = []
	for id in facilityOrder:
		list.append(facilities[id])
	return list

func getAllEnemies() -> Array[enemyTemplate]:
	ensureInitialized()
	var list: Array[enemyTemplate] = []
	for id in enemyOrder:
		list.append(enemies[id])
	return list

func getAllLevels() -> Array[levelTemplate]:
	ensureInitialized()
	var list: Array[levelTemplate] = []
	for id in levelOrder:
		list.append(levels[id])
	return list

func getAllUpgrades() -> Array[upgradeCardTemplate]:
	ensureInitialized()
	var list: Array[upgradeCardTemplate] = []
	for id in upgradeOrder:
		list.append(upgrades[id])
	return list

# --- Roster Builders: Heroes (3) ---

func addHero(cfg: Dictionary) -> void:
	var item: heroTemplate = heroTemplate.new()
	item.id = cfg.id
	item.displayName = cfg.displayName
	item.description = cfg.description
	item.spriteSheetPath = "res://assets/sprites/heroes/%s.png" % item.id
	item.iconPath = "res://assets/sprites/icons/%s.png" % item.id
	item.maxHp = cfg.maxHp
	item.armorPercent = cfg.armorPercent
	item.moveSpeed = cfg.moveSpeed
	item.attackDamage = cfg.attackDamage
	item.attackRate = cfg.attackRate
	item.attackRange = cfg.attackRange
	item.attackMode = cfg.attackMode
	item.damageElement = cfg.damageElement
	item.canHitFlying = cfg.get("canHitFlying", false)
	item.collisionRadius = cfg.get("collisionRadius", 18.0)
	item.lifestealPercent = cfg.get("lifestealPercent", 0.0)
	item.respawnTime = cfg.get("respawnTime", 12.0)
	item.activeSkillId = cfg.activeSkillId
	item.activeSkillName = cfg.activeSkillName
	item.activeSkillCooldown = cfg.activeSkillCooldown
	item.ultimateId = cfg.ultimateId
	item.ultimateName = cfg.ultimateName
	item.ultimateChargeNeeded = cfg.get("ultimateChargeNeeded", 100.0)
	item.ultimateDuration = cfg.ultimateDuration
	item.unlockCostGold = cfg.get("unlockCostGold", 0)
	heroes[item.id] = item
	heroOrder.append(item.id)

func buildHeroes() -> void:
	addHero({
		"id": "knightHero",
		"displayName": "Iron Knight",
		"description": "Frontline bulwark with piercing Sword Wave and Aegis Overdrive.",
		"maxHp": 320.0,
		"armorPercent": 0.20,
		"moveSpeed": 140.0,
		"attackDamage": 28.0,
		"attackRate": 1.25,
		"attackRange": 50.0,
		"attackMode": "melee",
		"damageElement": "physical",
		"canHitFlying": false,
		"respawnTime": 12.0,
		"activeSkillId": "swordWave",
		"activeSkillName": "Sword Wave",
		"activeSkillCooldown": 6.0,
		"ultimateId": "aegisOverdrive",
		"ultimateName": "Aegis Overdrive",
		"ultimateDuration": 8.0,
		"unlockCostGold": 0
	})
	addHero({
		"id": "archerHero",
		"displayName": "Ranger Archer",
		"description": "Mobile marksman striking air and ground with volley fire.",
		"maxHp": 200.0,
		"armorPercent": 0.05,
		"moveSpeed": 155.0,
		"attackDamage": 22.0,
		"attackRate": 1.6,
		"attackRange": 250.0,
		"attackMode": "ranged",
		"damageElement": "physical",
		"canHitFlying": true,
		"respawnTime": 11.0,
		"activeSkillId": "multishot",
		"activeSkillName": "Multishot",
		"activeSkillCooldown": 5.5,
		"ultimateId": "arrowFlurry",
		"ultimateName": "Arrow Flurry",
		"ultimateDuration": 3.5,
		"unlockCostGold": 150
	})
	addHero({
		"id": "summonerHero",
		"displayName": "Runic Summoner",
		"description": "Commands arcane imps and calls forth a Colossal Golem.",
		"maxHp": 210.0,
		"armorPercent": 0.10,
		"moveSpeed": 145.0,
		"attackDamage": 18.0,
		"attackRate": 1.2,
		"attackRange": 220.0,
		"attackMode": "magic",
		"damageElement": "holy",
		"canHitFlying": true,
		"respawnTime": 12.0,
		"activeSkillId": "summonMinion",
		"activeSkillName": "Summon Minion",
		"activeSkillCooldown": 7.0,
		"ultimateId": "colossalGolem",
		"ultimateName": "Colossal Golem",
		"ultimateDuration": 18.0,
		"unlockCostGold": 200
	})

# --- Roster Builders: Troops (8) ---

func addTroop(cfg: Dictionary) -> void:
	var item: troopTemplate = troopTemplate.new()
	item.id = cfg.id
	item.displayName = cfg.displayName
	item.description = cfg.description
	item.spriteSheetPath = "res://assets/sprites/troops/%s.png" % item.id
	item.iconPath = "res://assets/sprites/icons/%s.png" % item.id
	item.maxHp = cfg.maxHp
	item.armorPercent = cfg.armorPercent
	item.moveSpeed = cfg.get("moveSpeed", 110.0)
	item.attackDamage = cfg.attackDamage
	item.attackRate = cfg.attackRate
	item.attackRange = cfg.attackRange
	item.attackMode = cfg.attackMode
	item.damageElement = cfg.get("damageElement", "physical")
	item.isFlying = cfg.get("isFlying", false)
	item.canHitFlying = cfg.get("canHitFlying", false)
	item.collisionRadius = cfg.get("collisionRadius", 15.0)
	item.energyCost = cfg.energyCost
	item.squadCount = cfg.squadCount
	item.deployCooldown = cfg.get("deployCooldown", 1.0)
	item.targetPriority = cfg.get("targetPriority", "nearest")
	item.healAmount = cfg.get("healAmount", 0.0)
	item.armorPiercePercent = cfg.get("armorPiercePercent", 0.0)
	item.aggroRadius = cfg.get("aggroRadius", 0.0)
	item.statusOnHit = cfg.get("statusOnHit", "")
	item.knockbackForce = cfg.get("knockbackForce", 0.0)
	item.unlockCostGold = cfg.get("unlockCostGold", 0)
	troops[item.id] = item
	troopOrder.append(item.id)

func buildTroops() -> void:
	addTroop({
		"id": "warriorTroop",
		"displayName": "Warrior",
		"description": "Reliable twin swordsmen guarding the perimeter.",
		"energyCost": 25,
		"squadCount": 2,
		"maxHp": 110.0,
		"armorPercent": 0.10,
		"moveSpeed": 115.0,
		"attackDamage": 14.0,
		"attackRate": 1.2,
		"attackRange": 34.0,
		"attackMode": "melee",
		"unlockCostGold": 0
	})
	addTroop({
		"id": "archerTroop",
		"displayName": "Archer",
		"description": "Twin bowmen firing accurately at ground and air.",
		"energyCost": 30,
		"squadCount": 2,
		"maxHp": 70.0,
		"armorPercent": 0.0,
		"moveSpeed": 110.0,
		"attackDamage": 15.0,
		"attackRate": 1.4,
		"attackRange": 195.0,
		"attackMode": "ranged",
		"canHitFlying": true,
		"unlockCostGold": 0
	})
	addTroop({
		"id": "spearmanTroop",
		"displayName": "Spearman",
		"description": "Reach infantry piercing 40% of enemy armor.",
		"energyCost": 32,
		"squadCount": 2,
		"maxHp": 125.0,
		"armorPercent": 0.10,
		"moveSpeed": 110.0,
		"attackDamage": 19.0,
		"attackRate": 1.0,
		"attackRange": 54.0,
		"attackMode": "melee",
		"armorPiercePercent": 0.40,
		"unlockCostGold": 0
	})
	addTroop({
		"id": "healerTroop",
		"displayName": "Healer",
		"description": "Mends the lowest-HP ally inside the battlefield.",
		"energyCost": 35,
		"squadCount": 1,
		"maxHp": 85.0,
		"armorPercent": 0.0,
		"moveSpeed": 105.0,
		"attackDamage": 0.0,
		"healAmount": 18.0,
		"attackRate": 1.1,
		"attackRange": 185.0,
		"attackMode": "heal",
		"damageElement": "holy",
		"targetPriority": "lowestAllyHp",
		"unlockCostGold": 80
	})
	addTroop({
		"id": "gunmanTroop",
		"displayName": "Gunman",
		"description": "Heavy short-range scatter blast with knockback.",
		"energyCost": 38,
		"squadCount": 1,
		"maxHp": 90.0,
		"armorPercent": 0.05,
		"moveSpeed": 105.0,
		"attackDamage": 46.0,
		"attackRate": 0.55,
		"attackRange": 135.0,
		"attackMode": "ranged",
		"canHitFlying": true,
		"knockbackForce": 28.0,
		"unlockCostGold": 100
	})
	addTroop({
		"id": "tankTroop",
		"displayName": "Shield Tank",
		"description": "Heavy armored defender taunting nearby swarms.",
		"energyCost": 45,
		"squadCount": 1,
		"maxHp": 320.0,
		"armorPercent": 0.35,
		"moveSpeed": 88.0,
		"attackDamage": 16.0,
		"attackRate": 0.75,
		"attackRange": 36.0,
		"attackMode": "melee",
		"aggroRadius": 135.0,
		"unlockCostGold": 110
	})
	addTroop({
		"id": "mageTroop",
		"displayName": "Elemental Mage",
		"description": "Cycles fire, frost, and lightning bolts at range.",
		"energyCost": 40,
		"squadCount": 1,
		"maxHp": 75.0,
		"armorPercent": 0.05,
		"moveSpeed": 105.0,
		"attackDamage": 22.0,
		"attackRate": 1.1,
		"attackRange": 185.0,
		"attackMode": "magic",
		"damageElement": "fire",
		"canHitFlying": true,
		"statusOnHit": "elementCycle",
		"unlockCostGold": 120
	})
	addTroop({
		"id": "drakeTroop",
		"displayName": "Spitter Drake",
		"description": "Flying drake whose acid spit weakens enemy armor.",
		"energyCost": 42,
		"squadCount": 1,
		"maxHp": 105.0,
		"armorPercent": 0.05,
		"moveSpeed": 130.0,
		"attackDamage": 21.0,
		"attackRate": 1.25,
		"attackRange": 165.0,
		"attackMode": "ranged",
		"isFlying": true,
		"canHitFlying": true,
		"statusOnHit": "armorBreak",
		"unlockCostGold": 140
	})

# --- Roster Builders: Turrets (8) ---

func addTurret(cfg: Dictionary) -> void:
	var item: turretTemplate = turretTemplate.new()
	item.id = cfg.id
	item.displayName = cfg.displayName
	item.description = cfg.description
	item.baseTexturePath = "res://assets/sprites/turrets/%s_base.png" % item.id
	item.headTexturePath = "res://assets/sprites/turrets/%s_head.png" % item.id
	item.iconPath = "res://assets/sprites/icons/%s.png" % item.id
	item.damage = cfg.get("damage", 0.0)
	item.fireRate = cfg.get("fireRate", 1.0)
	item.range = cfg.get("range", 250.0)
	item.minRange = cfg.get("minRange", 0.0)
	item.projectileSpeed = cfg.get("projectileSpeed", 460.0)
	item.splashRadius = cfg.get("splashRadius", 0.0)
	item.pierceCount = cfg.get("pierceCount", 1)
	item.chainCount = cfg.get("chainCount", 0)
	item.bossDamageMult = cfg.get("bossDamageMult", 1.0)
	item.statusOnHit = cfg.get("statusOnHit", "")
	item.statusDuration = cfg.get("statusDuration", 0.0)
	item.statusPower = cfg.get("statusPower", 0.0)
	item.canHitFlying = cfg.get("canHitFlying", false)
	item.isAuraTower = cfg.get("isAuraTower", false)
	item.auraRadius = cfg.get("auraRadius", 0.0)
	item.auraTurretSpeedBonus = cfg.get("auraTurretSpeedBonus", 0.0)
	item.auraAllyDamageBonus = cfg.get("auraAllyDamageBonus", 0.0)
	item.unlockCostGold = cfg.get("unlockCostGold", 0)
	turrets[item.id] = item
	turretOrder.append(item.id)

func buildTurrets() -> void:
	addTurret({
		"id": "archerTower",
		"displayName": "Archer Tower",
		"description": "Fast anti-air and ground arrow turret.",
		"damage": 16.0,
		"fireRate": 1.6,
		"range": 300.0,
		"projectileSpeed": 540.0,
		"canHitFlying": true,
		"unlockCostGold": 0
	})
	addTurret({
		"id": "cannonTower",
		"displayName": "Heavy Cannon",
		"description": "Explosive ground shells with wide splash radius.",
		"damage": 34.0,
		"fireRate": 0.6,
		"range": 265.0,
		"projectileSpeed": 360.0,
		"splashRadius": 72.0,
		"canHitFlying": false,
		"unlockCostGold": 0
	})
	addTurret({
		"id": "frostSpire",
		"displayName": "Frost Spire",
		"description": "Chilling shards slowing ground and air enemies.",
		"damage": 12.0,
		"fireRate": 1.0,
		"range": 260.0,
		"projectileSpeed": 420.0,
		"splashRadius": 56.0,
		"statusOnHit": "slow",
		"statusPower": 0.45,
		"statusDuration": 2.5,
		"canHitFlying": true,
		"unlockCostGold": 70
	})
	addTurret({
		"id": "flameBrazier",
		"displayName": "Flame Brazier",
		"description": "Rapid fire bolts igniting ground foes.",
		"damage": 12.0,
		"fireRate": 2.1,
		"range": 235.0,
		"projectileSpeed": 400.0,
		"statusOnHit": "burn",
		"statusPower": 8.0,
		"statusDuration": 3.0,
		"canHitFlying": false,
		"unlockCostGold": 80
	})
	addTurret({
		"id": "lightningCoil",
		"displayName": "Lightning Coil",
		"description": "Arcing bolts chaining across up to 3 targets.",
		"damage": 22.0,
		"fireRate": 0.85,
		"range": 270.0,
		"projectileSpeed": 720.0,
		"chainCount": 3,
		"canHitFlying": true,
		"unlockCostGold": 110
	})
	addTurret({
		"id": "ballistaTower",
		"displayName": "Heavy Ballista",
		"description": "Long-range piercing bolt deadly against bosses.",
		"damage": 45.0,
		"fireRate": 0.5,
		"range": 390.0,
		"projectileSpeed": 680.0,
		"pierceCount": 3,
		"bossDamageMult": 1.5,
		"canHitFlying": true,
		"unlockCostGold": 120
	})
	addTurret({
		"id": "mortarTower",
		"displayName": "Siege Mortar",
		"description": "Long-range artillery with a blind inner ring.",
		"damage": 52.0,
		"fireRate": 0.38,
		"minRange": 140.0,
		"range": 410.0,
		"projectileSpeed": 260.0,
		"splashRadius": 95.0,
		"canHitFlying": false,
		"unlockCostGold": 130
	})
	addTurret({
		"id": "bannerTower",
		"displayName": "War Banner Tower",
		"description": "Non-stacking aura boosting nearby turret speed and ally damage.",
		"damage": 0.0,
		"fireRate": 0.0,
		"range": 185.0,
		"isAuraTower": true,
		"auraRadius": 185.0,
		"auraTurretSpeedBonus": 0.20,
		"auraAllyDamageBonus": 0.20,
		"canHitFlying": false,
		"unlockCostGold": 140
	})

# --- Roster Builders: Spells (8) ---

func addSpell(cfg: Dictionary) -> void:
	var item: spellTemplate = spellTemplate.new()
	item.id = cfg.id
	item.displayName = cfg.displayName
	item.description = cfg.description
	item.iconPath = "res://assets/sprites/icons/%s.png" % item.id
	item.targetMode = cfg.targetMode
	item.cooldown = cfg.cooldown
	item.radius = cfg.get("radius", 0.0)
	item.damage = cfg.get("damage", 0.0)
	item.tickDamage = cfg.get("tickDamage", 0.0)
	item.duration = cfg.get("duration", 0.0)
	item.telegraphDelay = cfg.get("telegraphDelay", 0.0)
	item.canHitFlying = cfg.get("canHitFlying", true)
	item.statusEffect = cfg.get("statusEffect", "")
	item.statusDuration = cfg.get("statusDuration", 0.0)
	item.buffType = cfg.get("buffType", "")
	item.buffAmount = cfg.get("buffAmount", 0.0)
	item.unlockCostGold = cfg.get("unlockCostGold", 0)
	spells[item.id] = item
	spellOrder.append(item.id)

func buildSpells() -> void:
	addSpell({
		"id": "fireNova",
		"displayName": "Fire Nova",
		"description": "Blast enemies with fire and leave burning embers.",
		"targetMode": "dragAoe",
		"cooldown": 7.0,
		"radius": 90.0,
		"damage": 68.0,
		"tickDamage": 12.0,
		"statusEffect": "burn",
		"statusDuration": 3.0,
		"canHitFlying": false,
		"unlockCostGold": 0
	})
	addSpell({
		"id": "fortressDefense",
		"displayName": "Fortress Defense",
		"description": "Grant +50% fortress armor and thorns for 6s.",
		"targetMode": "instantGlobal",
		"cooldown": 12.0,
		"damage": 15.0,
		"duration": 6.0,
		"buffType": "fortressArmor",
		"buffAmount": 0.50,
		"unlockCostGold": 0
	})
	addSpell({
		"id": "frostBlast",
		"displayName": "Frost Blast",
		"description": "Chill and freeze foes inside the target circle.",
		"targetMode": "dragAoe",
		"cooldown": 8.0,
		"radius": 105.0,
		"damage": 35.0,
		"statusEffect": "freeze",
		"statusDuration": 2.8,
		"canHitFlying": true,
		"unlockCostGold": 70
	})
	addSpell({
		"id": "arrowShower",
		"displayName": "Arrow Shower",
		"description": "Rain arrows for 3s hitting ground and flying units.",
		"targetMode": "dragAoe",
		"cooldown": 9.0,
		"radius": 115.0,
		"tickDamage": 24.0,
		"duration": 3.0,
		"canHitFlying": true,
		"unlockCostGold": 80
	})
	addSpell({
		"id": "turretOverclock",
		"displayName": "Turret Overclock",
		"description": "Boost all turret fire rate by +55% for 6s.",
		"targetMode": "instantGlobal",
		"cooldown": 11.0,
		"duration": 6.0,
		"buffType": "turretSpeed",
		"buffAmount": 0.55,
		"unlockCostGold": 90
	})
	addSpell({
		"id": "battleEnrage",
		"displayName": "Battle Enrage",
		"description": "Grant Hero and Troops +40% damage and +30% speed.",
		"targetMode": "instantGlobal",
		"cooldown": 12.0,
		"duration": 6.0,
		"buffType": "allyEnrage",
		"buffAmount": 0.40,
		"unlockCostGold": 100
	})
	addSpell({
		"id": "meteorSpell",
		"displayName": "Meteor",
		"description": "Call a telegraphed meteor for heavy AoE stun damage.",
		"targetMode": "dragAoe",
		"cooldown": 13.0,
		"radius": 95.0,
		"damage": 165.0,
		"telegraphDelay": 0.8,
		"statusEffect": "stun",
		"statusDuration": 1.2,
		"canHitFlying": false,
		"unlockCostGold": 130
	})
	addSpell({
		"id": "divineBlessing",
		"displayName": "Divine Blessing",
		"description": "Shield all active troops with 3s invincibility.",
		"targetMode": "instantGlobal",
		"cooldown": 16.0,
		"duration": 3.0,
		"buffType": "troopInvincible",
		"buffAmount": 1.0,
		"unlockCostGold": 140
	})

# --- Roster Builders: Fortress Tiers (3) ---

func addFortressTier(tierNum: int, nameText: String, hp: float, armor: float, pads: int, slots: int, deployRad: float, cost: int) -> void:
	var item: fortressTierTemplate = fortressTierTemplate.new()
	item.tier = tierNum
	item.displayName = nameText
	item.maxHp = hp
	item.baseArmor = armor
	item.turretPadCount = pads
	item.facilitySlotCount = slots
	item.deployRadius = deployRad
	item.keepSpritePath = "res://assets/sprites/fortress/tier%d_keep.png" % tierNum
	item.wallSpritePath = "res://assets/sprites/fortress/tier%d_wall.png" % tierNum
	item.upgradeGoldCost = cost
	fortressTiers[tierNum] = item
	fortressTierOrder.append(tierNum)

func buildFortressTiers() -> void:
	addFortressTier(1, "Timber Outpost", 500.0, 0.0, 4, 1, 205.0, 0)
	addFortressTier(2, "Stone Bastion", 800.0, 0.12, 6, 2, 225.0, 220)
	addFortressTier(3, "Iron Citadel", 1200.0, 0.25, 8, 3, 245.0, 500)

# --- Roster Builders: Facilities (5) ---

func addFacility(cfg: Dictionary) -> void:
	var item: facilityTemplate = facilityTemplate.new()
	item.id = cfg.id
	item.displayName = cfg.displayName
	item.description = cfg.description
	item.spritePath = "res://assets/sprites/facilities/%s.png" % item.id
	item.iconPath = "res://assets/sprites/icons/%s.png" % item.id
	item.maxLevel = 3
	item.unlockCostGold = cfg.unlockCostGold
	item.upgradeCosts.assign(cfg.upgradeCosts)
	item.levelModifiers.assign(cfg.levelModifiers)
	item.periodicIntervalByLevel.assign(cfg.get("periodicIntervalByLevel", []))
	item.periodicActionId = cfg.get("periodicActionId", "")
	facilities[item.id] = item
	facilityOrder.append(item.id)

func buildFacilities() -> void:
	addFacility({
		"id": "barracksFacility",
		"displayName": "Barracks",
		"description": "Boosts troop HP & damage and deploys a free Warrior periodically.",
		"unlockCostGold": 0,
		"upgradeCosts": [100, 180],
		"levelModifiers": [
			{"troopHpBonus": 0.12, "troopDamageBonus": 0.12},
			{"troopHpBonus": 0.24, "troopDamageBonus": 0.24},
			{"troopHpBonus": 0.36, "troopDamageBonus": 0.36}
		],
		"periodicIntervalByLevel": [20.0, 17.0, 14.0],
		"periodicActionId": "spawnWarrior"
	})
	addFacility({
		"id": "forgeFacility",
		"displayName": "Blacksmith Forge",
		"description": "Boosts turret damage and fire rate across the battlements.",
		"unlockCostGold": 90,
		"upgradeCosts": [120, 210],
		"levelModifiers": [
			{"turretDamageBonus": 0.12, "turretFireRateBonus": 0.10},
			{"turretDamageBonus": 0.24, "turretFireRateBonus": 0.18},
			{"turretDamageBonus": 0.36, "turretFireRateBonus": 0.26}
		]
	})
	addFacility({
		"id": "obeliskFacility",
		"displayName": "Arcane Obelisk",
		"description": "Increases energy regen and reduces spell cooldowns.",
		"unlockCostGold": 100,
		"upgradeCosts": [130, 220],
		"levelModifiers": [
			{"energyRegenBonus": 0.20, "spellCooldownReduction": 0.10},
			{"energyRegenBonus": 0.35, "spellCooldownReduction": 0.18},
			{"energyRegenBonus": 0.50, "spellCooldownReduction": 0.25}
		]
	})
	addFacility({
		"id": "shrineFacility",
		"displayName": "Apothecary Shrine",
		"description": "Periodically repairs the Fortress and heals nearby allies.",
		"unlockCostGold": 110,
		"upgradeCosts": [140, 230],
		"levelModifiers": [
			{"fortressHeal": 8.0, "allyHeal": 6.0},
			{"fortressHeal": 14.0, "allyHeal": 11.0},
			{"fortressHeal": 22.0, "allyHeal": 16.0}
		],
		"periodicIntervalByLevel": [3.0, 3.0, 3.0],
		"periodicActionId": "healPulse"
	})
	addFacility({
		"id": "heroHallFacility",
		"displayName": "Hero Hall",
		"description": "Speeds up Hero ultimate charge and shortens respawn time.",
		"unlockCostGold": 120,
		"upgradeCosts": [150, 240],
		"levelModifiers": [
			{"heroUltChargeBonus": 0.25, "heroRespawnReduction": 0.20},
			{"heroUltChargeBonus": 0.45, "heroRespawnReduction": 0.35},
			{"heroUltChargeBonus": 0.65, "heroRespawnReduction": 0.50}
		]
	})

# --- Roster Builders: Enemies (6) ---

func addEnemy(cfg: Dictionary) -> void:
	var item: enemyTemplate = enemyTemplate.new()
	item.id = cfg.id
	item.displayName = cfg.displayName
	item.description = cfg.description
	item.spriteSheetPath = "res://assets/sprites/enemies/%s.png" % item.id
	item.iconPath = ""
	item.maxHp = cfg.maxHp
	item.armorPercent = cfg.armorPercent
	item.moveSpeed = cfg.moveSpeed
	item.attackDamage = cfg.attackDamage
	item.attackRate = cfg.attackRate
	item.attackRange = cfg.attackRange
	item.attackMode = cfg.attackMode
	item.damageElement = cfg.get("damageElement", "physical")
	item.isFlying = cfg.get("isFlying", false)
	item.canHitFlying = cfg.get("canHitFlying", false)
	item.collisionRadius = cfg.get("collisionRadius", 16.0)
	item.isBoss = cfg.get("isBoss", false)
	item.xpDrop = cfg.xpDrop
	item.energyDrop = cfg.energyDrop
	item.goldDrop = cfg.goldDrop
	item.bossAbilityId = cfg.get("bossAbilityId", "")
	item.bossAbilityCooldown = cfg.get("bossAbilityCooldown", 0.0)
	enemies[item.id] = item
	enemyOrder.append(item.id)

func buildEnemies() -> void:
	addEnemy({
		"id": "goblinRaider",
		"displayName": "Goblin Raider",
		"description": "Quick swarm fodder charging in packs.",
		"maxHp": 55.0,
		"armorPercent": 0.0,
		"moveSpeed": 78.0,
		"attackDamage": 10.0,
		"attackRate": 1.0,
		"attackRange": 32.0,
		"attackMode": "melee",
		"xpDrop": 8.0,
		"energyDrop": 4.0,
		"goldDrop": 3
	})
	addEnemy({
		"id": "direWolf",
		"displayName": "Dire Wolf",
		"description": "Fast flanker rushing lightly guarded lanes.",
		"maxHp": 42.0,
		"armorPercent": 0.0,
		"moveSpeed": 128.0,
		"attackDamage": 12.0,
		"attackRate": 1.35,
		"attackRange": 30.0,
		"attackMode": "melee",
		"xpDrop": 10.0,
		"energyDrop": 5.0,
		"goldDrop": 4
	})
	addEnemy({
		"id": "armoredOrc",
		"displayName": "Armored Orc",
		"description": "Heavy bruiser shrugging off unpierced blows.",
		"maxHp": 160.0,
		"armorPercent": 0.35,
		"moveSpeed": 58.0,
		"attackDamage": 20.0,
		"attackRate": 0.8,
		"attackRange": 36.0,
		"attackMode": "melee",
		"collisionRadius": 20.0,
		"xpDrop": 18.0,
		"energyDrop": 7.0,
		"goldDrop": 7
	})
	addEnemy({
		"id": "hexArcher",
		"displayName": "Hex Archer",
		"description": "Ranged skirmisher pelting troops from afar.",
		"maxHp": 65.0,
		"armorPercent": 0.05,
		"moveSpeed": 72.0,
		"attackDamage": 14.0,
		"attackRate": 0.9,
		"attackRange": 210.0,
		"attackMode": "ranged",
		"canHitFlying": true,
		"xpDrop": 14.0,
		"energyDrop": 6.0,
		"goldDrop": 5
	})
	addEnemy({
		"id": "harpyScout",
		"displayName": "Harpy Scout",
		"description": "Flying raider bypassing barricades and ground walls.",
		"maxHp": 75.0,
		"armorPercent": 0.0,
		"moveSpeed": 108.0,
		"attackDamage": 13.0,
		"attackRate": 1.1,
		"attackRange": 135.0,
		"attackMode": "ranged",
		"isFlying": true,
		"xpDrop": 15.0,
		"energyDrop": 6.0,
		"goldDrop": 6
	})
	addEnemy({
		"id": "ironRamBoss",
		"displayName": "Iron Ram",
		"description": "Siege boss unleashing ground slams and goblin reinforcements.",
		"maxHp": 1100.0,
		"armorPercent": 0.25,
		"moveSpeed": 48.0,
		"attackDamage": 42.0,
		"attackRate": 0.7,
		"attackRange": 55.0,
		"attackMode": "melee",
		"collisionRadius": 32.0,
		"isBoss": true,
		"xpDrop": 120.0,
		"energyDrop": 30.0,
		"goldDrop": 80,
		"bossAbilityId": "ramSlamSummon",
		"bossAbilityCooldown": 7.0
	})

# --- Roster Builders: Levels (4) ---

func makeWave(num: int, enemyList: Array, count: int, interval: float, lane: String = "any", boss: String = "") -> waveConfigTemplate:
	var wave: waveConfigTemplate = waveConfigTemplate.new()
	wave.waveNumber = num
	wave.enemyIds.assign(enemyList)
	wave.spawnCount = count
	wave.spawnInterval = interval
	wave.laneHint = lane
	wave.bossId = boss
	return wave

func addLevel(item: levelTemplate) -> void:
	levels[item.id] = item
	levelOrder.append(item.id)

func buildLevels() -> void:
	var tut: levelTemplate = levelTemplate.new()
	tut.id = "tutorialLevel"
	tut.chapterId = "chapter1"
	tut.levelIndex = 0
	tut.displayName = "Frontier Drill"
	tut.description = "Guided defense covering troops, spells, hero control, and upgrades."
	tut.isTutorial = true
	tut.mapScenePath = "res://scenes/maps/tutorialMap.tscn"
	tut.chapterMechanicTag = "barricades"
	tut.firstClearGold = 80
	tut.replayGold = 20
	tut.waves.assign([
		makeWave(1, ["goblinRaider"], 6, 1.8, "east"),
		makeWave(2, ["goblinRaider", "direWolf"], 8, 1.5, "any")
	])
	addLevel(tut)

	var l1: levelTemplate = levelTemplate.new()
	l1.id = "level1_1"
	l1.chapterId = "chapter1"
	l1.levelIndex = 1
	l1.displayName = "Meadow Outskirts"
	l1.description = "Open 360-degree meadow defended by frontier barricades."
	l1.mapScenePath = "res://scenes/maps/level1_1Map.tscn"
	l1.chapterMechanicTag = "barricades"
	l1.firstClearGold = 120
	l1.replayGold = 45
	l1.waves.assign([
		makeWave(1, ["goblinRaider"], 10, 1.4, "any"),
		makeWave(2, ["goblinRaider", "direWolf"], 14, 1.25, "any"),
		makeWave(3, ["goblinRaider", "armoredOrc"], 14, 1.2, "any"),
		makeWave(4, ["goblinRaider", "direWolf", "armoredOrc"], 18, 1.05, "any")
	])
	addLevel(l1)

	var l2: levelTemplate = levelTemplate.new()
	l2.id = "level1_2"
	l2.chapterId = "chapter1"
	l2.levelIndex = 2
	l2.displayName = "Crossroad Watch"
	l2.description = "Narrow wooded bottlenecks assailed by Hex Archers and Harpies."
	l2.mapScenePath = "res://scenes/maps/level1_2Map.tscn"
	l2.chapterMechanicTag = "bottlenecks"
	l2.firstClearGold = 160
	l2.replayGold = 60
	l2.waves.assign([
		makeWave(1, ["goblinRaider", "direWolf"], 12, 1.25, "west"),
		makeWave(2, ["goblinRaider", "hexArcher"], 14, 1.2, "east"),
		makeWave(3, ["armoredOrc", "harpyScout"], 14, 1.15, "any"),
		makeWave(4, ["direWolf", "hexArcher", "harpyScout"], 18, 1.0, "any"),
		makeWave(5, ["armoredOrc", "hexArcher", "harpyScout"], 22, 0.95, "any")
	])
	addLevel(l2)

	var l3: levelTemplate = levelTemplate.new()
	l3.id = "level1_3"
	l3.chapterId = "chapter1"
	l3.levelIndex = 3
	l3.displayName = "Siege of the Iron Ram"
	l3.description = "Hold the frontier roads against a full assault and the Iron Ram boss."
	l3.mapScenePath = "res://scenes/maps/level1_3Map.tscn"
	l3.chapterMechanicTag = "bossSiege"
	l3.firstClearGold = 240
	l3.replayGold = 90
	l3.waves.assign([
		makeWave(1, ["goblinRaider", "direWolf"], 14, 1.2, "any"),
		makeWave(2, ["armoredOrc", "hexArcher"], 16, 1.1, "any"),
		makeWave(3, ["direWolf", "harpyScout"], 18, 1.0, "any"),
		makeWave(4, ["armoredOrc", "hexArcher", "harpyScout"], 22, 0.95, "any"),
		makeWave(5, ["goblinRaider", "armoredOrc", "hexArcher"], 16, 1.05, "south", "ironRamBoss")
	])
	addLevel(l3)

# --- Roster Builders: Upgrade Cards (8 Standard + 6 Combo) ---

func addUpgrade(id: String, title: String, desc: String, cat: String, combo: bool, stacks: int, mods: Dictionary, flag: String = "") -> void:
	var item: upgradeCardTemplate = upgradeCardTemplate.new()
	item.id = id
	item.title = title
	item.description = desc
	item.category = cat
	item.isCombo = combo
	item.maxStacks = stacks
	item.statModifiers = mods
	item.synergyFlagId = flag
	upgrades[item.id] = item
	upgradeOrder.append(item.id)

func buildUpgrades() -> void:
	# 8 Standard Upgrade Cards
	addUpgrade("turretFireRate", "Rapid Gears", "+15% turret fire rate.", "turret", false, 3, {"turretFireRateBonus": 0.15})
	addUpgrade("turretDamage", "Heavy Bolts", "+18% turret damage.", "turret", false, 3, {"turretDamageBonus": 0.18})
	addUpgrade("fortressRepairHp", "Masonry Patch", "+120 max fortress HP and repair 150 HP.", "fortress", false, 3, {"fortressMaxHpBonus": 120.0, "fortressHealInstant": 150.0})
	addUpgrade("heroMightHeal", "Champion's Vigor", "+20% hero damage and heal 40% hero HP.", "hero", false, 3, {"heroDamageBonus": 0.20, "heroHealPercent": 0.40})
	addUpgrade("troopSteelBarracks", "Steel Rations", "+18% troop HP and +15% troop damage.", "troop", false, 3, {"troopHpBonus": 0.18, "troopDamageBonus": 0.15})
	addUpgrade("spellArcaneSurge", "Arcane Surge", "+20% spell damage and -12% cooldowns.", "spell", false, 3, {"spellDamageBonus": 0.20, "spellCooldownReduction": 0.12})
	addUpgrade("energyWarDrums", "War Drums", "+25% deployment energy regen.", "economy", false, 3, {"energyRegenBonus": 0.25})
	addUpgrade("heroUltSurge", "Battle Fervor", "+30% hero ultimate charge rate.", "hero", false, 3, {"heroUltChargeBonus": 0.30})

	# 6 Purple Combo Synergy Cards (maxStacks = 1)
	addUpgrade("blazingVolleys", "Blazing Volleys", "Casting spells ignites turrets for bonus burn shots.", "combo", true, 1, {}, "blazingVolleys")
	addUpgrade("shatterFocus", "Shatter Focus", "Chilled or frozen foes take +60% crit from turrets and troops.", "combo", true, 1, {}, "shatterFocus")
	addUpgrade("vanguardRally", "Vanguard Rally", "Deploying troops heals the hero and emits a shockwave.", "combo", true, 1, {}, "vanguardRally")
	addUpgrade("blessedSteel", "Blessed Steel", "Buff spells grant protective shields to active troops.", "combo", true, 1, {}, "blessedSteel")
	addUpgrade("overchargedSummons", "Overcharged Summons", "Using the hero skill cuts all spell cooldowns by 1s.", "combo", true, 1, {}, "overchargedSummons")
	addUpgrade("siegeThorns", "Siege Thorns", "Fortress hits grant a burst of deployment energy.", "combo", true, 1, {}, "siegeThorns")

# --- Optional .tres Override Loader ---

func applyOptionalTresOverrides() -> void:
	loadTresFolder("res://resources/heroes", heroes, heroOrder, heroTemplate)
	loadTresFolder("res://resources/troops", troops, troopOrder, troopTemplate)
	loadTresFolder("res://resources/turrets", turrets, turretOrder, turretTemplate)
	loadTresFolder("res://resources/spells", spells, spellOrder, spellTemplate)
	loadTresFolder("res://resources/facilities", facilities, facilityOrder, facilityTemplate)
	loadTresFolder("res://resources/enemies", enemies, enemyOrder, enemyTemplate)
	loadTresFolder("res://resources/levels", levels, levelOrder, levelTemplate)
	loadTresFolder("res://resources/upgrades", upgrades, upgradeOrder, upgradeCardTemplate)
	loadFortressTierOverrides("res://resources/fortressTiers")

func loadTresFolder(folderPath: String, targetMap: Dictionary, orderList: Array[String], expectedType: Script) -> void:
	if not DirAccess.dir_exists_absolute(folderPath):
		return
	var dir: DirAccess = DirAccess.open(folderPath)
	if dir == null:
		return
	dir.list_dir_begin()
	var fileName: String = dir.get_next()
	while not fileName.is_empty():
		if not dir.current_is_dir() and fileName.ends_with(".tres"):
			var loaded: Resource = ResourceLoader.load(folderPath + "/" + fileName)
			if loaded != null and is_instance_of(loaded, expectedType) and not str(loaded.id).is_empty():
				if not targetMap.has(loaded.id):
					orderList.append(loaded.id)
				targetMap[loaded.id] = loaded
		fileName = dir.get_next()
	dir.list_dir_end()

func loadFortressTierOverrides(folderPath: String) -> void:
	if not DirAccess.dir_exists_absolute(folderPath):
		return
	var dir: DirAccess = DirAccess.open(folderPath)
	if dir == null:
		return
	dir.list_dir_begin()
	var fileName: String = dir.get_next()
	while not fileName.is_empty():
		if not dir.current_is_dir() and fileName.ends_with(".tres"):
			var loaded: Resource = ResourceLoader.load(folderPath + "/" + fileName)
			if loaded is fortressTierTemplate:
				var tierRes: fortressTierTemplate = loaded
				if not fortressTiers.has(tierRes.tier):
					fortressTierOrder.append(tierRes.tier)
					fortressTierOrder.sort()
				fortressTiers[tierRes.tier] = tierRes
		fileName = dir.get_next()
	dir.list_dir_end()
