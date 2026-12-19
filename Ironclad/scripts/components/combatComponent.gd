class_name combatComponent
extends RefCounted

# Stateless combat math helpers shared by turrets, heroes, troops, spells, and synergies.

const shatterFocusCritMult: float = 1.6
const minAttackRate: float = 0.05

# --- Damage & Healing Math ---

# Computes outgoing hit damage including Shatter Focus (1.6x) and boss bonus multipliers.
static func computeDamage(baseDmg: float, damageMult: float = 1.0, isChilledCrit: bool = false, isBoss: bool = false, bossMult: float = 1.0) -> float:
	if baseDmg <= 0.0 or damageMult <= 0.0:
		return 0.0
	var dmg: float = baseDmg * damageMult
	if isChilledCrit:
		dmg *= shatterFocusCritMult
	if isBoss:
		dmg *= maxf(0.0, bossMult)
	return maxf(0.0, dmg)

static func computeLifesteal(dealtHpDmg: float, lifestealPercent: float) -> float:
	if dealtHpDmg <= 0.0 or lifestealPercent <= 0.0:
		return 0.0
	return dealtHpDmg * clampf(lifestealPercent, 0.0, 1.0)

# Clamps effective attack rate >= 0.05 so zero or negative values never divide by zero.
static func computeAttackInterval(baseRate: float, rateMult: float = 1.0) -> float:
	var effectiveRate: float = maxf(minAttackRate, baseRate * rateMult)
	return 1.0 / effectiveRate

# --- Elemental Mage Cycle ---

# Cycles Elemental Mage shots: 0 -> fire/burn, 1 -> frost/slow, 2 -> lightning/miniChain.
static func computeElementCycleNext(currentIndex: int) -> Dictionary:
	var idx: int = posmod(currentIndex, 3)
	if idx == 0:
		return {"index": 0, "nextIndex": 1, "element": "fire", "status": "burn"}
	if idx == 1:
		return {"index": 1, "nextIndex": 2, "element": "frost", "status": "slow"}
	return {"index": 2, "nextIndex": 0, "element": "lightning", "status": "miniChain"}
