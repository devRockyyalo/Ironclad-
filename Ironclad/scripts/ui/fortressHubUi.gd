class_name fortressHubUi
extends Control

# Fortress Hub meta-progression screen for Ironclad Build 1 (1280x720 landscape).
# Hosts 3 tabs: FORTRESS (live evolving preview + upgrades/pads), ARMORY & LOADOUT, and CAMPAIGN.

const mainMenuScenePath: String = "res://scenes/ui/mainMenu.tscn"
const battleScenePath: String = "res://scenes/battle/battleScene.tscn"
const fortressCoreScenePath: String = "res://scenes/entities/fortressCore.tscn"

# --- Exposed State & Node References ---
var previewFortress: fortressCore = null
var activeTabIndex: int = 0
var selectedTurretBrush: String = "archerTower"

# --- Dirty Tracking for Scoped Tab Refreshes ---
var fortressDirty: bool = false
var fortressPreviewDirty: bool = false
var armoryDirty: bool = false
var campaignDirty: bool = false

# --- Internal References ---
var uiBuilt: bool = false
var activeSaveRef: Object = null

var goldLabel: Label = null
var sandboxPill: PanelContainer = null
var tabButtons: Array[Button] = []
var tabPanels: Array[Control] = []

# Tab 0: Fortress
var previewTitleLabel: Label = null
var previewStatsLabel: Label = null
var fortressRightVBox: VBoxContainer = null

# Tab 1: Armory & Loadout
var loadoutStripRow: HBoxContainer = null
var armorySectionsVBox: VBoxContainer = null

# Tab 2: Campaign
var campaignVBox: VBoxContainer = null

# --- Lifecycle ---

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ensureUiBuilt()
	if activeSaveRef == null:
		activeSaveRef = getDefaultSave()
	refreshAll()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), pixelThemeHelper.colBgDark, true)
	var lineColor: Color = Color(0.11, 0.14, 0.20, 0.40)
	var step: float = 48.0
	var xPos: float = 0.0
	while xPos < size.x:
		draw_line(Vector2(xPos, 0.0), Vector2(xPos, size.y), lineColor, 1.0)
		xPos += step

# --- Dependency Helpers ---

func getDefaultSave() -> Node:
	return get_node_or_null("/root/saveManager")

func getCatalog() -> Node:
	var mainLoop: MainLoop = Engine.get_main_loop()
	if mainLoop is SceneTree:
		return (mainLoop as SceneTree).root.get_node_or_null("gameCatalog")
	return get_node_or_null("/root/gameCatalog")

func getAudio() -> Node:
	return get_node_or_null("/root/audioManager")

func getActiveSave() -> Object:
	if activeSaveRef != null:
		return activeSaveRef
	return getDefaultSave()

func bindSaveReference(saveRef: Object) -> void:
	ensureUiBuilt()
	activeSaveRef = saveRef
	refreshAll()

# --- Top-Level UI Construction ---

func ensureUiBuilt() -> void:
	if uiBuilt:
		return
	uiBuilt = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var rootVBox: VBoxContainer = VBoxContainer.new()
	rootVBox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rootVBox.add_theme_constant_override("separation", 0)
	add_child(rootVBox)

	buildTopBar(rootVBox)

	var contentMargin: MarginContainer = MarginContainer.new()
	contentMargin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	contentMargin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contentMargin.add_theme_constant_override("margin_left", 16)
	contentMargin.add_theme_constant_override("margin_right", 16)
	contentMargin.add_theme_constant_override("margin_top", 12)
	contentMargin.add_theme_constant_override("margin_bottom", 12)
	rootVBox.add_child(contentMargin)

	buildFortressTab(contentMargin)
	buildArmoryTab(contentMargin)
	buildCampaignTab(contentMargin)
	selectTab(0)

func buildTopBar(parentBox: VBoxContainer) -> void:
	var barPanel: PanelContainer = PanelContainer.new()
	barPanel.custom_minimum_size = Vector2(0.0, 62.0)
	barPanel.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(pixelThemeHelper.colPanelBg, pixelThemeHelper.colGoldDark, 2, 10))
	parentBox.add_child(barPanel)

	var hBox: HBoxContainer = HBoxContainer.new()
	hBox.add_theme_constant_override("separation", 12)
	hBox.alignment = BoxContainer.ALIGNMENT_CENTER
	barPanel.add_child(hBox)

	# Title cluster.
	var titleLabel: Label = pixelThemeHelper.makeLabel("IRONCLAD", 24, pixelThemeHelper.colGold)
	hBox.add_child(titleLabel)

	var hubSub: Label = pixelThemeHelper.makeLabel("HUB", 12, pixelThemeHelper.colCyan)
	hubSub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hBox.add_child(hubSub)

	# Tab switcher buttons.
	var tabRow: HBoxContainer = HBoxContainer.new()
	tabRow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabRow.alignment = BoxContainer.ALIGNMENT_CENTER
	tabRow.add_theme_constant_override("separation", 8)
	hBox.add_child(tabRow)

	var tabNames: Array[String] = ["FORTRESS", "ARMORY & LOADOUT", "CAMPAIGN"]
	tabButtons.clear()
	for i in range(tabNames.size()):
		var btn: Button = pixelThemeHelper.makeActionButton(tabNames[i], Vector2(180.0, 40.0), pixelThemeHelper.colCardBg, pixelThemeHelper.colPanelBorder, 13, 8, 4)
		var capturedIdx: int = i
		btn.pressed.connect(func():
			playClickSfx()
			selectTab(capturedIdx)
		)
		tabRow.add_child(btn)
		tabButtons.append(btn)

	# Sandbox pill (shown when sandboxUnlockAll is active).
	sandboxPill = PanelContainer.new()
	sandboxPill.visible = false
	sandboxPill.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(Color(0.32, 0.16, 0.44, 0.96), pixelThemeHelper.colPurple, 2, 6))
	var sbLbl: Label = pixelThemeHelper.makeLabel("SANDBOX", 11, pixelThemeHelper.colGold)
	sandboxPill.add_child(sbLbl)
	hBox.add_child(sandboxPill)

	# Gold badge.
	var goldPanel: PanelContainer = PanelContainer.new()
	goldPanel.custom_minimum_size = Vector2(126.0, 38.0)
	goldPanel.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(Color(0.18, 0.14, 0.06, 0.96), pixelThemeHelper.colGold, 2, 6))
	goldLabel = pixelThemeHelper.makeLabel("GOLD: 0", 13, pixelThemeHelper.colGold)
	goldLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goldLabel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	goldPanel.add_child(goldLabel)
	hBox.add_child(goldPanel)

	# Return to Main Menu button.
	var menuBtn: Button = pixelThemeHelper.makeActionButton("MAIN MENU", Vector2(118.0, 40.0), Color(0.20, 0.22, 0.28, 0.95), pixelThemeHelper.colPanelBorder, 12, 8, 4)
	menuBtn.pressed.connect(Callable(self, "onMainMenuPressed"))
	hBox.add_child(menuBtn)

