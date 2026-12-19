class_name waveConfigTemplate
extends Resource

# Data template describing one spawn wave inside a level.

@export var waveNumber: int = 1
@export var enemyIds: Array[String] = []
@export var spawnCount: int = 6
@export var spawnInterval: float = 1.5
@export var laneHint: String = "any"
@export var bossId: String = ""
