class_name battleHudUi
extends CanvasLayer

# Complete landscape mobile Battle HUD (1280x720 base, expands smoothly to 20:9 Android).
# Hosts Top Status Bar, Bottom Hotbar + Hero Action Buttons, Virtual Joystick,
# 5-step Tutorial Overlay, Floating Combat Texts, and Level-Up / Pause / Result Modals.

# --- Signals ---
signal heroModeToggled()
signal speedToggled()
signal pauseRequested()
signal resumeRequested()
signal retryRequested()
signal returnToFortressRequested()
signal heroSkillPressed()
signal heroUltPressed()
signal upgradeCardChosen(card: upgradeCardTemplate)
signal skipTutorialPressed()

# --- Color Palette (Iron & Aged Gold Pixel Theme) ---
const colPanelBg: Color = Color(0.08, 0.10, 0.14, 0.90)
const colPanelBorder: Color = Color(0.46, 0.52, 0.62, 0.92)
const colGold: Color = Color(0.96, 0.80, 0.30, 1.0)
const colCyan: Color = Color(0.32, 0.86, 1.0, 1.0)
const colCrimson: Color = Color(0.90, 0.24, 0.24, 1.0)
const colEmerald: Color = Color(0.30, 0.84, 0.44, 1.0)
const colPurple: Color = Color(0.76, 0.42, 1.0, 1.0)
const colMuted: Color = Color(0.68, 0.72, 0.80, 1.0)

# --- Layout Constants ---
const topBarHeight: float = 62.0
const bottomBarHeight: float = 110.0
const joystickLaneWidth: float = 166.0
const hotbarCardSize: Vector2 = Vector2(100.0, 96.0)
const maxFloatingLabels: int = 16

# --- Exposed Child References ---
var joystick: virtualJoystick = null
var tutorialUi: tutorialOverlay = null
var hotbarCards: Array[Dictionary] = []

# --- Internal UI References ---
var uiBuilt: bool = false
var topBarPanel: PanelContainer = null
var bottomBarPanel: PanelContainer = null
var bossBarPanel: PanelContainer = null

var fortressHpBar: ProgressBar = null
var fortressHpLabel: Label = null
var fortressArmorLabel: Label = null
var levelLabel: Label = null
var xpBar: ProgressBar = null
var stageWaveLabel: Label = null
var bossNameLabel: Label = null
var bossHpBar: ProgressBar = null

var heroModeButton: Button = null
var speedButton: Button = null
var pauseButton: Button = null
var skipTutorialButton: Button = null

var energyBar: ProgressBar = null
var energyLabel: Label = null
var troopCapLabel: Label = null
var hotbarRow: HBoxContainer = null
var skillButton: Button = null
var skillSubLabel: Label = null
var ultButton: Button = null
var ultSubLabel: Label = null

var levelUpModal: ColorRect = null
var upgradeCardsRow: HBoxContainer = null
var pauseModal: ColorRect = null
var resultModal: ColorRect = null
var resultTitleLabel: Label = null
var resultStatsLabel: Label = null

var floatingTextLayer: Control = null
var floatingItems: Array[Dictionary] = []
var cachedLoadoutKey: String = ""
var lastFortressArmorPct: int = 0
var ultReadyStyle: StyleBoxFlat = null
var ultChargingStyle: StyleBoxFlat = null
var lastUltReadyState: int = -1
var levelUpChoiceLocked: bool = false

# --- Lifecycle ---

func _ready() -> void:
	layer = 10
	ensureUiBuilt()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(Callable(self, "onViewportResized")):
		get_viewport().size_changed.connect(Callable(self, "onViewportResized"))
	onViewportResized()

func _process(delta: float) -> void:
	tickFloatingTexts(delta)

func onViewportResized() -> void:
	layoutForViewport(getSafeViewportSize())

func getSafeViewportSize() -> Vector2:
	if DisplayServer.get_name() != "headless" and is_inside_tree() and get_viewport() != null:
		var sz: Vector2 = get_viewport().get_visible_rect().size
		if sz.x > 1.0 and sz.y > 1.0 and DisplayServer.window_get_size() != Vector2i.ZERO:
			return sz
	return Vector2(1280.0, 720.0)

func getCatalog() -> Node:
	var mainLoop: MainLoop = Engine.get_main_loop()
	if mainLoop is SceneTree:
		return (mainLoop as SceneTree).root.get_node_or_null("gameCatalog")
	return get_node_or_null("/root/gameCatalog")

# --- UI Construction ---

func ensureUiBuilt() -> void:
	if uiBuilt:
		return
	uiBuilt = true

	# World-space floating gold/damage popup layer behind HUD bars.
	floatingTextLayer = Control.new()
	floatingTextLayer.name = "floatingTextLayer"
	floatingTextLayer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(floatingTextLayer)

	buildTopBar()
	buildBossBar()
	buildBottomBar()
	buildJoystickAndTutorial()
	buildLevelUpModal()
	buildPauseModal()
	buildResultModal()
	layoutForViewport(getSafeViewportSize())

