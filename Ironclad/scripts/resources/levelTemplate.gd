class_name levelTemplate
extends Resource

# Data template describing a playable campaign or tutorial stage.

# --- Stage Identity ---
@export var id: String = ""
@export var chapterId: String = "chapter1"
@export var levelIndex: int = 1
@export var displayName: String = ""
@export var description: String = ""
@export var isTutorial: bool = false

# --- Map & Mechanics ---
@export var mapScenePath: String = ""
@export var chapterMechanicTag: String = ""
@export var waves: Array[waveConfigTemplate] = []

# --- Completion Gold Rewards ---
@export var firstClearGold: int = 100
@export var replayGold: int = 40
