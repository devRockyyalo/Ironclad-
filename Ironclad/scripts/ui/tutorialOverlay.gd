class_name tutorialOverlay
extends Control

# Guided 5-step skippable tutorial overlay for Ironclad Build 1.
# Advances through observeTurrets -> deployTroop -> castSpell -> commandOrToggleHero -> pickUpgrade,
# and awards 80 starter Gold once upon completion or skip.

# --- Signals & Constants ---
signal tutorialFinished(skipped: bool)

const starterTutorialGold: int = 80
const observeAutoAdvanceSec: float = 3.5
const stepIds: Array[String] = [
	"observeTurrets",
	"deployTroop",
	"castSpell",
	"commandOrToggleHero",
	"pickUpgrade"
]
const stepPrompts: Dictionary = {
	"observeTurrets": {
		"title": "STEP 1/5: HOLD THE WALL",
		"body": "Watch your Fortress turrets fire at incoming Raiders down the East road."
	},
	"deployTroop": {
		"title": "STEP 2/5: DEPLOY A SQUAD",
		"body": "Drag a Troop card from the bottom hotbar into the cyan Deploy Ring."
	},
	"castSpell": {
		"title": "STEP 3/5: CAST A SPELL",
		"body": "Drag Fire Nova onto enemies or tap Fortress Defense for instant armor."
	},
	"commandOrToggleHero": {
		"title": "STEP 4/5: LEAD YOUR HERO",
		"body": "Drag your Hero card to rally or tap HERO: MANUAL to steer directly."
	},
	"pickUpgrade": {
		"title": "STEP 5/5: CLAIM AN UPGRADE",
		"body": "Collect XP gems to level up, then choose 1 of 3 upgrade cards."
	}
}

# --- Public State ---
var isActive: bool = false
var currentStepIndex: int = 0
var stepTimer: float = 0.0
var useInternalSkipButton: bool = true

# --- Internal References & UI ---
var saveRef: Object = null
var bannerPanel: PanelContainer = null
var titleLabel: Label = null
var bodyLabel: Label = null
var skipButton: Button = null
var uiBuilt: bool = false

# --- Lifecycle & UI Setup ---

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ensureUiBuilt()
	visible = isActive

func ensureUiBuilt() -> void:
	if uiBuilt:
		return
	uiBuilt = true

	# Guided prompt banner sits cleanly below the top HUD bar without blocking the keep.
	bannerPanel = PanelContainer.new()
	bannerPanel.name = "tutorialBanner"
	bannerPanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panelStyle: StyleBoxFlat = StyleBoxFlat.new()
	panelStyle.bg_color = Color(0.09, 0.11, 0.16, 0.90)
	panelStyle.border_color = Color(0.95, 0.78, 0.30, 0.95)
	panelStyle.set_border_width_all(2)
	panelStyle.set_corner_radius_all(6)
	panelStyle.content_margin_left = 14
	panelStyle.content_margin_right = 14
	panelStyle.content_margin_top = 8
	panelStyle.content_margin_bottom = 8
	bannerPanel.add_theme_stylebox_override("panel", panelStyle)
	add_child(bannerPanel)

	var vBox: VBoxContainer = VBoxContainer.new()
	vBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vBox.add_theme_constant_override("separation", 2)
	bannerPanel.add_child(vBox)

	titleLabel = Label.new()
	titleLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	titleLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titleLabel.add_theme_font_size_override("font_size", 14)
	titleLabel.add_theme_color_override("font_color", Color(0.98, 0.84, 0.36, 1.0))
	vBox.add_child(titleLabel)

	bodyLabel = Label.new()
	bodyLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bodyLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bodyLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bodyLabel.add_theme_font_size_override("font_size", 13)
	bodyLabel.add_theme_color_override("font_color", Color(0.94, 0.95, 0.98, 1.0))
	vBox.add_child(bodyLabel)

	# Standalone top-right SKIP TUTORIAL button (hidden when battleHudUi provides one in top bar).
	skipButton = Button.new()
	skipButton.name = "skipTutorialButton"
	skipButton.text = "SKIP TUTORIAL"
	skipButton.visible = useInternalSkipButton
	var btnStyle: StyleBoxFlat = StyleBoxFlat.new()
	btnStyle.bg_color = Color(0.46, 0.17, 0.16, 0.95)
	btnStyle.border_color = Color(0.96, 0.56, 0.42, 1.0)
	btnStyle.set_border_width_all(2)
	btnStyle.set_corner_radius_all(4)
	skipButton.add_theme_stylebox_override("normal", btnStyle)
	skipButton.add_theme_font_size_override("font_size", 12)
	skipButton.pressed.connect(Callable(self, "skipTutorial"))
	add_child(skipButton)

	layoutForViewport(getSafeViewportSize())