func buildTopBar() -> void:
	topBarPanel = PanelContainer.new()
	topBarPanel.name = "topBar"
	topBarPanel.add_theme_stylebox_override("panel", makePanelStyle(colPanelBg, colPanelBorder, 2, 0))
	add_child(topBarPanel)

	var hBox: HBoxContainer = HBoxContainer.new()
	hBox.add_theme_constant_override("separation", 10)
	hBox.alignment = BoxContainer.ALIGNMENT_CENTER
	topBarPanel.add_child(hBox)

	# 1. Fortress HP bar + armor badge.
	var hpCol: VBoxContainer = VBoxContainer.new()
	hpCol.custom_minimum_size = Vector2(190.0, 44.0)
	hpCol.add_theme_constant_override("separation", 2)
	hBox.add_child(hpCol)

	var hpHeader: HBoxContainer = HBoxContainer.new()
	hpCol.add_child(hpHeader)

	fortressHpLabel = makeLabel("HP 500/500", 12, Color.WHITE)
	fortressHpLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hpHeader.add_child(fortressHpLabel)

	fortressArmorLabel = makeLabel("ARM 0%", 11, colCyan)
	hpHeader.add_child(fortressArmorLabel)

	fortressHpBar = makeProgressBar(Color(0.20, 0.72, 0.34, 1.0), Color(0.16, 0.12, 0.12, 1.0), 14.0)
	hpCol.add_child(fortressHpBar)

	# 2. Level & XP bar.
	var xpCol: VBoxContainer = VBoxContainer.new()
	xpCol.custom_minimum_size = Vector2(124.0, 44.0)
	xpCol.add_theme_constant_override("separation", 2)
	hBox.add_child(xpCol)

	levelLabel = makeLabel("LV 1", 12, colGold)
	xpCol.add_child(levelLabel)

	xpBar = makeProgressBar(colCyan, Color(0.12, 0.14, 0.20, 1.0), 14.0)
	xpCol.add_child(xpBar)

	# 3. Center Chapter / Level / Wave label.
	stageWaveLabel = makeLabel("CH1  |  Meadow Outskirts  |  W1/4", 13, Color(0.98, 0.96, 0.90, 1.0))
	stageWaveLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stageWaveLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stageWaveLabel.clip_text = true
	hBox.add_child(stageWaveLabel)

	# 4. Right action buttons (Hero mode, Speed, Pause, Skip Tutorial).
	var btnRow: HBoxContainer = HBoxContainer.new()
	btnRow.add_theme_constant_override("separation", 6)
	hBox.add_child(btnRow)

	heroModeButton = makeActionButton("HERO: TACTICAL", Vector2(128.0, 36.0), Color(0.18, 0.26, 0.38, 0.95), colCyan, 11)
	heroModeButton.pressed.connect(func(): heroModeToggled.emit())
	btnRow.add_child(heroModeButton)

	speedButton = makeActionButton("1x", Vector2(46.0, 36.0), Color(0.22, 0.24, 0.30, 0.95), colGold, 12)
	speedButton.pressed.connect(func(): speedToggled.emit())
	btnRow.add_child(speedButton)

	pauseButton = makeActionButton("PAUSE", Vector2(68.0, 36.0), Color(0.24, 0.22, 0.24, 0.95), colPanelBorder, 11)
	pauseButton.pressed.connect(func(): pauseRequested.emit())
	btnRow.add_child(pauseButton)

	skipTutorialButton = makeActionButton("SKIP TUTORIAL", Vector2(122.0, 36.0), Color(0.46, 0.17, 0.16, 0.96), Color(0.96, 0.56, 0.42, 1.0), 11)
	skipTutorialButton.visible = false
	skipTutorialButton.pressed.connect(func(): skipTutorialPressed.emit())
	btnRow.add_child(skipTutorialButton)

func buildBossBar() -> void:
	bossBarPanel = PanelContainer.new()
	bossBarPanel.name = "bossBarPanel"
	bossBarPanel.visible = false
	bossBarPanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bossBarPanel.add_theme_stylebox_override("panel", makePanelStyle(Color(0.16, 0.06, 0.08, 0.92), colCrimson, 2, 4))
	add_child(bossBarPanel)

	var vBox: VBoxContainer = VBoxContainer.new()
	vBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vBox.add_theme_constant_override("separation", 2)
	bossBarPanel.add_child(vBox)

	bossNameLabel = makeLabel("IRON RAM", 11, Color(1.0, 0.72, 0.68, 1.0))
	bossNameLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vBox.add_child(bossNameLabel)

	bossHpBar = makeProgressBar(colCrimson, Color(0.18, 0.08, 0.08, 1.0), 12.0)
	vBox.add_child(bossHpBar)