# --- Tab 0: Fortress Evolution, Facilities & Turret Pads ---

func buildFortressTab(parentContainer: MarginContainer) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "fortressTab"
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 16)
	parentContainer.add_child(row)
	tabPanels.append(row)

	# Left Column: Framed live 460x440 SubViewport hosting fortressCore.tscn.
	var leftPanel: PanelContainer = PanelContainer.new()
	leftPanel.custom_minimum_size = Vector2(490.0, 0.0)
	leftPanel.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(pixelThemeHelper.colPanelBg, pixelThemeHelper.colGoldDark, 2, 14))
	row.add_child(leftPanel)

	var leftVBox: VBoxContainer = VBoxContainer.new()
	leftVBox.add_theme_constant_override("separation", 10)
	leftPanel.add_child(leftVBox)

	previewTitleLabel = pixelThemeHelper.makeLabel("TIER 1: TIMBER OUTPOST", 16, pixelThemeHelper.colGold)
	previewTitleLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	leftVBox.add_child(previewTitleLabel)

	var vpContainer: SubViewportContainer = SubViewportContainer.new()
	vpContainer.custom_minimum_size = Vector2(460.0, 440.0)
	vpContainer.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vpContainer.stretch = true
	vpContainer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	leftVBox.add_child(vpContainer)

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(460, 440)
	vp.handle_input_locally = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	vpContainer.add_child(vp)

	var meadowBg: ColorRect = ColorRect.new()
	meadowBg.position = Vector2(-420.0, -400.0)
	meadowBg.size = Vector2(840.0, 800.0)
	meadowBg.color = Color(0.13, 0.21, 0.14, 1.0)
	vp.add_child(meadowBg)

	var packedFort: PackedScene = load(fortressCoreScenePath)
	if packedFort != null:
		previewFortress = packedFort.instantiate() as fortressCore
		previewFortress.position = Vector2.ZERO
		vp.add_child(previewFortress)

	var cam: Camera2D = Camera2D.new()
	cam.position = Vector2.ZERO
	cam.zoom = Vector2(0.84, 0.84)
	cam.enabled = true
	vp.add_child(cam)

	var statsBox: PanelContainer = PanelContainer.new()
	statsBox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	statsBox.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(pixelThemeHelper.colCardBg, pixelThemeHelper.colPanelBorder, 1, 10))
	leftVBox.add_child(statsBox)

	previewStatsLabel = pixelThemeHelper.makeLabel("HP: 500 | Armor: 0%", 12, Color.WHITE)
	previewStatsLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	previewStatsLabel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	statsBox.add_child(previewStatsLabel)

	# Right Column: Scrollable upgrades, facilities, and turret pads.
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)

	fortressRightVBox = VBoxContainer.new()
	fortressRightVBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fortressRightVBox.add_theme_constant_override("separation", 12)
	scroll.add_child(fortressRightVBox)

# --- Tab 1: Armory & Loadout ---

func buildArmoryTab(parentContainer: MarginContainer) -> void:
	var vBox: VBoxContainer = VBoxContainer.new()
	vBox.name = "armoryTab"
	vBox.visible = false
	vBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vBox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vBox.add_theme_constant_override("separation", 12)
	parentContainer.add_child(vBox)
	tabPanels.append(vBox)

	var stripPanel: PanelContainer = PanelContainer.new()
	stripPanel.custom_minimum_size = Vector2(0.0, 138.0)
	stripPanel.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(pixelThemeHelper.colPanelBg, pixelThemeHelper.colGoldDark, 2, 10))
	vBox.add_child(stripPanel)

	loadoutStripRow = HBoxContainer.new()
	loadoutStripRow.alignment = BoxContainer.ALIGNMENT_CENTER
	loadoutStripRow.add_theme_constant_override("separation", 14)
	stripPanel.add_child(loadoutStripRow)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vBox.add_child(scroll)

	armorySectionsVBox = VBoxContainer.new()
	armorySectionsVBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	armorySectionsVBox.add_theme_constant_override("separation", 14)
	scroll.add_child(armorySectionsVBox)

# --- Tab 2: Campaign Map ---

func buildCampaignTab(parentContainer: MarginContainer) -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "campaignTab"
	scroll.visible = false
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parentContainer.add_child(scroll)
	tabPanels.append(scroll)

	campaignVBox = VBoxContainer.new()
	campaignVBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	campaignVBox.add_theme_constant_override("separation", 14)
	scroll.add_child(campaignVBox)

# --- Public Testable Actions & Tab Switching ---

func selectTab(tabIndex: int) -> void:
	activeTabIndex = clampi(tabIndex, 0, maxi(0, tabPanels.size() - 1))
	for i in range(tabPanels.size()):
		tabPanels[i].visible = (i == activeTabIndex)
	for i in range(tabButtons.size()):
		var isActive: bool = (i == activeTabIndex)
		tabButtons[i].add_theme_stylebox_override("normal", pixelThemeHelper.makeButtonStyle(
			Color(0.28, 0.24, 0.12, 0.96) if isActive else pixelThemeHelper.colCardBg,
			pixelThemeHelper.colGold if isActive else pixelThemeHelper.colPanelBorder,
			2, 8, 4
		))
		tabButtons[i].add_theme_color_override("font_color", pixelThemeHelper.colGold if isActive else Color.WHITE)

	# Lazily flush any tab marked dirty by edits on another tab.
	if activeTabIndex == 0 and fortressDirty:
		refreshFortressTab(fortressPreviewDirty)
	elif activeTabIndex == 1 and armoryDirty:
		refreshArmoryTab()
	elif activeTabIndex == 2 and campaignDirty:
		refreshCampaignTab()

func refreshAll() -> void:
	ensureUiBuilt()
	var saveRef: Object = getActiveSave()
	if saveRef == null:
		return
	refreshTopBar(saveRef)
	refreshFortressTab(true, saveRef)
	refreshArmoryTab(saveRef)
	refreshCampaignTab(saveRef)

func refreshTopBar(saveRef: Object = null) -> void:
	var targetSave: Object = saveRef if saveRef != null else getActiveSave()
	if targetSave == null:
		return
	var goldVal: int = int(targetSave.get("gold")) if ("gold" in targetSave) else 0
	var sandboxOn: bool = bool(targetSave.get("sandboxUnlockAll")) if ("sandboxUnlockAll" in targetSave) else false
	if goldLabel != null:
		goldLabel.text = "GOLD: %d" % goldVal
	if sandboxPill != null:
		sandboxPill.visible = sandboxOn
	if not isTurretSelectable(selectedTurretBrush, targetSave):
		selectedTurretBrush = "archerTower"

