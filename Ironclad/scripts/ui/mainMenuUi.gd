class_name mainMenuUi
extends Control

# Main Menu screen for Ironclad Build 1 (1280x720 landscape pixel-art iron-and-gold theme).
# Displays live evolving Fortress preview, PLAY/CONTINUE routing, Settings modal, and Sandbox toggle.

const battleScenePath: String = "res://scenes/battle/battleScene.tscn"
const fortressHubScenePath: String = "res://scenes/ui/fortressHub.tscn"
const fortressCoreScenePath: String = "res://scenes/entities/fortressCore.tscn"

# --- Color Palette (Iron & Aged Gold Pixel Theme) ---
const colBgDark: Color = Color(0.06, 0.08, 0.11, 1.0)
const colPanelBg: Color = Color(0.09, 0.11, 0.16, 0.94)
const colPanelBorder: Color = Color(0.48, 0.54, 0.64, 0.95)
const colGold: Color = Color(0.96, 0.80, 0.30, 1.0)
const colGoldDark: Color = Color(0.62, 0.48, 0.16, 1.0)
const colCyan: Color = Color(0.32, 0.86, 1.0, 1.0)
const colEmerald: Color = Color(0.24, 0.72, 0.38, 1.0)
const colCrimson: Color = Color(0.76, 0.24, 0.24, 1.0)
const colPurple: Color = Color(0.76, 0.42, 1.0, 1.0)
const colMuted: Color = Color(0.72, 0.76, 0.84, 1.0)

# --- Exposed References for Tests & Runtime Bridge ---
var playButton: Button = null
var settingsButton: Button = null
var quitButton: Button = null
var previewFortress: fortressCore = null

# --- Internal UI References ---
var uiBuilt: bool = false
var syncingUi: bool = false
var resetConfirmArmed: bool = false
var activeSaveRef: Object = null

var statusBadgeLabel: Label = null
var previewHeaderLabel: Label = null
var previewFooterLabel: Label = null

var settingsModal: ColorRect = null
var volumeSlider: HSlider = null
var volumePercentLabel: Label = null
var heroControlButton: Button = null
var sandboxToggleButton: Button = null
var resetSaveButton: Button = null

# --- Lifecycle ---

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ensureUiBuilt()
	if activeSaveRef == null:
		activeSaveRef = getDefaultSave()
	refreshUi()

func _draw() -> void:
	# Subtle stone grid background texture and crisp gold outer frame.
	draw_rect(Rect2(Vector2.ZERO, size), colBgDark, true)
	var gridStep: float = 48.0
	var gridColor: Color = Color(0.11, 0.14, 0.20, 0.45)
	var xPos: float = 0.0
	while xPos < size.x:
		draw_line(Vector2(xPos, 0.0), Vector2(xPos, size.y), gridColor, 1.0)
		xPos += gridStep
	var yPos: float = 0.0
	while yPos < size.y:
		draw_line(Vector2(0.0, yPos), Vector2(size.x, yPos), gridColor, 1.0)
		yPos += gridStep
	draw_rect(Rect2(Vector2(14.0, 14.0), size - Vector2(28.0, 28.0)), Color(0.42, 0.34, 0.16, 0.55), false, 2.0)

# --- Dependency Resolution ---

func getDefaultSave() -> Node:
	return get_node_or_null("/root/saveManager")

func getCatalog() -> Node:
	var mainLoop: MainLoop = Engine.get_main_loop()
	if mainLoop is SceneTree:
		return (mainLoop as SceneTree).root.get_node_or_null("gameCatalog")
	return get_node_or_null("/root/gameCatalog")

func getAudio() -> Node:
	return get_node_or_null("/root/audioManager")

func getActiveSave(saveOverride: Object = null) -> Object:
	if saveOverride != null:
		return saveOverride
	if activeSaveRef != null:
		return activeSaveRef
	return getDefaultSave()

func bindSaveReference(saveRef: Object) -> void:
	ensureUiBuilt()
	activeSaveRef = saveRef
	refreshUi()

