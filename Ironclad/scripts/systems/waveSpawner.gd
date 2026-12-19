class_name waveSpawner
extends Node

# Wave progression and perimeter border spawner locked strictly to the 1600x900 logical arena.
# Wide 20:9 displays render scenic outer terrain beyond 1600x900 while spawns stay inside the border.

const defaultArenaRect: Rect2 = Rect2(0.0, 0.0, 1600.0, 900.0)
const borderInset: float = 16.0
const waveBreatherSeconds: float = 1.8
const scaleStepPerWave: float = 0.14

# --- State Properties ---
var levelData: levelTemplate = null
var arenaRect: Rect2 = defaultArenaRect
var currentWaveIndex: int = 0
var spawnedInWave: int = 0
var bossSpawnedInWave: bool = false
var waveDelayTimer: float = 0.0
var spawnTimer: float = 0.0
var allWavesSpawned: bool = false
var waitingForNextWave: bool = false
var rng: RandomNumberGenerator = null

# --- Initialization ---

func _init() -> void:
	rng = RandomNumberGenerator.new()
	rng.randomize()

func setup(level: levelTemplate, bounds := defaultArenaRect) -> void:
	levelData = level
	arenaRect = bounds
	currentWaveIndex = 0
	spawnedInWave = 0
	bossSpawnedInWave = false
	waveDelayTimer = 0.0
	spawnTimer = 0.0
	waitingForNextWave = false
	allWavesSpawned = (levelData == null or levelData.waves.is_empty())
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()

# --- Perimeter Border Spawning ---

# Returns a point strictly inside arenaRect along its inset border matching laneHint.
func getSpawnPointOnBorder(laneHint := "all", rngOverride: RandomNumberGenerator = null) -> Vector2:
	var activeRng: RandomNumberGenerator = rngOverride if rngOverride != null else rng
	if activeRng == null:
		activeRng = RandomNumberGenerator.new()
		activeRng.randomize()

	var minX: float = arenaRect.position.x + borderInset
	var maxX: float = arenaRect.end.x - borderInset
	var minY: float = arenaRect.position.y + borderInset
	var maxY: float = arenaRect.end.y - borderInset
	if maxX < minX:
		var midX: float = arenaRect.position.x + arenaRect.size.x * 0.5
		minX = midX
		maxX = midX
	if maxY < minY:
		var midY: float = arenaRect.position.y + arenaRect.size.y * 0.5
		minY = midY
		maxY = midY

	var edge: String = pickEdgeForLaneHint(laneHint, activeRng)
	match edge:
		"north":
			return Vector2(activeRng.randf_range(minX, maxX), minY)
		"south":
			return Vector2(activeRng.randf_range(minX, maxX), maxY)
		"west":
			return Vector2(minX, activeRng.randf_range(minY, maxY))
		_:
			return Vector2(maxX, activeRng.randf_range(minY, maxY))

func pickEdgeForLaneHint(laneHint: String, activeRng: RandomNumberGenerator) -> String:
	match laneHint:
		"east":
			return "east"
		"west":
			return "west"
		"north":
			return "north"
		"south":
			return "south"
		"eastWest":
			return "west" if activeRng.randi_range(0, 1) == 0 else "east"
		"northSouth":
			return "north" if activeRng.randi_range(0, 1) == 0 else "south"
		_:
			var edges: Array[String] = ["north", "south", "west", "east"]
			return edges[activeRng.randi_range(0, edges.size() - 1)]

# --- Per-Tick Wave Progression ---

func tick(delta: float, activeEnemyCount: int, spawnCallback: Callable) -> Dictionary:
	var totalWaves: int = levelData.waves.size() if levelData != null else 0
	var waveChanged: bool = false
	var spawnedBoss: bool = false
	var spawnedThisTick: bool = false

	if totalWaves == 0:
		return {
			"waveChanged": false,
			"waveNumber": 0,
			"totalWaves": 0,
			"spawnedBoss": false,
			"victory": true
		}

	if allWavesSpawned:
		return {
			"waveChanged": false,
			"waveNumber": totalWaves,
			"totalWaves": totalWaves,
			"spawnedBoss": false,
			"victory": isAllWavesCleared(activeEnemyCount)
		}

	var safeDelta: float = maxf(0.0, delta)
	var wave: waveConfigTemplate = levelData.waves[currentWaveIndex]
	var waveScale: float = 1.0 + float(currentWaveIndex) * scaleStepPerWave
	var needsBoss: bool = not wave.bossId.is_empty()
	var waveSpawnsComplete: bool = (spawnedInWave >= wave.spawnCount) and (not needsBoss or bossSpawnedInWave)

	if not waveSpawnsComplete:
		spawnTimer -= safeDelta
		while spawnTimer <= 0.0 and not waveSpawnsComplete:
			if spawnedInWave < wave.spawnCount:
				var enemyId: String = pickEnemyIdForWave(wave, spawnedInWave)
				if not enemyId.is_empty() and spawnCallback.is_valid():
					var pos: Vector2 = getSpawnPointOnBorder(wave.laneHint)
					spawnCallback.call(enemyId, pos, waveScale, false)
					spawnedThisTick = true
				spawnedInWave += 1
				spawnTimer += maxf(0.1, wave.spawnInterval)
			elif needsBoss and not bossSpawnedInWave:
				if spawnCallback.is_valid():
					var bossPos: Vector2 = getSpawnPointOnBorder(wave.laneHint)
					spawnCallback.call(wave.bossId, bossPos, waveScale, true)
					spawnedThisTick = true
				bossSpawnedInWave = true
				spawnedBoss = true
				spawnTimer = 0.0
			waveSpawnsComplete = (spawnedInWave >= wave.spawnCount) and (not needsBoss or bossSpawnedInWave)

	if waveSpawnsComplete:
		if currentWaveIndex >= totalWaves - 1:
			allWavesSpawned = true
		elif activeEnemyCount <= 0 and not spawnedThisTick:
			if not waitingForNextWave:
				waitingForNextWave = true
				waveDelayTimer = waveBreatherSeconds
			else:
				waveDelayTimer = maxf(0.0, waveDelayTimer - safeDelta)
				if waveDelayTimer <= 0.0:
					waitingForNextWave = false
					currentWaveIndex += 1
					spawnedInWave = 0
					bossSpawnedInWave = false
					spawnTimer = 0.0
					waveChanged = true

	var victoryNow: bool = (not spawnedThisTick) and isAllWavesCleared(activeEnemyCount)
	return {
		"waveChanged": waveChanged,
		"waveNumber": mini(currentWaveIndex + 1, totalWaves),
		"totalWaves": totalWaves,
		"spawnedBoss": spawnedBoss,
		"victory": victoryNow
	}

func pickEnemyIdForWave(wave: waveConfigTemplate, spawnIdx: int) -> String:
	if wave == null or wave.enemyIds.is_empty():
		return ""
	return str(wave.enemyIds[spawnIdx % wave.enemyIds.size()])

func isAllWavesCleared(activeEnemyCount: int) -> bool:
	return allWavesSpawned and activeEnemyCount <= 0
