class_name combatStatsTemplate
extends Resource

# Base data template shared by heroes, troops, and enemies.
# Stores identity, standardized sprite path strings, and core combat stats.

# --- Identity & Visual Paths ---
@export var id: String = ""
@export var displayName: String = ""
@export var description: String = ""
@export var spriteSheetPath: String = ""
@export var iconPath: String = ""

# --- Core Combat Stats ---
@export var maxHp: float = 100.0
@export var armorPercent: float = 0.0
@export var moveSpeed: float = 100.0
@export var attackDamage: float = 10.0
@export var attackRate: float = 1.0
@export var attackRange: float = 40.0
@export var attackMode: String = "melee"
@export var damageElement: String = "physical"

# --- Air / Collision Flags ---
@export var isFlying: bool = false
@export var canHitFlying: bool = false
@export var collisionRadius: float = 16.0