func buildBottomBar() -> void:
	bottomBarPanel = PanelContainer.new()
	bottomBarPanel.name = "bottomBar"
	bottomBarPanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottomBarPanel.add_theme_stylebox_override("panel", makePanelStyle(colPanelBg, colPanelBorder, 2, 6))
	add_child(bottomBarPanel)

	var hBox: HBoxContainer = HBoxContainer.new()
	hBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hBox.add_theme_constant_override("separation", 10)
	hBox.alignment = BoxContainer.ALIGNMENT_CENTER
	bottomBarPanel.add_child(hBox)

	# 1. Energy gauge + Troop cap counter.
	var ecoCol: VBoxContainer = VBoxContainer.new()
	ecoCol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ecoCol.custom_minimum_size = Vector2(142.0, 88.0)
	ecoCol.alignment = BoxContainer.ALIGNMENT_CENTER
	ecoCol.add_theme_constant_override("separation", 6)
	hBox.add_child(ecoCol)

	energyLabel = makeLabel("ENERGY 65/100", 12, colCyan)
	ecoCol.add_child(energyLabel)

	energyBar = makeProgressBar(Color(0.24, 0.72, 1.0, 1.0), Color(0.10, 0.14, 0.22, 1.0), 16.0)
	ecoCol.add_child(energyBar)

	troopCapLabel = makeLabel("Troops: 0/16", 12, colGold)
	ecoCol.add_child(troopCapLabel)

	# 2. Hotbar card strip (1 Hero + 3 Troops + 2 Spells).
	hotbarRow = HBoxContainer.new()
	hotbarRow.name = "hotbarRow"
	hotbarRow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hotbarRow.add_theme_constant_override("separation", 8)
	hotbarRow.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbarRow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hBox.add_child(hotbarRow)

	# 3. Circular Hero SKILL & ULT action buttons.
	var heroBtnRow: HBoxContainer = HBoxContainer.new()
	heroBtnRow.add_theme_constant_override("separation", 8)
	heroBtnRow.alignment = BoxContainer.ALIGNMENT_CENTER
	hBox.add_child(heroBtnRow)

	var skillWrap: VBoxContainer = VBoxContainer.new()
	skillWrap.alignment = BoxContainer.ALIGNMENT_CENTER
	skillWrap.add_theme_constant_override("separation", 2)
	heroBtnRow.add_child(skillWrap)

	skillButton = makeCircleButton("SKILL", 76.0, Color(0.16, 0.30, 0.42, 0.96), colCyan, 12)
	skillButton.pressed.connect(func(): heroSkillPressed.emit())
	skillWrap.add_child(skillButton)

	skillSubLabel = makeLabel("READY", 10, colCyan)
	skillSubLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skillWrap.add_child(skillSubLabel)

	var ultWrap: VBoxContainer = VBoxContainer.new()
	ultWrap.alignment = BoxContainer.ALIGNMENT_CENTER
	ultWrap.add_theme_constant_override("separation", 2)
	heroBtnRow.add_child(ultWrap)

	ultReadyStyle = makeCircleStyle(Color(0.42, 0.28, 0.08, 0.98), Color(1.0, 0.94, 0.45, 1.0), 40.0)
	ultChargingStyle = makeCircleStyle(Color(0.24, 0.20, 0.16, 0.94), Color(0.55, 0.48, 0.30, 0.85), 40.0)
	lastUltReadyState = -1

	ultButton = makeCircleButton("ULT", 80.0, Color(0.36, 0.24, 0.12, 0.96), colGold, 13)
	ultButton.pressed.connect(func(): heroUltPressed.emit())
	ultWrap.add_child(ultButton)

	ultSubLabel = makeLabel("0%", 10, colGold)
	ultSubLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ultWrap.add_child(ultSubLabel)

func buildJoystickAndTutorial() -> void:
	joystick = virtualJoystick.new()
	joystick.name = "virtualJoystick"
	joystick.visible = false
	add_child(joystick)

	tutorialUi = tutorialOverlay.new()
	tutorialUi.name = "tutorialOverlay"
	tutorialUi.useInternalSkipButton = false
	tutorialUi.visible = false
	add_child(tutorialUi)

# --- Hotbar Card Builder (Non-Overlapping Tag/Cost Header) ---

