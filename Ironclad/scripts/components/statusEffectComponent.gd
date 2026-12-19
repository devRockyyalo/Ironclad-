class_name statusEffectComponent
extends Node

# Reusable status effect, timed buff, and non-stacking frame aura tracker.
# Scales freeze and stun durations down on bosses (2.8s -> 1.2s).

const bossControlDurationScale: float = 1.2 / 2.8
const maxSlowCap: float = 0.85

# --- Crowd Control & DoT State ---
var slowPower: float = 0.0
var slowTimer: float = 0.0
var freezeTimer: float = 0.0
var burnDps: float = 0.0
var burnTimer: float = 0.0
var stunTimer: float = 0.0
var armorBreakAmount: float = 0.0
var armorBreakTimer: float = 0.0

# --- Buff & Aura Maps ---
var timedBuffs: Dictionary = {}
var frameAuras: Dictionary = {}

# --- Reset & Application Methods ---

func resetAll() -> void:
	slowPower = 0.0
	slowTimer = 0.0
	freezeTimer = 0.0
	burnDps = 0.0
	burnTimer = 0.0
	stunTimer = 0.0
	armorBreakAmount = 0.0
	armorBreakTimer = 0.0
	timedBuffs.clear()
	frameAuras.clear()

func applySlow(power: float, duration: float) -> void:
	if duration <= 0.0 or power <= 0.0:
		return
	var clampedPower: float = clampf(power, 0.0, maxSlowCap)
	if slowTimer <= 0.0:
		slowPower = clampedPower
	else:
		slowPower = maxf(slowPower, clampedPower)
	slowTimer = maxf(slowTimer, duration)

func applyFreeze(duration: float, isBoss: bool = false) -> void:
	if duration <= 0.0:
		return
	var scaledDuration: float = duration * (bossControlDurationScale if isBoss else 1.0)
	freezeTimer = maxf(freezeTimer, scaledDuration)

func applyBurn(dps: float, duration: float) -> void:
	if duration <= 0.0 or dps <= 0.0:
		return
	if burnTimer <= 0.0:
		burnDps = dps
	else:
		burnDps = maxf(burnDps, dps)
	burnTimer = maxf(burnTimer, duration)

func applyStun(duration: float, isBoss: bool = false) -> void:
	if duration <= 0.0:
		return
	var scaledDuration: float = duration * (bossControlDurationScale if isBoss else 1.0)
	stunTimer = maxf(stunTimer, scaledDuration)

func applyArmorBreak(amount: float, duration: float) -> void:
	if duration <= 0.0 or amount <= 0.0:
		return
	if armorBreakTimer <= 0.0:
		armorBreakAmount = amount
	else:
		armorBreakAmount = maxf(armorBreakAmount, amount)
	armorBreakTimer = maxf(armorBreakTimer, duration)

func applyTimedBuff(buffId: String, amount: float, duration: float) -> void:
	if buffId.is_empty() or duration <= 0.0:
		return
	if timedBuffs.has(buffId):
		var entry: Dictionary = timedBuffs[buffId]
		entry["amount"] = maxf(float(entry["amount"]), amount)
		entry["remaining"] = maxf(float(entry["remaining"]), duration)
	else:
		timedBuffs[buffId] = {"amount": amount, "remaining": duration}

# Keeps the strongest aura bonus per frame so duplicate emitters do not stack.
func setAuraBonus(auraId: String, amount: float) -> void:
	if auraId.is_empty() or amount <= 0.0:
		return
	var existing: float = float(frameAuras.get(auraId, 0.0))
	frameAuras[auraId] = maxf(existing, amount)

func clearFrameAuras() -> void:
	frameAuras.clear()

# --- Tick Update ---

# Advances all active timers and returns burn damage dealt during delta.
func tick(delta: float) -> float:
	if delta <= 0.0:
		return 0.0

	var burnDamage: float = 0.0
	if burnTimer > 0.0:
		var burnSlice: float = minf(delta, burnTimer)
		burnDamage = burnDps * burnSlice
		burnTimer = maxf(0.0, burnTimer - delta)
		if burnTimer <= 0.0:
			burnDps = 0.0

	if slowTimer > 0.0:
		slowTimer = maxf(0.0, slowTimer - delta)
		if slowTimer <= 0.0:
			slowPower = 0.0

	if freezeTimer > 0.0:
		freezeTimer = maxf(0.0, freezeTimer - delta)

	if stunTimer > 0.0:
		stunTimer = maxf(0.0, stunTimer - delta)

	if armorBreakTimer > 0.0:
		armorBreakTimer = maxf(0.0, armorBreakTimer - delta)
		if armorBreakTimer <= 0.0:
			armorBreakAmount = 0.0

	var expiredBuffs: Array[String] = []
	for buffId in timedBuffs.keys():
		var entry: Dictionary = timedBuffs[buffId]
		var remaining: float = float(entry["remaining"]) - delta
		if remaining <= 0.0:
			expiredBuffs.append(str(buffId))
		else:
			entry["remaining"] = remaining
	for buffId in expiredBuffs:
		timedBuffs.erase(buffId)

	return burnDamage

# --- Query Helpers ---

func isFrozen() -> bool:
	return freezeTimer > 0.0

func isStunned() -> bool:
	return stunTimer > 0.0

func isImmobilized() -> bool:
	return isFrozen() or isStunned()

func isChilledOrFrozen() -> bool:
	return slowTimer > 0.0 or freezeTimer > 0.0

func isBurning() -> bool:
	return burnTimer > 0.0

func getSpeedMultiplier() -> float:
	if isImmobilized():
		return 0.0
	if slowTimer > 0.0:
		return clampf(1.0 - slowPower, 0.0, 1.0)
	return 1.0

func getArmorBreak() -> float:
	return armorBreakAmount if armorBreakTimer > 0.0 else 0.0

func getBuffBonus(buffId: String) -> float:
	var timedVal: float = 0.0
	if timedBuffs.has(buffId):
		timedVal = float(timedBuffs[buffId]["amount"])
	var auraVal: float = float(frameAuras.get(buffId, 0.0))
	return timedVal + auraVal
