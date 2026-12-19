class_name facilityTemplate
extends Resource

# Data template defining an interior Fortress Facility (Levels 1-3).

# --- Identity & Visual Paths ---
@export var id: String = ""
@export var displayName: String = ""
@export var description: String = ""
@export var spritePath: String = ""
@export var iconPath: String = ""

# --- Level Scaling & Costs ---
@export var maxLevel: int = 3
@export var unlockCostGold: int = 0
@export var upgradeCosts: Array[int] = []
@export var levelModifiers: Array[Dictionary] = []

# --- Periodic Effect Hook ---
@export var periodicIntervalByLevel: Array[float] = []
@export var periodicActionId: String = ""