func rebuildHotbarCards(heroId: String, troopIds: Array, spellIds: Array) -> void:
	for child in hotbarRow.get_children():
		hotbarRow.remove_child(child)
		child.queue_free()
	hotbarCards.clear()

	var catalog: Node = getCatalog()
	# Slot 0: Hero Rally Card.
	var heroTpl: heroTemplate = catalog.getHero(heroId) if catalog != null else null
	addHotbarCard("hero", heroId, "HERO", "RALLY", heroTpl.displayName if heroTpl != null else "Hero", heroTpl.iconPath if heroTpl != null else "", colGold)

	# Slots 1-3: Troop Cards.
	for rawTroopId in troopIds:
		var tId: String = str(rawTroopId)
		var tTpl: troopTemplate = catalog.getTroop(tId) if catalog != null else null
		var costText: String = "%d" % (tTpl.energyCost if tTpl != null else 0)
		addHotbarCard("troop", tId, "TROOP", costText, tTpl.displayName if tTpl != null else tId, tTpl.iconPath if tTpl != null else "", colEmerald)

	# Slots 4-5: Spell Cards.
	for rawSpellId in spellIds:
		var sId: String = str(rawSpellId)
		var sTpl: spellTemplate = catalog.getSpell(sId) if catalog != null else null
		var tagText: String = "BUFF" if (sTpl != null and sTpl.targetMode == "instantGlobal") else "SPELL"
		addHotbarCard("spell", sId, tagText, "RDY", sTpl.displayName if sTpl != null else sId, sTpl.iconPath if sTpl != null else "", colCyan)

func addHotbarCard(kind: String, itemId: String, tagText: String, badgeText: String, titleText: String, iconPath: String, accentCol: Color) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "card_%s_%s" % [kind, itemId]
	panel.custom_minimum_size = hotbarCardSize
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", makePanelStyle(Color(0.12, 0.14, 0.20, 0.96), accentCol, 2, 5))
	hotbarRow.add_child(panel)

	var vBox: VBoxContainer = VBoxContainer.new()
	vBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vBox.add_theme_constant_override("separation", 1)
	panel.add_child(vBox)

	# Dedicated top HBoxContainer guarantees tag left-aligned and cost/CD right-aligned with zero overlap.
	var headerRow: HBoxContainer = HBoxContainer.new()
	headerRow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	headerRow.add_theme_constant_override("separation", 4)
	vBox.add_child(headerRow)

	var tagLabel: Label = makeLabel(tagText, 9, accentCol)
	tagLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tagLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	headerRow.add_child(tagLabel)

	var badgeLabel: Label = makeLabel(badgeText, 10, Color.WHITE)
	badgeLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	headerRow.add_child(badgeLabel)

	# Center crisp pixel icon (nearest-neighbor).
	var iconRect: TextureRect = TextureRect.new()
	iconRect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	iconRect.custom_minimum_size = Vector2(56.0, 52.0)
	iconRect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	iconRect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	iconRect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	iconRect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	iconRect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	iconRect.texture = spriteSheetHelper.loadSpriteTexture(iconPath)
	vBox.add_child(iconRect)

	# Compact bottom item name.
	var nameLabel: Label = makeLabel(titleText, 9, Color(0.90, 0.92, 0.96, 1.0))
	nameLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nameLabel.clip_text = true
	vBox.add_child(nameLabel)

	# Dim / Cooldown overlay spanning the card surface.
	var cdOverlay: ColorRect = ColorRect.new()
	cdOverlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cdOverlay.color = Color(0.03, 0.04, 0.08, 0.68)
	cdOverlay.visible = false
	panel.add_child(cdOverlay)

	var cdLabel: Label = makeLabel("", 14, colGold)
	cdLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cdLabel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cdLabel.set_anchors_preset(Control.PRESET_FULL_RECT)
	cdOverlay.add_child(cdLabel)

	hotbarCards.append({
		"kind": kind,
		"itemId": itemId,
		"root": panel,
		"tagLabel": tagLabel,
		"badgeLabel": badgeLabel,
		"cdOverlay": cdOverlay,
		"cdLabel": cdLabel,
		"accentCol": accentCol
	})

func getHotbarCardAtScreenPos(screenPos: Vector2) -> Dictionary:
	for card in hotbarCards:
		var rawPanel: Variant = card.get("root", null)
		if rawPanel != null and is_instance_valid(rawPanel) and rawPanel is Control:
			var panel: Control = rawPanel as Control
			if panel.visible and panel.get_global_rect().has_point(screenPos):
				return card
	return {}

# --- Modals (Level-Up, Pause, Victory / Defeat) ---

