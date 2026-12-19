class_name heroTemplate
extends combatStatsTemplate

# Data template defining a playable Hero, its active skill, and its ultimate.

# --- Hero Sustain & Respawn ---
@export var lifestealPercent: float = 0.0
@export var respawnTime: float = 12.0

# --- Active Skill ---
@export var activeSkillId: String = ""
@export var activeSkillName: String = ""
@export var activeSkillCooldown: float = 6.0

# --- Ultimate Ability ---
@export var ultimateId: String = ""
@export var ultimateName: String = ""
@export var ultimateChargeNeeded: float = 100.0
@export var ultimateDuration: float = 6.0

# --- Meta Progression & Build 2 Scaffolding ---
@export var unlockCostGold: int = 0
@export var metaHpPerLevel: float = 25.0
@export var metaDamagePerLevel: float = 4.0