func refreshFortressTab(updatePreview: bool = true, saveRef: Object = null) -> void:
	var targetSave: Object = saveRef if saveRef != null else getActiveSave()
	if targetSave == null:
		return
	if updatePreview:
		refreshFortressPreview(targetSave)
		fortressPreviewDirty = false
	rebuildFortressRightPanel(targetSave)
	fortressDirty = false

func refreshArmoryTab(saveRef: Object = null) -> void:
	var targetSave: Object = saveRef if saveRef != null else getActiveSave()
	if targetSave == null:
		return
	rebuildArmoryPanel(targetSave)
	armoryDirty = false

func refreshCampaignTab(saveRef: Object = null) -> void:
	var targetSave: Object = saveRef if saveRef != null else getActiveSave()
	if targetSave == null:
		return
	rebuildCampaignPanel(targetSave)
	campaignDirty = false

func refreshFortressPreview(saveRef: Object) -> void:
	var tierNum: int = int(saveRef.get("fortressTier")) if ("fortressTier" in saveRef) else 1
	var wallReinf: int = int(saveRef.get("wallReinforceLevel")) if ("wallReinforceLevel" in saveRef) else 0
	var wallSpikes: int = int(saveRef.get("wallSpikesLevel")) if ("wallSpikesLevel" in saveRef) else 0
	var slots: Array = saveRef.get("slottedFacilities") if ("slottedFacilities" in saveRef) else []
	var pads: Array = saveRef.get("turretPads") if ("turretPads" in saveRef) else []

	if previewFortress != null:
		previewFortress.configureFromState(tierNum, wallReinf, wallSpikes, slots, pads)

	var catalog: Node = getCatalog()
	var tierData: fortressTierTemplate = catalog.getFortressTier(tierNum) if catalog != null else null
	var tierName: String = tierData.displayName if tierData != null else "Timber Outpost"
	var totalHp: int = int(previewFortress.getMaxHp()) if previewFortress != null else 500
	var totalArmor: int = int(round((previewFortress.health.baseArmor if (previewFortress != null and previewFortress.health != null) else 0.0) * 100.0))
	var thornsDmg: int = int(round(previewFortress.getThornsDamage())) if previewFortress != null else 0

	if previewTitleLabel != null:
		previewTitleLabel.text = "TIER %d: %s" % [tierNum, tierName.to_upper()]
	if previewStatsLabel != null:
		previewStatsLabel.text = (
			"Max HP: %d  |  Armor: %d%%  |  Thorns: %d\n" +
			"Turret Pads: %d  |  Facility Slots: %d\n" +
			"Wall Reinforce: Lv %d/3  |  Wall Spikes: Lv %d/3"
		) % [totalHp, totalArmor, thornsDmg, pads.size(), slots.size(), wallReinf, wallSpikes]

func attemptUpgradeFortressTier() -> bool:
	var saveRef: Object = getActiveSave()
	if saveRef == null or not saveRef.has_method("upgradeFortressTier"):
		return false
	var ok: bool = bool(saveRef.upgradeFortressTier())
	if ok:
		playLevelUpSfx()
		refreshTopBar(saveRef)
		refreshFortressTab(true, saveRef)
		armoryDirty = true
	return ok

func attemptUpgradeWall(trackId: String) -> bool:
	var saveRef: Object = getActiveSave()
	if saveRef == null or not saveRef.has_method("upgradeWallTrack"):
		return false
	var ok: bool = bool(saveRef.upgradeWallTrack(trackId))
	if ok:
		playClickSfx()
		refreshTopBar(saveRef)
		refreshFortressTab(true, saveRef)
		armoryDirty = true
	return ok

func attemptUpgradeOrUnlockFacility(facId: String) -> bool:
	var saveRef: Object = getActiveSave()
	if saveRef == null or not saveRef.has_method("upgradeOrUnlockFacility"):
		return false
	var ok: bool = bool(saveRef.upgradeOrUnlockFacility(facId))
	if ok:
		playClickSfx()
		refreshTopBar(saveRef)
		refreshFortressTab(false, saveRef)
		armoryDirty = true
	return ok

func attemptSlotFacility(slotIdx: int, facId: String) -> bool:
	var saveRef: Object = getActiveSave()
	if saveRef == null or not saveRef.has_method("setFacilitySlot"):
		return false
	var ok: bool = bool(saveRef.setFacilitySlot(slotIdx, facId))
	if ok:
		playClickSfx()
		refreshFortressTab(true, saveRef)
	return ok

func attemptAssignTurretPad(padIdx: int, turretId: String) -> bool:
	var saveRef: Object = getActiveSave()
	if saveRef == null or not saveRef.has_method("setTurretPad"):
		return false
	var ok: bool = bool(saveRef.setTurretPad(padIdx, turretId))
	if ok:
		playClickSfx()
		refreshFortressTab(true, saveRef)
	return ok

func attemptUnlockItem(category: String, id: String) -> bool:
	var saveRef: Object = getActiveSave()
	var catalog: Node = getCatalog()
	if saveRef == null or catalog == null or not saveRef.has_method("unlockItem"):
		return false
	var cost: int = getItemUnlockCost(category, id, catalog)
	if cost < 0:
		return false
	var ok: bool = bool(saveRef.unlockItem(category, id, cost))
	if ok:
		playLevelUpSfx()
		refreshTopBar(saveRef)
		if activeTabIndex == 1:
			refreshArmoryTab(saveRef)
			fortressDirty = true
		else:
			refreshFortressTab(false, saveRef)
			armoryDirty = true
	return ok

func attemptEquipHero(heroId: String) -> bool:
	var saveRef: Object = getActiveSave()
	if saveRef == null or not saveRef.has_method("setEquippedHero"):
		return false
	var ok: bool = bool(saveRef.setEquippedHero(heroId))
	if ok:
		playClickSfx()
		refreshArmoryTab(saveRef)
	return ok

func attemptToggleEquipTroop(troopId: String) -> bool:
	var saveRef: Object = getActiveSave()
	if saveRef == null or not saveRef.has_method("setEquippedTroops"):
		return false
	if not isItemUsable("troop", troopId, saveRef):
		return false
	var current: Array = saveRef.get("equippedTroops")
	var nextList: Array[String] = []
	for idVal in current:
		nextList.append(str(idVal))
	if nextList.has(troopId):
		return true
	# Rotate out oldest equipped troop so loadout always remains exactly 3 troops.
	while nextList.size() >= 3:
		nextList.remove_at(0)
	nextList.append(troopId)
	var ok: bool = bool(saveRef.setEquippedTroops(nextList))
	if ok:
		playClickSfx()
		refreshArmoryTab(saveRef)
	return ok

func attemptToggleEquipSpell(spellId: String) -> bool:
	var saveRef: Object = getActiveSave()
	if saveRef == null or not saveRef.has_method("setEquippedSpells"):
		return false
	if not isItemUsable("spell", spellId, saveRef):
		return false
	var current: Array = saveRef.get("equippedSpells")
	var nextList: Array[String] = []
	for idVal in current:
		nextList.append(str(idVal))
	if nextList.has(spellId):
		return true
	# Rotate out oldest equipped spell so loadout always remains exactly 2 spells.
	while nextList.size() >= 2:
		nextList.remove_at(0)
	nextList.append(spellId)
	var ok: bool = bool(saveRef.setEquippedSpells(nextList))
	if ok:
		playClickSfx()
		refreshArmoryTab(saveRef)
	return ok

func launchLevel(levelId: String, shouldTransition: bool = true) -> Dictionary:
	battleSceneController.pendingLevelId = levelId
	var route: Dictionary = {"scenePath": battleScenePath, "levelId": levelId}
	if shouldTransition and is_inside_tree():
		playClickSfx()
		get_tree().change_scene_to_file(battleScenePath)
	return route

# --- Tab 0 Dynamic Builders ---

func rebuildFortressRightPanel(saveRef: Object) -> void:
	if fortressRightVBox == null:
		return
	clearChildren(fortressRightVBox)
	var catalog: Node = getCatalog()
	if catalog == null:
		return

	var goldVal: int = int(saveRef.get("gold"))
	var tierNum: int = int(saveRef.get("fortressTier"))
	var wallReinf: int = int(saveRef.get("wallReinforceLevel"))
	var wallSpikes: int = int(saveRef.get("wallSpikesLevel"))
	var slots: Array = saveRef.get("slottedFacilities")
	var pads: Array = saveRef.get("turretPads")

	# 1. Fortress Tier Card.
	var tierCard: PanelContainer = makeSectionCard(fortressRightVBox, "FORTRESS TIER EVOLUTION", pixelThemeHelper.colGold)
	var tierBody: VBoxContainer = tierCard.get_node("body") as VBoxContainer
	var curTierData: fortressTierTemplate = catalog.getFortressTier(tierNum)
	var tierRow: HBoxContainer = HBoxContainer.new()
	tierRow.add_theme_constant_override("separation", 12)
	tierBody.add_child(tierRow)

	var tierDesc: String = "%s  (HP %d, Armor %d%%, %d Pads, %d Facility Slots)" % [
		curTierData.displayName, int(curTierData.maxHp), int(round(curTierData.baseArmor * 100.0)),
		curTierData.turretPadCount, curTierData.facilitySlotCount
	]
	var tierLbl: Label = pixelThemeHelper.makeLabel(tierDesc, 12, Color.WHITE)
	tierLbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tierLbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tierRow.add_child(tierLbl)

	if tierNum >= 3:
		var maxBtn: Button = pixelThemeHelper.makeActionButton("MAX TIER", Vector2(210.0, 38.0), Color(0.20, 0.22, 0.28, 0.9), pixelThemeHelper.colPanelBorder, 12, 8, 4)
		maxBtn.disabled = true
		tierRow.add_child(maxBtn)
	else:
		var nextTierData: fortressTierTemplate = catalog.getFortressTier(tierNum + 1)
		var upCost: int = nextTierData.upgradeGoldCost if nextTierData != null else 0
		var upBtn: Button = pixelThemeHelper.makeActionButton(
			"UPGRADE TO TIER %d (%d G)" % [tierNum + 1, upCost],
			Vector2(226.0, 38.0), Color(0.20, 0.36, 0.20, 0.96), pixelThemeHelper.colGold, 12, 8, 4
		)
		upBtn.disabled = goldVal < upCost
		upBtn.pressed.connect(Callable(self, "attemptUpgradeFortressTier"))
		tierRow.add_child(upBtn)

	# 2. Wall Upgrades Card.
	var wallCard: PanelContainer = makeSectionCard(fortressRightVBox, "WALL UPGRADES", pixelThemeHelper.colCyan)
	var wallBody: VBoxContainer = wallCard.get_node("body") as VBoxContainer
	var wallGrid: HBoxContainer = HBoxContainer.new()
	wallGrid.add_theme_constant_override("separation", 12)
	wallBody.add_child(wallGrid)

	var reinfCost: int = int(saveRef.getWallUpgradeCost("wallReinforce"))
	var spikesCost: int = int(saveRef.getWallUpgradeCost("wallSpikes"))
	wallGrid.add_child(makeWallTrackTile("Wall Reinforce", "wallReinforce", wallReinf, reinfCost, "+100 HP & +5% Armor/Lv", goldVal))
	wallGrid.add_child(makeWallTrackTile("Wall Spikes", "wallSpikes", wallSpikes, spikesCost, "Reflects melee damage", goldVal))

	# 3. Courtyard Facilities Card.
	var facCard: PanelContainer = makeSectionCard(fortressRightVBox, "COURTYARD FACILITIES", pixelThemeHelper.colEmerald)
	var facBody: VBoxContainer = facCard.get_node("body") as VBoxContainer

	# Active slot dropdown selectors (slots 1..3).
	var slotRow: HBoxContainer = HBoxContainer.new()
	slotRow.add_theme_constant_override("separation", 8)
	facBody.add_child(slotRow)
	var allFacs: Array[facilityTemplate] = catalog.getAllFacilities()
	for slotIdx in range(3):
		var slotBox: VBoxContainer = VBoxContainer.new()
		slotBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slotBox.add_theme_constant_override("separation", 2)
		slotRow.add_child(slotBox)
		if slotIdx >= slots.size():
			var lockLbl: Label = pixelThemeHelper.makeLabel("SLOT %d: LOCKED (Tier %d)" % [slotIdx + 1, slotIdx + 1], 11, pixelThemeHelper.colMuted)
			slotBox.add_child(lockLbl)
			continue
		slotBox.add_child(pixelThemeHelper.makeLabel("SLOT %d" % (slotIdx + 1), 11, pixelThemeHelper.colGold))
		var opt: OptionButton = OptionButton.new()
		opt.custom_minimum_size = Vector2(0.0, 32.0)
		opt.add_item("Empty", 0)
		opt.set_item_metadata(0, "")
		var currentFacId: String = str(slots[slotIdx])
		var selectIdx: int = 0
		var nextItemIdx: int = 1
		for facTpl in allFacs:
			if not isItemUsable("facility", facTpl.id, saveRef):
				continue
			opt.add_item(facTpl.displayName, nextItemIdx)
			opt.set_item_metadata(nextItemIdx, facTpl.id)
			if facTpl.id == currentFacId:
				selectIdx = nextItemIdx
			nextItemIdx += 1
		opt.selected = selectIdx
		var capturedSlot: int = slotIdx
		opt.item_selected.connect(func(itemIdx: int):
			var chosenId: String = str(opt.get_item_metadata(itemIdx))
			attemptSlotFacility(capturedSlot, chosenId)
		)
		slotBox.add_child(opt)

	# Facility unlock/upgrade list.
	for facTpl in allFacs:
		var facRow: HBoxContainer = HBoxContainer.new()
		facRow.add_theme_constant_override("separation", 8)
		facBody.add_child(facRow)

		facRow.add_child(makeIconRect(facTpl.iconPath, Vector2(36.0, 36.0)))
		var owned: bool = bool(saveRef.isUnlocked("facility", facTpl.id))
		var sandboxUsable: bool = (not owned) and isItemUsable("facility", facTpl.id, saveRef)
		var curLv: int = int(saveRef.get("facilityLevels").get(facTpl.id, 1)) if owned else 0
		var infoCol: VBoxContainer = VBoxContainer.new()
		infoCol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var facStatus: String = ("Lv %d/%d" % [curLv, facTpl.maxLevel]) if owned else ("SANDBOX" if sandboxUsable else "LOCKED")
		var facColor: Color = pixelThemeHelper.colEmerald if owned else (pixelThemeHelper.colPurple if sandboxUsable else pixelThemeHelper.colMuted)
		var titleText: String = "%s  (%s)" % [facTpl.displayName, facStatus]
		infoCol.add_child(pixelThemeHelper.makeLabel(titleText, 12, facColor))
		var descLbl: Label = pixelThemeHelper.makeLabel(facTpl.description, 10, pixelThemeHelper.colMuted)
		descLbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		infoCol.add_child(descLbl)
		facRow.add_child(infoCol)

		var capturedFacId: String = facTpl.id
		if not owned:
			var uBtn: Button = pixelThemeHelper.makeActionButton("UNLOCK (%d G)" % facTpl.unlockCostGold, Vector2(138.0, 34.0), Color(0.24, 0.20, 0.10, 0.95), pixelThemeHelper.colGold, 11, 8, 4)
			uBtn.disabled = goldVal < facTpl.unlockCostGold
			uBtn.pressed.connect(func(): attemptUpgradeOrUnlockFacility(capturedFacId))
			facRow.add_child(uBtn)
		elif curLv >= facTpl.maxLevel or curLv - 1 < 0 or curLv - 1 >= facTpl.upgradeCosts.size():
			var mBtn: Button = pixelThemeHelper.makeActionButton("MAX", Vector2(138.0, 34.0), Color(0.18, 0.20, 0.26, 0.9), pixelThemeHelper.colPanelBorder, 11, 8, 4)
			mBtn.disabled = true
			facRow.add_child(mBtn)
		else:
			var upFacCost: int = facTpl.upgradeCosts[curLv - 1]
			var upFacBtn: Button = pixelThemeHelper.makeActionButton("UPGRADE (%d G)" % upFacCost, Vector2(138.0, 34.0), Color(0.18, 0.34, 0.22, 0.96), pixelThemeHelper.colEmerald, 11, 8, 4)
			upFacBtn.disabled = goldVal < upFacCost
			upFacBtn.pressed.connect(func(): attemptUpgradeOrUnlockFacility(capturedFacId))
			facRow.add_child(upFacBtn)

	# 4. Turret Pads & Brush Card.
	var padCard: PanelContainer = makeSectionCard(fortressRightVBox, "TURRET PADS (%d ACTIVE)" % pads.size(), pixelThemeHelper.colGold)
	var padBody: VBoxContainer = padCard.get_node("body") as VBoxContainer
	padBody.add_child(pixelThemeHelper.makeLabel("1. Select a Turret Brush (duplicates allowed):", 11, pixelThemeHelper.colMuted))

	var brushGrid: GridContainer = GridContainer.new()
	brushGrid.columns = 4
	brushGrid.add_theme_constant_override("h_separation", 6)
	brushGrid.add_theme_constant_override("v_separation", 6)
	padBody.add_child(brushGrid)

	for tTpl in catalog.getAllTurrets():
		var usable: bool = isItemUsable("turret", tTpl.id, saveRef)
		var isSelected: bool = (selectedTurretBrush == tTpl.id)
		var btnText: String = tTpl.displayName if usable else "%s\n(%d G)" % [tTpl.displayName, tTpl.unlockCostGold]
		var brushBtn: Button = pixelThemeHelper.makeActionButton(
			btnText, Vector2(160.0, 44.0),
			Color(0.28, 0.24, 0.12, 0.96) if isSelected else pixelThemeHelper.colCardBg,
			pixelThemeHelper.colGold if isSelected else (pixelThemeHelper.colPanelBorder if usable else pixelThemeHelper.colCrimson),
			10, 8, 4
		)
		brushBtn.icon = spriteSheetHelper.loadSpriteTexture(tTpl.iconPath)
		brushBtn.expand_icon = true
		var capturedTurretId: String = tTpl.id
		if usable:
			brushBtn.pressed.connect(func():
				playClickSfx()
				selectedTurretBrush = capturedTurretId
				refreshFortressTab(false)
				armoryDirty = true
			)
		else:
			brushBtn.disabled = goldVal < tTpl.unlockCostGold
			brushBtn.pressed.connect(func():
				var prevBrush: String = selectedTurretBrush
				selectedTurretBrush = capturedTurretId
				if not attemptUnlockItem("turret", capturedTurretId):
					selectedTurretBrush = prevBrush
			)
		brushGrid.add_child(brushBtn)

	padBody.add_child(pixelThemeHelper.makeLabel("2. Click a Pad to mount the active Brush:", 11, pixelThemeHelper.colMuted))
	var padGrid: GridContainer = GridContainer.new()
	padGrid.columns = 4
	padGrid.add_theme_constant_override("h_separation", 6)
	padGrid.add_theme_constant_override("v_separation", 6)
	padBody.add_child(padGrid)

	for padIdx in range(pads.size()):
		var mountedId: String = str(pads[padIdx])
		var mountedTpl: turretTemplate = catalog.getTurret(mountedId) if not mountedId.is_empty() else null
		var padLabel: String = "PAD %d\n%s" % [padIdx + 1, mountedTpl.displayName if mountedTpl != null else "Empty"]
		var padBtn: Button = pixelThemeHelper.makeActionButton(padLabel, Vector2(160.0, 48.0), Color(0.14, 0.18, 0.26, 0.96), pixelThemeHelper.colCyan, 10, 8, 4)
		if mountedTpl != null:
			padBtn.icon = spriteSheetHelper.loadSpriteTexture(mountedTpl.iconPath)
			padBtn.expand_icon = true
		var capturedPadIdx: int = padIdx
		padBtn.pressed.connect(func(): attemptAssignTurretPad(capturedPadIdx, selectedTurretBrush))
		padGrid.add_child(padBtn)

func makeWallTrackTile(titleStr: String, trackId: String, level: int, cost: int, descStr: String, goldVal: int) -> PanelContainer:
	var tile: PanelContainer = PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(pixelThemeHelper.colCardBg, pixelThemeHelper.colPanelBorder, 1, 10))
	var vBox: VBoxContainer = VBoxContainer.new()
	vBox.add_theme_constant_override("separation", 6)
	tile.add_child(vBox)

	vBox.add_child(pixelThemeHelper.makeLabel("%s (Lv %d/3)" % [titleStr, level], 13, pixelThemeHelper.colCyan))
	vBox.add_child(pixelThemeHelper.makeLabel(descStr, 11, pixelThemeHelper.colMuted))
	var btnText: String = "MAX" if cost <= 0 else "UPGRADE (%d G)" % cost
	var btn: Button = pixelThemeHelper.makeActionButton(btnText, Vector2(0.0, 34.0), Color(0.18, 0.28, 0.36, 0.96), pixelThemeHelper.colCyan, 11, 8, 4)
	btn.disabled = (cost <= 0 or goldVal < cost)
	btn.pressed.connect(func(): attemptUpgradeWall(trackId))
	vBox.add_child(btn)
	return tile

# --- Tab 1 Dynamic Builders (Armory & Loadout) ---

