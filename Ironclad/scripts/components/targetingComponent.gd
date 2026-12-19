class_name targetingComponent
extends RefCounted

# Stateless duck-typed targeting queries shared by turrets, heroes, troops, enemies, and spells.
# Candidates expose Node2D position plus optional isAlive, isFlyingUnit, getHpRatio, getMaxHp, getTauntRadius.

# --- Candidate Property Adapters ---

static func getCandidatePosition(candidate: Object) -> Vector2:
	if candidate is Node2D:
		return (candidate as Node2D).global_position
	if "global_position" in candidate:
		return candidate.global_position
	if "position" in candidate:
		return candidate.position
	return Vector2.ZERO

static func isCandidateAlive(candidate: Object) -> bool:
	if candidate == null or not is_instance_valid(candidate):
		return false
	if candidate.has_method("isAlive"):
		return bool(candidate.isAlive())
	if "health" in candidate and candidate.health != null and is_instance_valid(candidate.health):
		return not bool(candidate.health.isDead)
	if "isDead" in candidate:
		return not bool(candidate.isDead)
	return true

static func isCandidateFlying(candidate: Object) -> bool:
	if candidate.has_method("isFlyingUnit"):
		return bool(candidate.isFlyingUnit())
	if "isFlying" in candidate:
		return bool(candidate.isFlying)
	return false

static func getCandidateHpRatio(candidate: Object) -> float:
	if candidate.has_method("getHpRatio"):
		return clampf(float(candidate.getHpRatio()), 0.0, 1.0)
	if "health" in candidate and candidate.health != null and is_instance_valid(candidate.health):
		return float(candidate.health.getHpRatio())
	return 1.0

static func getCandidateMaxHp(candidate: Object) -> float:
	if candidate.has_method("getMaxHp"):
		return float(candidate.getMaxHp())
	if "health" in candidate and candidate.health != null and is_instance_valid(candidate.health):
		return float(candidate.health.maxHp)
	return 0.0

static func getCandidateTauntRadius(candidate: Object) -> float:
	if candidate.has_method("getTauntRadius"):
		return maxf(0.0, float(candidate.getTauntRadius()))
	if "tauntRadius" in candidate:
		return maxf(0.0, float(candidate.tauntRadius))
	return 0.0

# --- Target Selection ---

# Picks one valid candidate respecting air filter, [minRange, maxRange], taunt override, and priority mode.
static func selectTarget(origin: Vector2, candidates: Array, maxRange: float, minRange: float = 0.0, canHitFlying: bool = true, priority: String = "nearest", allowTauntOverride: bool = false) -> Node2D:
	if maxRange < minRange or candidates.is_empty():
		return null

	var validEntries: Array[Dictionary] = []
	for cand in candidates:
		if cand == null or not is_instance_valid(cand):
			continue
		if not isCandidateAlive(cand):
			continue
		if not canHitFlying and isCandidateFlying(cand):
			continue
		var dist: float = origin.distance_to(getCandidatePosition(cand))
		if dist < minRange or dist > maxRange:
			continue
		validEntries.append({
			"node": cand,
			"dist": dist
		})

	if validEntries.is_empty():
		return null

	# Taunt override picks the nearest defender whose taunt radius covers origin.
	if allowTauntOverride:
		var bestTaunt: Node2D = null
		var bestTauntDist: float = INF
		for entry in validEntries:
			var cand: Node2D = entry["node"]
			var dist: float = float(entry["dist"])
			var tauntRad: float = getCandidateTauntRadius(cand)
			if tauntRad > 0.0 and dist <= tauntRad and dist < bestTauntDist:
				bestTaunt = cand
				bestTauntDist = dist
		if bestTaunt != null:
			return bestTaunt

	if priority == "lowestAllyHp":
		var damagedPool: Array[Dictionary] = []
		for entry in validEntries:
			if getCandidateHpRatio(entry["node"]) < 0.999:
				damagedPool.append(entry)
		var pool: Array[Dictionary] = damagedPool if not damagedPool.is_empty() else validEntries
		var bestAlly: Node2D = null
		var bestRatio: float = INF
		var bestAllyDist: float = INF
		for entry in pool:
			var cand: Node2D = entry["node"]
			var dist: float = float(entry["dist"])
			var ratio: float = getCandidateHpRatio(cand)
			if ratio < bestRatio - 0.0001 or (absf(ratio - bestRatio) <= 0.0001 and dist < bestAllyDist):
				bestAlly = cand
				bestRatio = ratio
				bestAllyDist = dist
		return bestAlly

	if priority == "strongest":
		var bestStrong: Node2D = null
		var bestMaxHp: float = -INF
		var bestStrongDist: float = INF
		for entry in validEntries:
			var cand: Node2D = entry["node"]
			var dist: float = float(entry["dist"])
			var hpVal: float = getCandidateMaxHp(cand)
			if hpVal > bestMaxHp + 0.0001 or (absf(hpVal - bestMaxHp) <= 0.0001 and dist < bestStrongDist):
				bestStrong = cand
				bestMaxHp = hpVal
				bestStrongDist = dist
		return bestStrong

	# Default priority: nearest.
	var bestNearest: Node2D = null
	var bestDist: float = INF
	for entry in validEntries:
		var dist: float = float(entry["dist"])
		if dist < bestDist:
			bestNearest = entry["node"]
			bestDist = dist
	return bestNearest

# --- Area & Chain Queries ---

static func findTargetsInRadius(center: Vector2, candidates: Array, radius: float, canHitFlying: bool = true) -> Array:
	var results: Array = []
	if radius < 0.0:
		return results
	for cand in candidates:
		if cand == null or not is_instance_valid(cand):
			continue
		if not isCandidateAlive(cand):
			continue
		if not canHitFlying and isCandidateFlying(cand):
			continue
		if center.distance_to(getCandidatePosition(cand)) <= radius:
			results.append(cand)
	return results

# Builds an ordered unique chain starting with startTarget up to chainCount hits.
static func findChainTargets(startTarget: Node2D, candidates: Array, chainCount: int, jumpRadius: float, canHitFlying: bool = true) -> Array:
	var chain: Array = []
	if chainCount <= 0 or startTarget == null or not is_instance_valid(startTarget):
		return chain
	if not isCandidateAlive(startTarget):
		return chain
	if not canHitFlying and isCandidateFlying(startTarget):
		return chain

	chain.append(startTarget)
	var currentPos: Vector2 = getCandidatePosition(startTarget)

	while chain.size() < chainCount:
		var bestNext: Node2D = null
		var bestDist: float = INF
		for cand in candidates:
			if cand == null or not is_instance_valid(cand):
				continue
			if chain.has(cand):
				continue
			if not isCandidateAlive(cand):
				continue
			if not canHitFlying and isCandidateFlying(cand):
				continue
			var dist: float = currentPos.distance_to(getCandidatePosition(cand))
			if dist <= jumpRadius and dist < bestDist:
				bestNext = cand
				bestDist = dist
		if bestNext == null:
			break
		chain.append(bestNext)
		currentPos = getCandidatePosition(bestNext)

	return chain
