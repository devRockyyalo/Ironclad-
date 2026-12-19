class_name spellTemplate
extends Resource

# Data template defining a hotbar Spell (drag AoE or instant global buff).

# --- Identity & Visual Path ---
@export var id: String = ""
@export var displayName: String = ""
@export var description: String = ""
@export var iconPath: String = ""

# --- Targeting & Timing ---
@export var targetMode: String = "dragAoe"
@export var cooldown: float = 8.0
@export var radius: float = 0.0
@export var duration: float = 0.0
@export var telegraphDelay: float = 0.0
@export var canHitFlying: bool = true

# --- Damage & Effects ---
@export var damage: float = 0.0
@export var tickDamage: float = 0.0
@export var statusEffect: String = ""
@export var statusDuration: float = 0.0
@export var buffType: String = ""
@export var buffAmount: float = 0.0

# --- Meta Progression ---
@export var unlockCostGold: int = 0