func buildLevelUpModal() -> void:
	levelUpModal = makeModalBackdrop("levelUpModal")
	add_child(levelUpModal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	levelUpModal.add_child(center)

	var box: PanelContainer = PanelContainer.new()
	box.add_theme_stylebox_override("panel", makePanelStyle(Color(0.08, 0.09, 0.14, 0.96), colGold, 3, 8))
	center.add_child(box)

	var vBox: VBoxContainer = VBoxContainer.new()
	vBox.add_theme_constant_override("separation", 14)
	box.add_child(vBox)

	var title: Label = makeLabel("LEVEL UP! CHOOSE AN UPGRADE", 20, colGold)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vBox.add_child(title)

	upgradeCardsRow = HBoxContainer.new()
	upgradeCardsRow.add_theme_constant_override("separation", 16)
	upgradeCardsRow.alignment = BoxContainer.ALIGNMENT_CENTER
	vBox.add_child(upgradeCardsRow)

func showLevelUpModal(choices: Array) -> void:
	levelUpChoiceLocked = false
	for child in upgradeCardsRow.get_children():
		upgradeCardsRow.remove_child(child)
		child.queue_free()

	for rawCard in choices:
		var card: upgradeCardTemplate = rawCard as upgradeCardTemplate
		if card == null:
			continue
		var isCombo: bool = card.isCombo
		var bgCol: Color = Color(0.20, 0.10, 0.30, 0.96) if isCombo else Color(0.18, 0.15, 0.09, 0.96)
		var borderCol: Color = colPurple if isCombo else colGold

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(228.0, 224.0)
		btn.add_theme_stylebox_override("normal", makePanelStyle(bgCol, borderCol, 3, 6))
		btn.add_theme_stylebox_override("hover", makePanelStyle(bgCol.lightened(0.10), borderCol.lightened(0.15), 3, 6))
		btn.add_theme_stylebox_override("pressed", makePanelStyle(bgCol.darkened(0.08), borderCol, 3, 6))
		btn.pressed.connect(func():
			if levelUpChoiceLocked:
				return
			levelUpChoiceLocked = true
			upgradeCardChosen.emit(card)
		)
		upgradeCardsRow.add_child(btn)

		var inner: VBoxContainer = VBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.set_anchors_preset(Control.PRESET_FULL_RECT)
		inner.offset_left = 12
		inner.offset_right = -12
		inner.offset_top = 14
		inner.offset_bottom = -14
		inner.add_theme_constant_override("separation", 10)
		btn.add_child(inner)

		var badge: Label = makeLabel("COMBO SYNERGY" if isCombo else card.category.to_upper(), 11, borderCol)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		inner.add_child(badge)

		var nameLbl: Label = makeLabel(card.title, 16, Color.WHITE)
		nameLbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nameLbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(nameLbl)

		var descLbl: Label = makeLabel(card.description, 13, Color(0.88, 0.90, 0.95, 1.0))
		descLbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		descLbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		descLbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		inner.add_child(descLbl)

	levelUpModal.visible = true

func hideLevelUpModal() -> void:
	if levelUpModal != null:
		levelUpModal.visible = false

func buildPauseModal() -> void:
	pauseModal = makeModalBackdrop("pauseModal")
	add_child(pauseModal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	pauseModal.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(300.0, 220.0)
	panel.add_theme_stylebox_override("panel", makePanelStyle(colPanelBg, colGold, 3, 8))
	center.add_child(panel)

	var vBox: VBoxContainer = VBoxContainer.new()
	vBox.alignment = BoxContainer.ALIGNMENT_CENTER
	vBox.add_theme_constant_override("separation", 12)
	panel.add_child(vBox)

	var title: Label = makeLabel("PAUSED", 22, colGold)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vBox.add_child(title)

	var resumeBtn: Button = makeActionButton("RESUME", Vector2(210.0, 42.0), Color(0.16, 0.42, 0.24, 0.96), colEmerald, 14)
	resumeBtn.pressed.connect(func(): resumeRequested.emit())
	vBox.add_child(resumeBtn)

	var retryBtn: Button = makeActionButton("RETRY", Vector2(210.0, 40.0), Color(0.24, 0.28, 0.40, 0.96), colCyan, 13)
	retryBtn.pressed.connect(func(): retryRequested.emit())
	vBox.add_child(retryBtn)

	var fortBtn: Button = makeActionButton("FORTRESS", Vector2(210.0, 40.0), Color(0.38, 0.20, 0.16, 0.96), Color(0.94, 0.56, 0.40, 1.0), 13)
	fortBtn.pressed.connect(func(): returnToFortressRequested.emit())
	vBox.add_child(fortBtn)

func buildResultModal() -> void:
	resultModal = makeModalBackdrop("resultModal")
	add_child(resultModal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	resultModal.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(380.0, 290.0)
	panel.add_theme_stylebox_override("panel", makePanelStyle(colPanelBg, colGold, 3, 8))
	center.add_child(panel)

	var vBox: VBoxContainer = VBoxContainer.new()
	vBox.alignment = BoxContainer.ALIGNMENT_CENTER
	vBox.add_theme_constant_override("separation", 12)
	panel.add_child(vBox)

	resultTitleLabel = makeLabel("VICTORY!", 26, colGold)
	resultTitleLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vBox.add_child(resultTitleLabel)

	resultStatsLabel = makeLabel("", 13, Color(0.92, 0.94, 0.98, 1.0))
	resultStatsLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vBox.add_child(resultStatsLabel)

	var btnRow: HBoxContainer = HBoxContainer.new()
	btnRow.alignment = BoxContainer.ALIGNMENT_CENTER
	btnRow.add_theme_constant_override("separation", 12)
	vBox.add_child(btnRow)

	var retryBtn: Button = makeActionButton("RETRY", Vector2(140.0, 42.0), Color(0.24, 0.28, 0.40, 0.96), colCyan, 13)
	retryBtn.pressed.connect(func(): retryRequested.emit())
	btnRow.add_child(retryBtn)

	var hubBtn: Button = makeActionButton("RETURN TO FORTRESS", Vector2(190.0, 42.0), Color(0.22, 0.40, 0.24, 0.96), colGold, 13)
	hubBtn.pressed.connect(func(): returnToFortressRequested.emit())
	btnRow.add_child(hubBtn)

func showResultModal(result: Dictionary) -> void:
	var won: bool = bool(result.get("won", false))
	resultTitleLabel.text = "VICTORY!" if won else "DEFEAT"
	resultTitleLabel.add_theme_color_override("font_color", colGold if won else colCrimson)
	resultStatsLabel.text = "Waves: %d / %d   |   Kills: %d   |   Level: %d\nKill Gold: +%d   |   Bonus: +%d\nTotal Gold Earned: +%d" % [
		int(result.get("wavesCleared", 0)),
		int(result.get("totalWaves", 0)),
		int(result.get("kills", 0)),
		int(result.get("level", 1)),
		int(result.get("killGold", 0)),
		int(result.get("completionGold", 0)),
		int(result.get("totalGoldEarned", 0))
	]
	resultModal.visible = true

func hideAllModals() -> void:
	if levelUpModal != null:
		levelUpModal.visible = false
	if pauseModal != null:
		pauseModal.visible = false
	if resultModal != null:
		resultModal.visible = false

func isAnyModalVisible() -> bool:
	return (levelUpModal != null and levelUpModal.visible) or (pauseModal != null and pauseModal.visible) or (resultModal != null and resultModal.visible)

func setPauseModalVisible(show: bool) -> void:
	if pauseModal != null:
		pauseModal.visible = show

# --- HUD Snapshot Binding ---

func updateFromSnapshot(snap: Dictionary, armorRatio: float = 0.0) -> void:
	ensureUiBuilt()

	var fortHp: int = int(ceil(float(snap.get("fortressHp", 0.0))))
	var fortMaxHp: int = maxi(1, int(ceil(float(snap.get("fortressMaxHp", 1.0)))))
	fortressHpBar.max_value = float(fortMaxHp)
	fortressHpBar.value = clampf(float(snap.get("fortressHp", 0.0)), 0.0, float(fortMaxHp))
	fortressHpLabel.text = "HP %d/%d" % [fortHp, fortMaxHp]
	lastFortressArmorPct = int(round(clampf(armorRatio, 0.0, healthComponent.maxArmorCap) * 100.0))
	fortressArmorLabel.text = "ARM %d%%" % lastFortressArmorPct

	levelLabel.text = "LV %d" % int(snap.get("level", 1))
	xpBar.max_value = 1.0
	xpBar.value = clampf(float(snap.get("xpRatio", 0.0)), 0.0, 1.0)

	var lvlId: String = str(snap.get("levelId", ""))
	var chapterTag: String = "TUTORIAL" if lvlId == "tutorialLevel" else "CH1"
	var lvlName: String = str(snap.get("levelName", "Ironclad"))
	var wNum: int = int(snap.get("waveNumber", 1))
	var wTot: int = int(snap.get("totalWaves", 1))
	stageWaveLabel.text = "%s  |  %s  |  W%d/%d" % [chapterTag, lvlName, wNum, wTot]

	var hasBoss: bool = bool(snap.get("hasActiveBoss", false))
	bossBarPanel.visible = hasBoss
	if hasBoss:
		bossNameLabel.text = str(snap.get("bossName", "BOSS")).to_upper()
		bossHpBar.max_value = 1.0
		bossHpBar.value = clampf(float(snap.get("bossHpRatio", 0.0)), 0.0, 1.0)

	var manualMode: bool = bool(snap.get("heroManualMode", false))
	heroModeButton.text = "HERO: MANUAL" if manualMode else "HERO: TACTICAL"
	joystick.visible = manualMode and str(snap.get("battleState", "")) == "playing"

	var speedVal: float = float(snap.get("speedScale", 1.0))
	speedButton.text = "2x" if speedVal >= 1.5 else "1x"

	skipTutorialButton.visible = tutorialUi != null and tutorialUi.isActive

	var curEnergy: float = float(snap.get("energy", 0.0))
	var maxEn: float = maxf(1.0, float(snap.get("maxEnergy", 100.0)))
	energyBar.max_value = maxEn
	energyBar.value = clampf(curEnergy, 0.0, maxEn)
	energyLabel.text = "ENERGY %d/%d" % [int(floor(curEnergy)), int(round(maxEn))]

	var aliveTroops: int = int(snap.get("aliveTroops", 0))
	var maxTroops: int = int(snap.get("maxTroops", 16))
	troopCapLabel.text = "Troops: %d/%d" % [aliveTroops, maxTroops]

	# Rebuild hotbar only if equipped hero/troops/spells changed.
	var heroId: String = str(snap.get("heroId", "knightHero"))
	var troopsArr: Array = snap.get("equippedTroops", [])
	var spellsArr: Array = snap.get("equippedSpells", [])
	var loadoutKey: String = "%s|%s|%s" % [heroId, str(troopsArr), str(spellsArr)]
	if loadoutKey != cachedLoadoutKey or hotbarCards.is_empty():
		cachedLoadoutKey = loadoutKey
		rebuildHotbarCards(heroId, troopsArr, spellsArr)

	updateCardStates(snap, curEnergy, aliveTroops, maxTroops)
	updateHeroActionButtons(snap)

func updateCardStates(snap: Dictionary, curEnergy: float, aliveTroops: int, maxTroops: int) -> void:
	var catalog: Node = getCatalog()
	var spellCds: Dictionary = snap.get("spellCooldowns", {})
	var heroAlive: bool = bool(snap.get("heroAlive", true))
	var heroRespawn: float = float(snap.get("heroRespawnTimer", 0.0))

	for card in hotbarCards:
		var rawRoot: Variant = card.get("root", null)
		if rawRoot == null or not is_instance_valid(rawRoot):
			continue
		var kind: String = str(card["kind"])
		var itemId: String = str(card["itemId"])
		var badgeLbl: Label = card["badgeLabel"]
		var cdOverlay: ColorRect = card["cdOverlay"]
		var cdLbl: Label = card["cdLabel"]

		if kind == "hero":
			if heroAlive:
				badgeLbl.text = "RALLY"
				cdOverlay.visible = false
			else:
				badgeLbl.text = "%.0fs" % ceilf(heroRespawn)
				cdOverlay.visible = true
				cdLbl.text = "%.1fs" % heroRespawn
		elif kind == "troop":
			var tTpl: troopTemplate = catalog.getTroop(itemId) if catalog != null else null
			var cost: int = tTpl.energyCost if tTpl != null else 0
			badgeLbl.text = "%d" % cost
			var capFull: bool = aliveTroops >= maxTroops
			var tooExpensive: bool = curEnergy < float(cost)
			cdOverlay.visible = capFull or tooExpensive
			cdLbl.text = "FULL" if capFull else ("%d EN" % cost)
		elif kind == "spell":
			var remCd: float = float(spellCds.get(itemId, 0.0))
			if remCd > 0.05:
				badgeLbl.text = "%.1fs" % remCd
				cdOverlay.visible = true
				cdLbl.text = "%.1fs" % remCd
			else:
				badgeLbl.text = "RDY"
				cdOverlay.visible = false

func updateHeroActionButtons(snap: Dictionary) -> void:
	var heroAlive: bool = bool(snap.get("heroAlive", true))
	var skillCd: float = float(snap.get("heroSkillCooldown", 0.0))
	var ultRatio: float = float(snap.get("heroUltRatio", 0.0))
	var ultReady: bool = bool(snap.get("heroUltReady", false))

	skillButton.disabled = not heroAlive or skillCd > 0.05
	skillSubLabel.text = "DOWN" if not heroAlive else ("%.1fs" % skillCd if skillCd > 0.05 else "READY")

	ultButton.disabled = not heroAlive or not ultReady
	ultSubLabel.text = "READY!" if ultReady else ("%d%%" % int(floor(ultRatio * 100.0)))
	var nextReadyState: int = 1 if ultReady else 0
	if nextReadyState != lastUltReadyState:
		lastUltReadyState = nextReadyState
		var targetStyle: StyleBoxFlat = ultReadyStyle if ultReady else ultChargingStyle
		if targetStyle != null:
			ultButton.add_theme_stylebox_override("normal", targetStyle)

# --- Floating Combat / Gold Labels ---

func clearFloatingTexts() -> void:
	for item in floatingItems:
		var rawLbl: Variant = item.get("label", null)
		if rawLbl != null and is_instance_valid(rawLbl) and rawLbl is Label:
			(rawLbl as Label).queue_free()
	floatingItems.clear()

func spawnFloatingText(screenPos: Vector2, text: String, color: Color) -> void:
	if floatingTextLayer == null:
		return
	if floatingItems.size() >= maxFloatingLabels:
		var oldest: Dictionary = floatingItems.pop_front()
		var rawOld: Variant = oldest.get("label", null)
		if rawOld != null and is_instance_valid(rawOld) and rawOld is Label:
			(rawOld as Label).queue_free()

	var lbl: Label = makeLabel(text, 12, color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.position = screenPos
	floatingTextLayer.add_child(lbl)
	floatingItems.append({"label": lbl, "age": 0.0, "duration": 0.85})

func tickFloatingTexts(delta: float) -> void:
	var surviving: Array[Dictionary] = []
	for item in floatingItems:
		var rawLbl: Variant = item.get("label", null)
		if rawLbl == null or not is_instance_valid(rawLbl) or not (rawLbl is Label):
			continue
		var lbl: Label = rawLbl as Label
		var age: float = float(item["age"]) + delta
		var dur: float = float(item["duration"])
		if age >= dur:
			lbl.queue_free()
			continue
		lbl.position.y -= 28.0 * delta
		lbl.modulate.a = 1.0 - (age / dur)
		item["age"] = age
		surviving.append(item)
	floatingItems = surviving

# --- Deterministic Viewport Layout (1280x720 + 20:9 Android Expand) ---

func layoutForViewport(vpSize: Vector2) -> void:
	if floatingTextLayer != null:
		floatingTextLayer.position = Vector2.ZERO
		floatingTextLayer.size = vpSize
	if topBarPanel != null:
		topBarPanel.position = Vector2.ZERO
		topBarPanel.size = Vector2(vpSize.x, topBarHeight)
	if bossBarPanel != null:
		var bossW: float = minf(360.0, vpSize.x - 160.0)
		bossBarPanel.position = Vector2((vpSize.x - bossW) * 0.5, topBarHeight + 6.0)
		bossBarPanel.size = Vector2(bossW, 38.0)
	if bottomBarPanel != null:
		var bottomW: float = maxf(640.0, vpSize.x - joystickLaneWidth - 12.0)
		bottomBarPanel.position = Vector2(joystickLaneWidth, vpSize.y - bottomBarHeight)
		bottomBarPanel.size = Vector2(bottomW, bottomBarHeight)
	if joystick != null:
		joystick.size = Vector2(128.0, 128.0)
		joystick.position = Vector2(24.0, vpSize.y - 158.0)
	if tutorialUi != null:
		tutorialUi.layoutForViewport(vpSize)
	for modal in [levelUpModal, pauseModal, resultModal]:
		if modal != null:
			modal.position = Vector2.ZERO
			modal.size = vpSize

# --- Compact UI Style Helpers ---

func makePanelStyle(bg: Color, border: Color, borderW: int = 2, radius: int = 4) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(borderW)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box

func makeCircleStyle(bg: Color, border: Color, diam: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(3)
	box.set_corner_radius_all(int(round(diam * 0.5)))
	return box

func makeLabel(textStr: String, fontSize: int, color: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = textStr
	lbl.add_theme_font_size_override("font_size", fontSize)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.90))
	lbl.add_theme_constant_override("outline_size", 2)
	return lbl

func makeProgressBar(fillCol: Color, bgCol: Color, height: float) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, height)
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = bgCol
	bg.set_corner_radius_all(3)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = fillCol
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

func makeActionButton(textStr: String, minSize: Vector2, bgCol: Color, borderCol: Color, fontSize: int) -> Button:
	var btn: Button = Button.new()
	btn.text = textStr
	btn.custom_minimum_size = minSize
	btn.add_theme_font_size_override("font_size", fontSize)
	btn.add_theme_stylebox_override("normal", makePanelStyle(bgCol, borderCol, 2, 4))
	btn.add_theme_stylebox_override("hover", makePanelStyle(bgCol.lightened(0.12), borderCol.lightened(0.12), 2, 4))
	btn.add_theme_stylebox_override("pressed", makePanelStyle(bgCol.darkened(0.10), borderCol, 2, 4))
	return btn

func makeCircleButton(textStr: String, diam: float, bgCol: Color, borderCol: Color, fontSize: int) -> Button:
	var btn: Button = Button.new()
	btn.text = textStr
	btn.custom_minimum_size = Vector2(diam, diam)
	btn.add_theme_font_size_override("font_size", fontSize)
	btn.add_theme_stylebox_override("normal", makeCircleStyle(bgCol, borderCol, diam))
	btn.add_theme_stylebox_override("hover", makeCircleStyle(bgCol.lightened(0.12), borderCol.lightened(0.12), diam))
	btn.add_theme_stylebox_override("pressed", makeCircleStyle(bgCol.darkened(0.10), borderCol, diam))
	btn.add_theme_stylebox_override("disabled", makeCircleStyle(Color(0.14, 0.16, 0.20, 0.85), Color(0.36, 0.40, 0.46, 0.75), diam))
	return btn

func makeModalBackdrop(nodeName: String) -> ColorRect:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = nodeName
	backdrop.color = Color(0.02, 0.03, 0.06, 0.65)
	backdrop.visible = false
	return backdrop