func layoutForViewport(vpSize: Vector2) -> void:
	position = Vector2.ZERO
	size = vpSize
	if bannerPanel != null:
		var bannerW: float = minf(560.0, vpSize.x - 40.0)
		bannerPanel.position = Vector2((vpSize.x - bannerW) * 0.5, 68.0)
		bannerPanel.size = Vector2(bannerW, 60.0)
	if skipButton != null:
		skipButton.visible = useInternalSkipButton and isActive
		skipButton.position = Vector2(vpSize.x - 148.0, 12.0)
		skipButton.size = Vector2(134.0, 34.0)

func getSafeViewportSize() -> Vector2:
	if DisplayServer.get_name() != "headless" and is_inside_tree() and get_viewport() != null:
		var sz: Vector2 = get_viewport().get_visible_rect().size
		if sz.x > 1.0 and sz.y > 1.0 and DisplayServer.window_get_size() != Vector2i.ZERO:
			return sz
	return Vector2(1280.0, 720.0)

# --- Tutorial Control API ---

func startTutorial(targetSave: Object = null) -> void:
	ensureUiBuilt()
	if targetSave != null:
		saveRef = targetSave
	elif is_inside_tree():
		saveRef = get_node_or_null("/root/saveManager")
	else:
		saveRef = null

	isActive = true
	currentStepIndex = 0
	stepTimer = 0.0
	visible = true
	refreshStepBanner()
	layoutForViewport(getSafeViewportSize())

func getCurrentStepId() -> String:
	if not isActive or currentStepIndex < 0 or currentStepIndex >= stepIds.size():
		return ""
	return stepIds[currentStepIndex]

func tickTutorial(delta: float) -> void:
	if not isActive or delta <= 0.0:
		return
	if getCurrentStepId() == "observeTurrets":
		stepTimer += delta
		if stepTimer >= observeAutoAdvanceSec:
			notifyAction("observeTurrets")

func notifyAction(actionId: String) -> void:
	if not isActive:
		return
	if actionId != getCurrentStepId():
		return
	stepTimer = 0.0
	if currentStepIndex >= stepIds.size() - 1:
		finishTutorial(false)
	else:
		currentStepIndex += 1
		refreshStepBanner()

func skipTutorial() -> void:
	if not isActive:
		return
	finishTutorial(true)

func finishTutorial(skipped: bool) -> void:
	var alreadyCompleted: bool = false
	if saveRef != null and "tutorialCompleted" in saveRef:
		alreadyCompleted = bool(saveRef.get("tutorialCompleted"))

	if saveRef != null:
		if saveRef.has_method("markTutorialDone"):
			saveRef.markTutorialDone()
		if not alreadyCompleted and saveRef.has_method("addGold"):
			saveRef.addGold(starterTutorialGold)

	isActive = false
	visible = false
	if skipButton != null:
		skipButton.visible = false
	tutorialFinished.emit(skipped)

func refreshStepBanner() -> void:
	var stepId: String = getCurrentStepId()
	var info: Dictionary = stepPrompts.get(stepId, {"title": "", "body": ""})
	if titleLabel != null:
		titleLabel.text = str(info.get("title", ""))
	if bodyLabel != null:
		bodyLabel.text = str(info.get("body", ""))