# --- UI Construction ---

func ensureUiBuilt() -> void:
	if uiBuilt:
		return
	uiBuilt = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 52)
	margin.add_theme_constant_override("margin_right", 52)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 44)
	add_child(margin)

	var mainRow: HBoxContainer = HBoxContainer.new()
	mainRow.add_theme_constant_override("separation", 40)
	mainRow.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(mainRow)

	buildLeftMenuColumn(mainRow)
	buildRightPreviewColumn(mainRow)
	buildSettingsModal()

func buildLeftMenuColumn(parentRow: HBoxContainer) -> void:
	var leftCol: VBoxContainer = VBoxContainer.new()
	leftCol.custom_minimum_size = Vector2(450.0, 0.0)
	leftCol.alignment = BoxContainer.ALIGNMENT_CENTER
	leftCol.add_theme_constant_override("separation", 14)
	parentRow.add_child(leftCol)

	# Chapter tag, Title, and Subtitle.
	var chapterTag: Label = makeLabel("CHAPTER I  |  GREENWOOD FRONTIER", 13, colCyan)
	leftCol.add_child(chapterTag)

	var titleLabel: Label = makeLabel("IRONCLAD", 68, colGold)
	titleLabel.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	titleLabel.add_theme_constant_override("shadow_offset_x", 4)
	titleLabel.add_theme_constant_override("shadow_offset_y", 4)
	leftCol.add_child(titleLabel)

	var subtitleLabel: Label = makeLabel("360-Degree Pixel Fortress Survival", 19, Color(0.94, 0.92, 0.86, 1.0))
	leftCol.add_child(subtitleLabel)

	var divider: ColorRect = ColorRect.new()
	divider.custom_minimum_size = Vector2(360.0, 3.0)
	divider.color = colGoldDark
	leftCol.add_child(divider)

	var spacerTop: Control = Control.new()
	spacerTop.custom_minimum_size = Vector2(0.0, 14.0)
	leftCol.add_child(spacerTop)

	# Primary menu buttons.
	var btnStack: VBoxContainer = VBoxContainer.new()
	btnStack.custom_minimum_size = Vector2(340.0, 0.0)
	btnStack.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btnStack.add_theme_constant_override("separation", 14)
	leftCol.add_child(btnStack)

	playButton = makeMenuButton("PLAY", Vector2(340.0, 60.0), Color(0.18, 0.42, 0.24, 0.96), colGold, 22)
	playButton.pressed.connect(Callable(self, "onPlayPressed"))
	btnStack.add_child(playButton)

	settingsButton = makeMenuButton("SETTINGS", Vector2(340.0, 52.0), Color(0.16, 0.20, 0.28, 0.96), colPanelBorder, 18)
	settingsButton.pressed.connect(Callable(self, "onSettingsPressed"))
	btnStack.add_child(settingsButton)

	quitButton = makeMenuButton("QUIT", Vector2(340.0, 48.0), Color(0.32, 0.14, 0.16, 0.95), Color(0.80, 0.40, 0.40, 1.0), 17)
	quitButton.visible = not (OS.has_feature("web") or OS.has_feature("mobile"))
	quitButton.pressed.connect(Callable(self, "onQuitPressed"))
	btnStack.add_child(quitButton)

	var spacerBot: Control = Control.new()
	spacerBot.custom_minimum_size = Vector2(0.0, 12.0)
	leftCol.add_child(spacerBot)

	# Status badge panel summarizing saved fortress progression.
	var statusPanel: PanelContainer = PanelContainer.new()
	statusPanel.custom_minimum_size = Vector2(400.0, 44.0)
	statusPanel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	statusPanel.add_theme_stylebox_override("panel", makePanelStyle(colPanelBg, colPanelBorder, 2, 10))
	leftCol.add_child(statusPanel)

	statusBadgeLabel = makeLabel("TIER 1  |  0 G", 13, colMuted)
	statusBadgeLabel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	statusPanel.add_child(statusBadgeLabel)