func rebuildArmoryPanel(saveRef: Object) -> void:
	if loadoutStripRow == null or armorySectionsVBox == null:
		return
	clearChildren(loadoutStripRow)
	clearChildren(armorySectionsVBox)
	var catalog: Node = getCatalog()
	if catalog == null:
		return

	# Top Loadout Strip: 1 Hero + 3 Troops + 2 Spells with 64x64 icons.
	var heroTpl: heroTemplate = catalog.getHero(str(saveRef.get("equippedHero")))
	loadoutStripRow.add_child(makeLoadoutGroup("HERO (1)", [heroTpl.iconPath if heroTpl != null else ""], [heroTpl.displayName if heroTpl != null else "None"], pixelThemeHelper.colGold))

	var troopIcons: Array[String] = []
	var troopNames: Array[String] = []
	for tId in saveRef.get("equippedTroops"):
		var tTpl: troopTemplate = catalog.getTroop(str(tId))
		troopIcons.append(tTpl.iconPath if tTpl != null else "")
		troopNames.append(tTpl.displayName if tTpl != null else str(tId))
	loadoutStripRow.add_child(makeLoadoutGroup("TROOPS (3)", troopIcons, troopNames, pixelThemeHelper.colEmerald))

	var spellIcons: Array[String] = []
	var spellNames: Array[String] = []
	for sId in saveRef.get("equippedSpells"):
		var sTpl: spellTemplate = catalog.getSpell(str(sId))
		spellIcons.append(sTpl.iconPath if sTpl != null else "")
		spellNames.append(sTpl.displayName if sTpl != null else str(sId))
	loadoutStripRow.add_child(makeLoadoutGroup("SPELLS (2)", spellIcons, spellNames, pixelThemeHelper.colCyan))

	# Roster grids: Heroes (3), Troops (8), Turrets (8), Spells (8).
	buildArmoryGridSection("HEROES (3)", "hero", catalog.getAllHeroes(), saveRef, 3, pixelThemeHelper.colGold)
	buildArmoryGridSection("TROOPS (8)", "troop", catalog.getAllTroops(), saveRef, 4, pixelThemeHelper.colEmerald)
	buildArmoryGridSection("TURRETS (8)", "turret", catalog.getAllTurrets(), saveRef, 4, pixelThemeHelper.colGoldDark)
	buildArmoryGridSection("SPELLS (8)", "spell", catalog.getAllSpells(), saveRef, 4, pixelThemeHelper.colCyan)

func makeLoadoutGroup(headerText: String, iconPaths: Array, names: Array, accentColor: Color) -> VBoxContainer:
	var groupBox: VBoxContainer = VBoxContainer.new()
	groupBox.add_theme_constant_override("separation", 4)
	var header: Label = pixelThemeHelper.makeLabel(headerText, 11, accentColor)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	groupBox.add_child(header)

	var slotsRow: HBoxContainer = HBoxContainer.new()
	slotsRow.add_theme_constant_override("separation", 8)
	slotsRow.alignment = BoxContainer.ALIGNMENT_CENTER
	groupBox.add_child(slotsRow)

	for i in range(iconPaths.size()):
		var slotCol: VBoxContainer = VBoxContainer.new()
		slotCol.custom_minimum_size = Vector2(78.0, 78.0)
		slotCol.alignment = BoxContainer.ALIGNMENT_CENTER
		var frame: PanelContainer = PanelContainer.new()
		frame.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(pixelThemeHelper.colCardBg, accentColor, 2, 2))
		frame.add_child(makeIconRect(str(iconPaths[i]), Vector2(64.0, 64.0)))
		slotCol.add_child(frame)
		var lbl: Label = pixelThemeHelper.makeLabel(str(names[i]), 9, Color.WHITE)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.clip_text = true
		lbl.custom_minimum_size = Vector2(76.0, 0.0)
		slotCol.add_child(lbl)
		slotsRow.add_child(slotCol)
	return groupBox

func buildArmoryGridSection(titleStr: String, category: String, items: Array, saveRef: Object, colCount: int, accent: Color) -> void:
	var sectionCard: PanelContainer = makeSectionCard(armorySectionsVBox, titleStr, accent)
	var body: VBoxContainer = sectionCard.get_node("body") as VBoxContainer
	var grid: GridContainer = GridContainer.new()
	grid.columns = colCount
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	body.add_child(grid)

	var goldVal: int = int(saveRef.get("gold"))
	var equippedHeroId: String = str(saveRef.get("equippedHero"))
	var equippedTroopIds: Array = saveRef.get("equippedTroops")
	var equippedSpellIds: Array = saveRef.get("equippedSpells")

	for item in items:
		var itemId: String = str(item.id)
		var owned: bool = bool(saveRef.isUnlocked(category, itemId))
		var usable: bool = isItemUsable(category, itemId, saveRef)
		var isEquipped: bool = (
			(category == "hero" and equippedHeroId == itemId)
			or (category == "troop" and equippedTroopIds.has(itemId))
			or (category == "spell" and equippedSpellIds.has(itemId))
			or (category == "turret" and selectedTurretBrush == itemId)
		)

		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0.0, 140.0)
		card.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(pixelThemeHelper.colCardBg, pixelThemeHelper.colGold if isEquipped else (accent if usable else pixelThemeHelper.colPanelBorder), 2 if isEquipped else 1, 8))
		grid.add_child(card)

		var vBox: VBoxContainer = VBoxContainer.new()
		vBox.add_theme_constant_override("separation", 6)
		card.add_child(vBox)

		var topRow: HBoxContainer = HBoxContainer.new()
		topRow.add_theme_constant_override("separation", 8)
		vBox.add_child(topRow)
		topRow.add_child(makeIconRect(str(item.iconPath), Vector2(44.0, 44.0)))

		var headCol: VBoxContainer = VBoxContainer.new()
		headCol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nameLbl: Label = pixelThemeHelper.makeLabel(str(item.displayName), 12, pixelThemeHelper.colGold if isEquipped else Color.WHITE)
		nameLbl.clip_text = true
		headCol.add_child(nameLbl)
		var statusTag: String = "EQUIPPED" if isEquipped else ("OWNED" if owned else ("SANDBOX" if usable else "LOCKED"))
		headCol.add_child(pixelThemeHelper.makeLabel(statusTag, 10, pixelThemeHelper.colGold if isEquipped else (pixelThemeHelper.colEmerald if owned else (pixelThemeHelper.colPurple if usable else pixelThemeHelper.colCrimson))))
		topRow.add_child(headCol)

		var statLbl: Label = pixelThemeHelper.makeLabel(formatItemSummary(category, item), 10, pixelThemeHelper.colMuted)
		statLbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		statLbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vBox.add_child(statLbl)

		var capturedId: String = itemId
		if not usable:
			var cost: int = int(item.unlockCostGold)
			var unlockBtn: Button = pixelThemeHelper.makeActionButton("UNLOCK (%d G)" % cost, Vector2(0.0, 32.0), Color(0.28, 0.22, 0.10, 0.96), pixelThemeHelper.colGold, 11, 8, 4)
			unlockBtn.disabled = goldVal < cost
			unlockBtn.pressed.connect(func(): attemptUnlockItem(category, capturedId))
			vBox.add_child(unlockBtn)
		else:
			var btnLabel: String = "BRUSH ACTIVE" if (category == "turret" and isEquipped) else ("SELECT BRUSH" if category == "turret" else ("EQUIPPED" if isEquipped else "EQUIP"))
			var equipBtn: Button = pixelThemeHelper.makeActionButton(btnLabel, Vector2(0.0, 32.0), Color(0.24, 0.20, 0.10, 0.96) if isEquipped else Color(0.16, 0.26, 0.34, 0.96), pixelThemeHelper.colGold if isEquipped else accent, 11, 8, 4)
			equipBtn.disabled = isEquipped
			equipBtn.pressed.connect(func():
				if category == "hero":
					attemptEquipHero(capturedId)
				elif category == "troop":
					attemptToggleEquipTroop(capturedId)
				elif category == "spell":
					attemptToggleEquipSpell(capturedId)
				elif category == "turret":
					playClickSfx()
					selectedTurretBrush = capturedId
					refreshArmoryTab()
					fortressDirty = true
			)
			vBox.add_child(equipBtn)

# --- Tab 2 Dynamic Builders (Campaign Map) ---

func rebuildCampaignPanel(saveRef: Object) -> void:
	if campaignVBox == null:
		return
	clearChildren(campaignVBox)
	var catalog: Node = getCatalog()
	if catalog == null:
		return

	var cleared: Array = saveRef.get("clearedLevels")

	# Chapter Header Banner + Tutorial Replay.
	var headerPanel: PanelContainer = PanelContainer.new()
	headerPanel.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(pixelThemeHelper.colPanelBg, pixelThemeHelper.colGoldDark, 2, 16))
	campaignVBox.add_child(headerPanel)

	var hRow: HBoxContainer = HBoxContainer.new()
	hRow.add_theme_constant_override("separation", 16)
	headerPanel.add_child(hRow)

	var titleCol: VBoxContainer = VBoxContainer.new()
	titleCol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titleCol.add_child(pixelThemeHelper.makeLabel("CHAPTER 1: GREENWOOD FRONTIER", 22, pixelThemeHelper.colGold))
	titleCol.add_child(pixelThemeHelper.makeLabel("Hold the frontier roads through waves of raiders, archers, harpies, and the Iron Ram boss.", 13, pixelThemeHelper.colMuted))
	hRow.add_child(titleCol)

	var replayTutBtn: Button = pixelThemeHelper.makeActionButton("REPLAY TUTORIAL", Vector2(190.0, 46.0), Color(0.16, 0.24, 0.34, 0.96), pixelThemeHelper.colCyan, 13, 8, 4)
	replayTutBtn.pressed.connect(func(): launchLevel("tutorialLevel", true))
	hRow.add_child(replayTutBtn)

	# Playable Chapter 1 Cards (1-1 to 1-3).
	var cardsRow: HBoxContainer = HBoxContainer.new()
	cardsRow.add_theme_constant_override("separation", 14)
	campaignVBox.add_child(cardsRow)

	var playableIds: Array[String] = ["level1_1", "level1_2", "level1_3"]
	for lvlId in playableIds:
		var lvl: levelTemplate = catalog.getLevel(lvlId)
		if lvl == null:
			continue
		var isBossStage: bool = (lvl.chapterMechanicTag == "bossSiege")
		var isCleared: bool = cleared.has(lvlId)
		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0.0, 300.0)
		card.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(pixelThemeHelper.colPanelBg, pixelThemeHelper.colCrimson if isBossStage else pixelThemeHelper.colGoldDark, 2, 16))
		cardsRow.add_child(card)

		var vBox: VBoxContainer = VBoxContainer.new()
		vBox.add_theme_constant_override("separation", 10)
		card.add_child(vBox)

		var badgeRow: HBoxContainer = HBoxContainer.new()
		vBox.add_child(badgeRow)
		var numLbl: Label = pixelThemeHelper.makeLabel("STAGE 1-%d" % lvl.levelIndex, 13, pixelThemeHelper.colCrimson if isBossStage else pixelThemeHelper.colCyan)
		numLbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		badgeRow.add_child(numLbl)
		if isBossStage:
			badgeRow.add_child(pixelThemeHelper.makeLabel("BOSS", 12, pixelThemeHelper.colCrimson))
		if isCleared:
			badgeRow.add_child(pixelThemeHelper.makeLabel("  CLEARED", 12, pixelThemeHelper.colEmerald))

		var nameLbl: Label = pixelThemeHelper.makeLabel(lvl.displayName, 20, pixelThemeHelper.colGold)
		nameLbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vBox.add_child(nameLbl)

		var mechLbl: Label = pixelThemeHelper.makeLabel("Waves: %d  |  Feature: %s" % [lvl.waves.size(), formatMechanicTag(lvl.chapterMechanicTag)], 12, pixelThemeHelper.colCyan)
		vBox.add_child(mechLbl)

		var descLbl: Label = pixelThemeHelper.makeLabel(lvl.description, 13, Color.WHITE)
		descLbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		descLbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vBox.add_child(descLbl)

		var rewardLbl: Label = pixelThemeHelper.makeLabel("First Clear: %d G  |  Replay: %d G" % [lvl.firstClearGold, lvl.replayGold], 12, pixelThemeHelper.colGold)
		vBox.add_child(rewardLbl)

		var capturedLvlId: String = lvl.id
		var startBtn: Button = pixelThemeHelper.makeActionButton("START SIEGE", Vector2(0.0, 48.0), Color(0.20, 0.42, 0.24, 0.96) if not isBossStage else Color(0.46, 0.16, 0.18, 0.96), pixelThemeHelper.colGold, 15, 8, 4)
		startBtn.pressed.connect(func(): launchLevel(capturedLvlId, true))
		vBox.add_child(startBtn)

	# Locked Chapter Roadmap Strip (1-4 .. 1-10).
	var roadPanel: PanelContainer = makeSectionCard(campaignVBox, "CHAPTER 1 ROADMAP (COMING SOON)", pixelThemeHelper.colMuted)
	var roadBody: VBoxContainer = roadPanel.get_node("body") as VBoxContainer
	var roadRow: HBoxContainer = HBoxContainer.new()
	roadRow.add_theme_constant_override("separation", 8)
	roadBody.add_child(roadRow)

	for stageNum in range(4, 11):
		var chip: PanelContainer = PanelContainer.new()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if stageNum == 10:
			chip.size_flags_stretch_ratio = 2.6
		chip.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(Color(0.09, 0.10, 0.14, 0.85), Color(0.32, 0.36, 0.44, 0.75), 1, 8))
		var chipText: String = "1-10\nCHAPTER BOSS\nCOMING SOON" if stageNum == 10 else "1-%d\nLOCKED" % stageNum
		var chipLbl: Label = pixelThemeHelper.makeLabel(chipText, 11, pixelThemeHelper.colCrimson if stageNum == 10 else pixelThemeHelper.colMuted)
		chipLbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chipLbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chip.add_child(chipLbl)
		roadRow.add_child(chip)

