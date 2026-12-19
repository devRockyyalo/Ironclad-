class_name enemyTemplate
extends combatStatsTemplate

# Data template defining an enemy unit or chapter boss.

# --- Rewards & Boss Flags ---
@export var isBoss: bool = false
@export var xpDrop: float = 10.0
@export var energyDrop: float = 4.0
@export var goldDrop: int = 3

# --- Boss Ability ---
@export var bossAbilityId: String = ""
@export var bossAbilityCooldown: float = 0.0