func buildRightPreviewColumn(parentRow: HBoxContainer) -> void:
	var rightPanel: PanelContainer = PanelContainer.new()
	rightPanel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rightPanel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rightPanel.custom_minimum_size = Vector2(580.0, 520.0)
	rightPanel.add_theme_stylebox_override("panel", makePanelStyle(colPanelBg, colGoldDark, 3, 16))
	parentRow.add_child(rightPanel)

	var vBox: VBoxContainer = VBoxContainer.new()
	vBox.add_theme_constant_override("separation", 10)
	rightPanel.add_child(vBox)

	previewHeaderLabel = makeLabel("LIVE FORTRESS PREVIEW", 15, colGold)
	previewHeaderLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vBox.add_child(previewHeaderLabel)

	# Framed SubViewport hosting the player's actual evolving fortressCore.tscn.
	var vpContainer: SubViewportContainer = SubViewportContainer.new()
	vpContainer.custom_minimum_size = Vector2(540.0, 430.0)
	vpContainer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vpContainer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vpContainer.stretch = true
	vpContainer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	vBox.add_child(vpContainer)

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(540, 430)
	vp.handle_input_locally = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	vpContainer.add_child(vp)

	var backdrop: ColorRect = ColorRect.new()
	backdrop.position = Vector2(-420.0, -340.0)
	backdrop.size = Vector2(840.0, 680.0)
	backdrop.color = Color(0.12, 0.20, 0.14, 1.0)
	vp.add_child(backdrop)

	var packedFort: PackedScene = load(fortressCoreScenePath)
	if packedFort != null:
		previewFortress = packedFort.instantiate() as fortressCore
		previewFortress.position = Vector2.ZERO
		vp.add_child(previewFortress)

	var cam: Camera2D = Camera2D.new()
	cam.position = Vector2.ZERO
	cam.zoom = Vector2(0.88, 0.88)
	cam.enabled = true
	vp.add_child(cam)

	previewFooterLabel = makeLabel("Timber Outpost  |  4 Pads  |  Walls R:0 S:0", 13, colMuted)
	previewFooterLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vBox.add_child(previewFooterLabel)

