class_name turretTemplate
extends Resource

# Data template defining a battlement Turret or Aura Tower.

# --- Identity & Visual Paths ---
@export var id: String = ""
@export var displayName: String = ""
@export var description: String = ""
@export var baseTexturePath: String = ""
@export var headTexturePath: String = ""
@export var iconPath: String = ""

# --- Attack & Ballistics ---
@export var damage: float = 0.0
@export var fireRate: float = 1.0
@warning_ignore("shadowed_global_identifier")
@export var range: float = 250.0
@export var minRange: float = 0.0
@export var projectileSpeed: float = 460.0
@export var splashRadius: float = 0.0
@export var pierceCount: int = 1
@export var chainCount: int = 0
@export var bossDamageMult: float = 1.0
@export var canHitFlying: bool = false

# --- On-Hit Status Effects ---
@export var statusOnHit: String = ""
@export var statusDuration: float = 0.0
@export var statusPower: float = 0.0

# --- Aura Tower Configuration ---
@export var isAuraTower: bool = false
@export var auraRadius: float = 0.0
@export var auraTurretSpeedBonus: float = 0.0
@export var auraAllyDamageBonus: float = 0.0

# --- Meta Progression ---
@export var unlockCostGold: int = 0