# --- Helpers ---

func isItemUsable(category: String, id: String, saveRef: Object) -> bool:
	if saveRef.has_method("isUnlockedOrSandbox"):
		return bool(saveRef.isUnlockedOrSandbox(category, id))
	return false

func isTurretSelectable(turretId: String, saveRef: Object) -> bool:
	return isItemUsable("turret", turretId, saveRef)

func getItemUnlockCost(category: String, id: String, catalog: Node) -> int:
	match category.to_lower():
		"hero", "heroes":
			var h: heroTemplate = catalog.getHero(id)
			return h.unlockCostGold if h != null else -1
		"troop", "troops":
			var t: troopTemplate = catalog.getTroop(id)
			return t.unlockCostGold if t != null else -1
		"turret", "turrets":
			var tu: turretTemplate = catalog.getTurret(id)
			return tu.unlockCostGold if tu != null else -1
		"spell", "spells":
			var sp: spellTemplate = catalog.getSpell(id)
			return sp.unlockCostGold if sp != null else -1
		"facility", "facilities":
			var f: facilityTemplate = catalog.getFacility(id)
			return f.unlockCostGold if f != null else -1
	return -1

func formatMechanicTag(tag: String) -> String:
	match tag:
		"bossSiege":
			return "BOSS SIEGE"
		"barricades", "frontierBarricades":
			return "FRONTIER BARRICADES"
		"bottlenecks", "roadBottlenecks":
			return "ROAD BOTTLENECKS"
		"tutorial":
			return "TUTORIAL"
		_:
			return tag.replace("_", " ").to_upper()

func formatTargetMode(mode: String) -> String:
	match mode:
		"dragAoe":
			return "Drag AoE"
		"instantGlobal":
			return "Instant Buff"
		_:
			return mode

func formatItemSummary(category: String, item: Variant) -> String:
	match category:
		"hero":
			return "HP %d | DMG %d | %s\nSkill: %s" % [int(item.maxHp), int(item.attackDamage), str(item.attackMode).to_upper(), str(item.activeSkillName)]
		"troop":
			return "Energy %d | Squad x%d | HP %d\n%s" % [int(item.energyCost), int(item.squadCount), int(item.maxHp), str(item.description)]
		"turret":
			return "DMG %d | Rate %.1f | Rng %d\n%s" % [int(item.damage), float(item.fireRate), int(item.range), str(item.description)]
		"spell":
			return "%s | CD %.0fs\n%s" % [formatTargetMode(str(item.targetMode)), float(item.cooldown), str(item.description)]
	return ""

func makeSectionCard(parentNode: Node, titleText: String, accentColor: Color) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", pixelThemeHelper.makePanelStyle(pixelThemeHelper.colPanelBg, accentColor.darkened(0.25), 2, 12))
	parentNode.add_child(panel)

	var vBox: VBoxContainer = VBoxContainer.new()
	vBox.name = "body"
	vBox.add_theme_constant_override("separation", 8)
	panel.add_child(vBox)

	vBox.add_child(pixelThemeHelper.makeLabel(titleText, 13, accentColor))
	return panel

func makeIconRect(iconPath: String, minSize: Vector2) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.custom_minimum_size = minSize
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.texture = spriteSheetHelper.loadSpriteTexture(iconPath)
	return rect

func clearChildren(container: Node) -> void:
	if container == null:
		return
	var kids: Array[Node] = container.get_children()
	for child in kids:
		container.remove_child(child)
		if is_inside_tree():
			child.queue_free()
		else:
			child.free()

func onMainMenuPressed() -> void:
	playClickSfx()
	if is_inside_tree():
		get_tree().change_scene_to_file(mainMenuScenePath)

func playClickSfx() -> void:
	var audio: Node = getAudio()
	if audio != null and audio.has_method("playClick"):
		audio.playClick()

func playLevelUpSfx() -> void:
	var audio: Node = getAudio()
	if audio != null and audio.has_method("playLevelUp"):
		audio.playLevelUp()

# --- Runtime Telemetry Hook ---

func getRuntimeTelemetry() -> Dictionary:
	var saveRef: Object = getActiveSave()
	return {
		"screen": "fortressHub",
		"activeTab": activeTabIndex,
		"gold": int(saveRef.get("gold")) if (saveRef != null and "gold" in saveRef) else 0,
		"fortressTier": int(saveRef.get("fortressTier")) if (saveRef != null and "fortressTier" in saveRef) else 1,
		"wallReinforceLevel": int(saveRef.get("wallReinforceLevel")) if (saveRef != null and "wallReinforceLevel" in saveRef) else 0,
		"wallSpikesLevel": int(saveRef.get("wallSpikesLevel")) if (saveRef != null and "wallSpikesLevel" in saveRef) else 0,
		"sandboxUnlockAll": bool(saveRef.get("sandboxUnlockAll")) if (saveRef != null and "sandboxUnlockAll" in saveRef) else false,
		"selectedTurretBrush": selectedTurretBrush,
		"equippedHero": str(saveRef.get("equippedHero")) if (saveRef != null and "equippedHero" in saveRef) else "",
		"equippedTroops": saveRef.get("equippedTroops").duplicate() if (saveRef != null and "equippedTroops" in saveRef) else [],
		"equippedSpells": saveRef.get("equippedSpells").duplicate() if (saveRef != null and "equippedSpells" in saveRef) else []
	}
