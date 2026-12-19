class_name healthComponent
extends Node

# Reusable HP, armor mitigation, temporary shield, and invincibility component.
# Self-contained so units, turrets, fortresses, and headless tests can use it directly.

const maxArmorCap: float = 0.85

# --- Signals ---
signal damaged(amount: float, remainingHp: float)
signal healed(amount: float, currentHp: float)
signal died()

# --- State Properties ---
var maxHp: float = 100.0
var currentHp: float = 100.0
var baseArmor: float = 0.0
var shieldHp: float = 0.0
var invincibleTimer: float = 0.0
var isDead: bool = false
var lastMitigatedDamage: float = 0.0

# --- Initialization & Timers ---

func setup(maxHpVal: float, armorVal: float = 0.0) -> void:
	maxHp = maxf(1.0, maxHpVal)
	currentHp = maxHp
	baseArmor = clampf(armorVal, 0.0, maxArmorCap)
	shieldHp = 0.0
	invincibleTimer = 0.0
	isDead = false
	lastMitigatedDamage = 0.0

func increaseMaxHp(deltaHp: float, healSameAmount: bool = true) -> void:
	if deltaHp <= 0.0:
		return
	maxHp += deltaHp
	if healSameAmount and not isDead:
		currentHp = minf(maxHp, currentHp + deltaHp)

func tick(delta: float) -> void:
	if delta <= 0.0:
		return
	if invincibleTimer > 0.0:
		invincibleTimer = maxf(0.0, invincibleTimer - delta)

# --- Protection Helpers ---

func grantShield(amount: float) -> void:
	if isDead or amount <= 0.0:
		return
	shieldHp = maxf(0.0, shieldHp + amount)

func setInvincible(duration: float) -> void:
	if duration <= 0.0:
		return
	invincibleTimer = maxf(invincibleTimer, duration)

func isInvincible() -> bool:
	return invincibleTimer > 0.0

# Clamps effective armor to [0.0, 0.85] so stacked buffs never zero-lock or heal.
func getEffectiveArmor(bonusArmor: float = 0.0, armorBreak: float = 0.0, armorPierce: float = 0.0) -> float:
	var rawArmor: float = clampf(baseArmor + bonusArmor - armorBreak, 0.0, maxArmorCap)
	var piercedArmor: float = rawArmor * (1.0 - clampf(armorPierce, 0.0, 1.0))
	return clampf(piercedArmor, 0.0, maxArmorCap)

# --- Damage & Healing ---

# Absorbs mitigated damage from shieldHp first, then returns actual HP lost.
func applyDamage(rawDamage: float, armorPierce: float = 0.0, bonusArmor: float = 0.0, armorBreak: float = 0.0) -> float:
	if isDead or rawDamage <= 0.0 or isInvincible():
		lastMitigatedDamage = 0.0
		return 0.0

	var effectiveArmor: float = getEffectiveArmor(bonusArmor, armorBreak, armorPierce)
	var mitigated: float = rawDamage * (1.0 - effectiveArmor)
	lastMitigatedDamage = mitigated
	var remaining: float = mitigated

	if shieldHp > 0.0:
		var absorbed: float = minf(shieldHp, remaining)
		shieldHp = maxf(0.0, shieldHp - absorbed)
		remaining -= absorbed

	var actualHpLost: float = minf(currentHp, remaining)
	currentHp = maxf(0.0, currentHp - actualHpLost)

	if actualHpLost > 0.0:
		damaged.emit(actualHpLost, currentHp)

	if currentHp <= 0.0:
		isDead = true
		died.emit()

	return actualHpLost

func heal(amount: float) -> float:
	if isDead or amount <= 0.0:
		return 0.0
	var actualHealed: float = maxf(0.0, minf(maxHp - currentHp, amount))
	currentHp = minf(maxHp, currentHp + actualHealed)
	if actualHealed > 0.0:
		healed.emit(actualHealed, currentHp)
	return actualHealed

func getHpRatio() -> float:
	if maxHp <= 0.0:
		return 0.0
	return clampf(currentHp / maxHp, 0.0, 1.0)
