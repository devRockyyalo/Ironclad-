class_name upgradeCardTemplate
extends Resource

# Data template defining an in-run roguelite level-up card or Combo Synergy.

@export var id: String = ""
@export var title: String = ""
@export var description: String = ""
@export var category: String = "standard"
@export var isCombo: bool = false
@export var maxStacks: int = 3
@export var statModifiers: Dictionary = {}
@export var synergyFlagId: String = ""
