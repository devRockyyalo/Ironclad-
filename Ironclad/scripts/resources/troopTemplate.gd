class_name troopTemplate
extends combatStatsTemplate

# Data template defining a deployable squad Troop and its tactical traits.

# --- Deployment & Squad ---
@export var energyCost: int = 25
@export var squadCount: int = 1
@export var deployCooldown: float = 1.0
@export var unlockCostGold: int = 0

# --- Tactical AI & Special Effects ---
@export var targetPriority: String = "nearest"
@export var healAmount: float = 0.0
@export var armorPiercePercent: float = 0.0
@export var aggroRadius: float = 0.0
@export var statusOnHit: String = ""
@export var knockbackForce: float = 0.0