func buildSettingsModal() -> void:
	settingsModal = ColorRect.new()
	settingsModal.name = "settingsModal"
	settingsModal.visible = false
	settingsModal.color = Color(0.0, 0.0, 0.0, 0.72)
	settingsModal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(settingsModal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settingsModal.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(540.0, 410.0)
	card.add_theme_stylebox_override("panel", makePanelStyle(colPanelBg, colGold, 3, 24))
	center.add_child(card)

	var vBox: VBoxContainer = VBoxContainer.new()
	vBox.add_theme_constant_override("separation", 16)
	card.add_child(vBox)

	var header: Label = makeLabel("SETTINGS", 26, colGold)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vBox.add_child(header)

	# Master volume slider row.
	var volCol: VBoxContainer = VBoxContainer.new()
	volCol.add_theme_constant_override("separation", 6)
	vBox.add_child(volCol)

	var volTop: HBoxContainer = HBoxContainer.new()
	volCol.add_child(volTop)
	var volTitle: Label = makeLabel("MASTER VOLUME", 14, Color.WHITE)
	volTitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volTop.add_child(volTitle)
	volumePercentLabel = makeLabel("80%", 14, colCyan)
	volTop.add_child(volumePercentLabel)

	volumeSlider = HSlider.new()
	volumeSlider.min_value = 0.0
	volumeSlider.max_value = 100.0
	volumeSlider.step = 1.0
	volumeSlider.custom_minimum_size = Vector2(0.0, 26.0)
	volumeSlider.value_changed.connect(Callable(self, "onVolumeSliderChanged"))
	volCol.add_child(volumeSlider)

	# Default Hero Control mode row.
	var heroRow: HBoxContainer = HBoxContainer.new()
	heroRow.add_theme_constant_override("separation", 12)
	vBox.add_child(heroRow)
	var heroLbl: Label = makeLabel("DEFAULT HERO CONTROL", 14, Color.WHITE)
	heroLbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heroRow.add_child(heroLbl)
	heroControlButton = makeMenuButton("TACTICAL", Vector2(180.0, 42.0), Color(0.16, 0.24, 0.36, 0.96), colCyan, 14)
	heroControlButton.pressed.connect(Callable(self, "onHeroControlToggled"))
	heroRow.add_child(heroControlButton)

	# Sandbox Unlock-All toggle row.
	var sandboxCol: VBoxContainer = VBoxContainer.new()
	sandboxCol.add_theme_constant_override("separation", 4)
	vBox.add_child(sandboxCol)

	var sandboxRow: HBoxContainer = HBoxContainer.new()
	sandboxRow.add_theme_constant_override("separation", 12)
	sandboxCol.add_child(sandboxRow)
	var sandboxLbl: Label = makeLabel("SANDBOX UNLOCK ALL", 14, colPurple)
	sandboxLbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sandboxRow.add_child(sandboxLbl)
	sandboxToggleButton = makeMenuButton("OFF", Vector2(180.0, 42.0), Color(0.22, 0.18, 0.28, 0.96), colPurple, 14)
	sandboxToggleButton.pressed.connect(Callable(self, "onSandboxButtonPressed"))
	sandboxRow.add_child(sandboxToggleButton)

	var sandboxNote: Label = makeLabel("Unlocks all Heroes, Troops, Turrets, Spells & Facilities free for testing.", 12, colMuted)
	sandboxNote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sandboxCol.add_child(sandboxNote)

	# Two-step Reset Save + Close actions.
	var resetRow: HBoxContainer = HBoxContainer.new()
	resetRow.add_theme_constant_override("separation", 12)
	resetRow.alignment = BoxContainer.ALIGNMENT_CENTER
	vBox.add_child(resetRow)

	resetSaveButton = makeMenuButton("RESET SAVE", Vector2(220.0, 44.0), Color(0.38, 0.14, 0.16, 0.96), colCrimson, 14)
	resetSaveButton.pressed.connect(Callable(self, "onResetSavePressed"))
	resetRow.add_child(resetSaveButton)

	var closeBtn: Button = makeMenuButton("CLOSE", Vector2(180.0, 44.0), Color(0.18, 0.22, 0.30, 0.96), colPanelBorder, 15)
	closeBtn.pressed.connect(Callable(self, "onCloseSettingsPressed"))
	resetRow.add_child(closeBtn)

# --- Testable Routing & State API ---

func resolvePlayRoute(saveRef: Object = null) -> Dictionary:
	var targetSave: Object = getActiveSave(saveRef)
	var tutDone: bool = bool(targetSave.get("tutorialCompleted")) if (targetSave != null and "tutorialCompleted" in targetSave) else false
	if not tutDone:
		return {"scenePath": battleScenePath, "levelId": "tutorialLevel"}
	return {"scenePath": fortressHubScenePath, "levelId": ""}

func setSandboxMode(enabled: bool, saveRef: Object = null) -> void:
	var targetSave: Object = getActiveSave(saveRef)
	if targetSave != null and targetSave.has_method("setSandboxUnlockAll"):
		targetSave.setSandboxUnlockAll(enabled)
	refreshUi()

func refreshUi() -> void:
	ensureUiBuilt()
	syncingUi = true
	var saveRef: Object = getActiveSave()
	var route: Dictionary = resolvePlayRoute(saveRef)
	var isReturning: bool = str(route.get("scenePath", "")) == fortressHubScenePath
	if playButton != null:
		playButton.text = "CONTINUE" if isReturning else "PLAY"

	var tierNum: int = int(saveRef.get("fortressTier")) if (saveRef != null and "fortressTier" in saveRef) else 1
	var wallReinf: int = int(saveRef.get("wallReinforceLevel")) if (saveRef != null and "wallReinforceLevel" in saveRef) else 0
	var wallSpikes: int = int(saveRef.get("wallSpikesLevel")) if (saveRef != null and "wallSpikesLevel" in saveRef) else 0
	var goldVal: int = int(saveRef.get("gold")) if (saveRef != null and "gold" in saveRef) else 0
	var sandboxOn: bool = bool(saveRef.get("sandboxUnlockAll")) if (saveRef != null and "sandboxUnlockAll" in saveRef) else false
	var manualOn: bool = bool(saveRef.get("defaultManualHero")) if (saveRef != null and "defaultManualHero" in saveRef) else false
	var volVal: float = float(saveRef.get("masterVolume")) if (saveRef != null and "masterVolume" in saveRef) else 0.8
	var slots: Array = saveRef.get("slottedFacilities") if (saveRef != null and "slottedFacilities" in saveRef) else ["barracksFacility"]
	var pads: Array = saveRef.get("turretPads") if (saveRef != null and "turretPads" in saveRef) else ["archerTower", "cannonTower", "archerTower", "cannonTower"]

	var catalog: Node = getCatalog()
	var tierData: fortressTierTemplate = catalog.getFortressTier(tierNum) if catalog != null else null
	var tierName: String = tierData.displayName if tierData != null else "Timber Outpost"

	if previewFortress != null:
		previewFortress.configureFromState(tierNum, wallReinf, wallSpikes, slots, pads)

	if statusBadgeLabel != null:
		var sandboxTag: String = "  |  SANDBOX: ON" if sandboxOn else ""
		statusBadgeLabel.text = "%s  |  %d G%s" % [tierName.to_upper(), goldVal, sandboxTag]
		statusBadgeLabel.add_theme_color_override("font_color", colPurple if sandboxOn else colGold)

	if previewHeaderLabel != null:
		previewHeaderLabel.text = "TIER %d  |  %s" % [tierNum, tierName.to_upper()]
	if previewFooterLabel != null:
		previewFooterLabel.text = "Pads: %d  |  Facilities: %d  |  Walls R:%d  S:%d" % [pads.size(), slots.size(), wallReinf, wallSpikes]

	if volumeSlider != null:
		volumeSlider.value = round(clampf(volVal, 0.0, 1.0) * 100.0)
	if volumePercentLabel != null:
		volumePercentLabel.text = "%d%%" % int(round(clampf(volVal, 0.0, 1.0) * 100.0))
	if heroControlButton != null:
		heroControlButton.text = "MANUAL" if manualOn else "TACTICAL"
	if sandboxToggleButton != null:
		sandboxToggleButton.text = "ON" if sandboxOn else "OFF"
		sandboxToggleButton.add_theme_stylebox_override("normal", makeButtonStyle(
			Color(0.42, 0.20, 0.56, 0.96) if sandboxOn else Color(0.20, 0.18, 0.26, 0.96),
			colGold if sandboxOn else colPurple,
			2
		))
	if resetSaveButton != null:
		resetSaveButton.text = "CONFIRM RESET" if resetConfirmArmed else "RESET SAVE"
	syncingUi = false

# --- Button & Modal Handlers ---

func onPlayPressed() -> void:
	playClickSfx()
	var route: Dictionary = resolvePlayRoute()
	var levelId: String = str(route.get("levelId", ""))
	if not levelId.is_empty():
		battleSceneController.pendingLevelId = levelId
	var scenePath: String = str(route.get("scenePath", fortressHubScenePath))
	if is_inside_tree():
		get_tree().change_scene_to_file(scenePath)

func onSettingsPressed() -> void:
	playClickSfx()
	resetConfirmArmed = false
	refreshUi()
	if settingsModal != null:
		settingsModal.visible = true

func onCloseSettingsPressed() -> void:
	playClickSfx()
	resetConfirmArmed = false
	if settingsModal != null:
		settingsModal.visible = false
	refreshUi()

func onQuitPressed() -> void:
	playClickSfx()
	if is_inside_tree():
		get_tree().quit()

func onVolumeSliderChanged(val: float) -> void:
	if syncingUi:
		return
	var linear: float = clampf(val / 100.0, 0.0, 1.0)
	if volumePercentLabel != null:
		volumePercentLabel.text = "%d%%" % int(round(linear * 100.0))
	var saveRef: Object = getActiveSave()
	if saveRef != null and "masterVolume" in saveRef:
		saveRef.set("masterVolume", linear)
		if saveRef.has_method("saveToDisk"):
			saveRef.saveToDisk()
	var audio: Node = getAudio()
	if audio != null and audio.has_method("setMasterVolume"):
		audio.setMasterVolume(linear)

func onHeroControlToggled() -> void:
	playClickSfx()
	var saveRef: Object = getActiveSave()
	if saveRef != null and "defaultManualHero" in saveRef:
		var nextManual: bool = not bool(saveRef.get("defaultManualHero"))
		saveRef.set("defaultManualHero", nextManual)
		if saveRef.has_method("saveToDisk"):
			saveRef.saveToDisk()
	refreshUi()

func onSandboxButtonPressed() -> void:
	playClickSfx()
	var saveRef: Object = getActiveSave()
	var curOn: bool = bool(saveRef.get("sandboxUnlockAll")) if (saveRef != null and "sandboxUnlockAll" in saveRef) else false
	setSandboxMode(not curOn, saveRef)

func onResetSavePressed() -> void:
	playClickSfx()
	if not resetConfirmArmed:
		resetConfirmArmed = true
		refreshUi()
		return
	resetConfirmArmed = false
	var saveRef: Object = getActiveSave()
	if saveRef != null and saveRef.has_method("resetSave"):
		saveRef.resetSave(true)
	var audio: Node = getAudio()
	if audio != null and saveRef != null and "masterVolume" in saveRef and audio.has_method("setMasterVolume"):
		audio.setMasterVolume(float(saveRef.get("masterVolume")))
	refreshUi()

func playClickSfx() -> void:
	var audio: Node = getAudio()
	if audio != null and audio.has_method("playClick"):
		audio.playClick()

# --- Runtime Telemetry Hook ---

func getRuntimeTelemetry() -> Dictionary:
	var saveRef: Object = getActiveSave()
	var route: Dictionary = resolvePlayRoute(saveRef)
	return {
		"screen": "mainMenu",
		"playRoute": route,
		"fortressTier": int(saveRef.get("fortressTier")) if (saveRef != null and "fortressTier" in saveRef) else 1,
		"gold": int(saveRef.get("gold")) if (saveRef != null and "gold" in saveRef) else 0,
		"sandboxUnlockAll": bool(saveRef.get("sandboxUnlockAll")) if (saveRef != null and "sandboxUnlockAll" in saveRef) else false,
		"settingsOpen": settingsModal.visible if settingsModal != null else false
	}

# --- UI Style Helpers ---

func makeLabel(textStr: String, fontSize: int, color: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = textStr
	lbl.add_theme_font_size_override("font_size", fontSize)
	lbl.add_theme_color_override("font_color", color)
	return lbl

func makeMenuButton(labelText: String, minSize: Vector2, bgColor: Color, borderColor: Color, fontSize: int) -> Button:
	var btn: Button = Button.new()
	btn.text = labelText
	btn.custom_minimum_size = minSize
	btn.add_theme_font_size_override("font_size", fontSize)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", colGold)
	btn.add_theme_stylebox_override("normal", makeButtonStyle(bgColor, borderColor, 2))
	btn.add_theme_stylebox_override("hover", makeButtonStyle(bgColor.lightened(0.14), colGold, 2))
	btn.add_theme_stylebox_override("pressed", makeButtonStyle(bgColor.darkened(0.18), colGold, 2))
	return btn

func makePanelStyle(bg: Color, border: Color, borderWidth: int, pad: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(borderWidth)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb

func makeButtonStyle(bg: Color, border: Color, borderWidth: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(borderWidth)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb
