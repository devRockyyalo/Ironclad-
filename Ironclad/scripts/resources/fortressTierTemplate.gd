class_name fortressTierTemplate
extends Resource

# Data template defining one Fortress evolution tier (Tiers 1-3 in Build 1).

# --- Tier Identity & Visual Paths ---
@export var tier: int = 1
@export var displayName: String = ""
@export var keepSpritePath: String = ""
@export var wallSpritePath: String = ""

# --- Defense & Capacity Stats ---
@export var maxHp: float = 500.0
@export var baseArmor: float = 0.0
@export var turretPadCount: int = 4
@export var facilitySlotCount: int = 1
@export var deployRadius: float = 205.0

# --- Meta Upgrade Cost ---
@export var upgradeGoldCost: int = 0
