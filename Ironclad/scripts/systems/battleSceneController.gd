class_name battleSceneController
extends Node2D

# Scene entrypoint gluing battleManager, static Camera2D, multi-touch dragController,
# virtualJoystick, battleHudUi, and 5-step skippable tutorialOverlay together.

# --- Shared Launch Parameter (used by Main Menu & Fortress Hub in Task 10) ---
static var pendingLevelId: String = "level1_1"

# --- Constants ---
const fortressHubScenePath: String = "res://scenes/ui/fortressHub.tscn"
const bootFallbackScenePath: String = "res://scenes/bootCheck.tscn"
const heroDirectDragRadiusWorld: float = 42.0
const mousePointerIndex: int = -2

# --- Child Node References ---
var battle: battleManager = null
var camera: Camera2D = null
var dragCtrl: dragController = null
var hud: battleHudUi = null

# --- Runtime State ---
var activeLevelId: String = "level1_1"
var activeSaveRef: Object = null
var signalsBound: bool = false
var autoStartOnReady: bool = true
var lastRequestedScenePath: String = ""

# --- Lifecycle ---

func _ready() -> void:
	resolveChildNodes()
	bindSignalsOnce()
	# Disable battleManager's standalone _process so this controller drives ticks with joystick input.
	if battle != null:
		battle.set_process(false)
	if camera != null:
		camera.position = Vector2(800.0, 450.0)
		camera.zoom = Vector2(0.8, 0.8)
		camera.make_current()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(Callable(self, "syncCancelZone")):
		get_viewport().size_changed.connect(Callable(self, "syncCancelZone"))
	syncCancelZone()

	if autoStartOnReady:
		startCurrentLevel(pendingLevelId)

func _process(delta: float) -> void:
	if battle == null or hud == null:
		return
	var moveVec: Vector2 = hud.joystick.getMoveVector() if hud.joystick != null else Vector2.ZERO
	if battle.battleState == "playing":
		battle.tickBattle(delta, moveVec)
		if hud.tutorialUi != null and hud.tutorialUi.isActive:
			hud.tutorialUi.tickTutorial(delta * battle.speedScale)
			hud.skipTutorialButton.visible = hud.tutorialUi.isActive

func _input(event: InputEvent) -> void:
	if handleInputEvent(event) and is_inside_tree() and get_viewport() != null:
		get_viewport().set_input_as_handled()

# --- Node Resolution & Signal Wiring ---

func resolveChildNodes() -> void:
	battle = get_node_or_null("battleWorld") as battleManager
	camera = get_node_or_null("battleCamera") as Camera2D
	dragCtrl = get_node_or_null("dragCtrl") as dragController
	hud = get_node_or_null("battleHud") as battleHudUi
	if hud != null:
		hud.ensureUiBuilt()
	if dragCtrl != null:
		dragCtrl.setup(battle, camera)

func bindSignalsOnce() -> void:
	if signalsBound:
		return
	signalsBound = true

	if battle != null:
		battle.hudStateChanged.connect(Callable(self, "onHudStateChanged"))
		battle.levelUpRequested.connect(Callable(self, "onLevelUpRequested"))
		battle.battleEnded.connect(Callable(self, "onBattleEnded"))
		battle.floatingTextSpawned.connect(Callable(self, "onFloatingTextSpawned"))

	if dragCtrl != null:
		dragCtrl.dragCompleted.connect(Callable(self, "onDragCompleted"))

	if hud != null:
		hud.heroModeToggled.connect(Callable(self, "onHeroModeToggled"))
		hud.speedToggled.connect(Callable(self, "onSpeedToggled"))
		hud.pauseRequested.connect(Callable(self, "onPauseRequested"))
		hud.resumeRequested.connect(Callable(self, "onResumeRequested"))
		hud.retryRequested.connect(Callable(self, "onRetryRequested"))
		hud.returnToFortressRequested.connect(Callable(self, "onReturnToFortressRequested"))
		hud.heroSkillPressed.connect(Callable(self, "onHeroSkillPressed"))
		hud.heroUltPressed.connect(Callable(self, "onHeroUltPressed"))
		hud.upgradeCardChosen.connect(Callable(self, "onUpgradeCardChosen"))
		hud.skipTutorialPressed.connect(Callable(self, "onSkipTutorialPressed"))

# --- Battle Startup & Restart ---

func startCurrentLevel(levelId: String, saveRef: Object = null) -> void:
	resolveChildNodes()
	bindSignalsOnce()
	activeLevelId = levelId
	pendingLevelId = levelId

	if saveRef != null:
		activeSaveRef = saveRef
	else:
		activeSaveRef = get_node_or_null("/root/saveManager")

	if hud != null:
		hud.hideAllModals()
		hud.clearFloatingTexts()
		if hud.joystick != null:
			hud.joystick.resetJoystick()
	if dragCtrl != null:
		dragCtrl.cancelActiveDrag()

	if battle != null:
		battle.startBattle(levelId, activeSaveRef)
		if dragCtrl != null:
			dragCtrl.setup(battle, camera)
		syncCancelZone()

	# Start guided 5-step tutorial only on tutorialLevel when not yet completed.
	var catalog: Node = get_node_or_null("/root/gameCatalog")
	var lvlTpl: levelTemplate = catalog.getLevel(levelId) if catalog != null else null
	var tutDone: bool = bool(activeSaveRef.get("tutorialCompleted")) if (activeSaveRef != null and "tutorialCompleted" in activeSaveRef) else false
	if hud != null and hud.tutorialUi != null:
		if lvlTpl != null and lvlTpl.isTutorial and not tutDone:
			hud.tutorialUi.startTutorial(activeSaveRef)
		else:
			hud.tutorialUi.isActive = false
			hud.tutorialUi.visible = false
	syncHud()

func syncCancelZone() -> void:
	if dragCtrl == null:
		return
	var vpH: float = getSafeViewportSize().y
	dragCtrl.hotbarCancelScreenY = vpH - battleHudUi.bottomBarHeight

func getSafeViewportSize() -> Vector2:
	if DisplayServer.get_name() != "headless" and is_inside_tree() and get_viewport() != null:
		var visibleSz: Vector2 = get_viewport().get_visible_rect().size
		if visibleSz.x > 1.0 and visibleSz.y > 1.0 and DisplayServer.window_get_size() != Vector2i.ZERO:
			return visibleSz
	return Vector2(1280.0, 720.0)

func syncHud() -> void:
	if battle == null or hud == null:
		return
	var armorRatio: float = 0.0
	if battle.fortress != null and battle.fortress.health != null:
		armorRatio = battle.fortress.health.baseArmor
		if battle.fortress.statusEffects != null:
			armorRatio += battle.fortress.statusEffects.getBuffBonus("fortressArmor")
	hud.updateFromSnapshot(battle.getHudSnapshot(), armorRatio)

# --- Strict Multi-Touch Input Router (Review Focus #5) ---

func handleInputEvent(event: InputEvent) -> bool:
	if event == null or hud == null or battle == null:
		return false
	if hud.isAnyModalVisible() or battle.battleState != "playing":
		return false

	# Ignore touch-emulated mouse duplicates so touch index >= 0 never clashes with mouse -2.
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == InputEvent.DEVICE_ID_EMULATION:
		return false

	var pointerInfo: Dictionary = extractPointerInfo(event)
	if pointerInfo.is_empty():
		return false

	var kind: String = str(pointerInfo["kind"])
	var pointerIdx: int = int(pointerInfo["index"])
	var screenPos: Vector2 = pointerInfo["pos"]

	# 1. Existing active pointer ownership ALWAYS wins (prevents cross-finger hijacking).
	if kind == "move":
		if dragCtrl != null and dragCtrl.isDragging and pointerIdx == dragCtrl.dragTouchIndex:
			return dragCtrl.updateDrag(pointerIdx, screenPos)
		if hud.joystick != null and pointerIdx == hud.joystick.activeTouchIndex:
			return hud.joystick.handlePointerEvent(event)
		return false

	if kind == "cancel":
		if dragCtrl != null and dragCtrl.isDragging and pointerIdx == dragCtrl.dragTouchIndex:
			dragCtrl.cancelActiveDrag()
			return true
		if hud.joystick != null and pointerIdx == hud.joystick.activeTouchIndex:
			hud.joystick.resetJoystick()
			return true
		return false

	if kind == "release":
		if dragCtrl != null and dragCtrl.isDragging and pointerIdx == dragCtrl.dragTouchIndex:
			return dragCtrl.endDrag(pointerIdx, screenPos)
		if hud.joystick != null and pointerIdx == hud.joystick.activeTouchIndex:
			return hud.joystick.handlePointerEvent(event)
		return false

	# 2. New press: joystick first -> hotbar card drag -> direct on-map Hero rally drag.
	if kind == "press":
		if hud.joystick != null and hud.joystick.handlePointerEvent(event):
			return true
		if dragCtrl != null and not dragCtrl.isDragging:
			var card: Dictionary = hud.getHotbarCardAtScreenPos(screenPos)
			if not card.is_empty():
				return dragCtrl.beginCardDrag(str(card["kind"]), str(card["itemId"]), pointerIdx, screenPos)
			if tryBeginDirectHeroMapDrag(pointerIdx, screenPos):
				return true

	return false

func extractPointerInfo(event: InputEvent) -> Dictionary:
	if event is InputEventScreenTouch:
		var touchEv: InputEventScreenTouch = event
		var touchKind: String = "press" if touchEv.pressed else ("cancel" if touchEv.canceled else "release")
		return {"kind": touchKind, "index": touchEv.index, "pos": touchEv.position}
	if event is InputEventScreenDrag:
		var dragEv: InputEventScreenDrag = event
		return {"kind": "move", "index": dragEv.index, "pos": dragEv.position}
	if event is InputEventMouseButton:
		var btnEv: InputEventMouseButton = event
		if btnEv.button_index != MOUSE_BUTTON_LEFT:
			return {}
		return {"kind": "press" if btnEv.pressed else "release", "index": mousePointerIndex, "pos": btnEv.position}
	if event is InputEventMouseMotion:
		var moveEv: InputEventMouseMotion = event
		return {"kind": "move", "index": mousePointerIndex, "pos": moveEv.position}
	return {}

func tryBeginDirectHeroMapDrag(pointerIdx: int, screenPos: Vector2) -> bool:
	if battle == null or battle.hero == null or not is_instance_valid(battle.hero):
		return false
	if not battle.hero.isAlive() or battle.hero.manualMode:
		return false
	if dragCtrl == null or screenPos.y >= dragCtrl.hotbarCancelScreenY or screenPos.y <= battleHudUi.topBarHeight:
		return false
	var worldPos: Vector2 = dragCtrl.screenToWorld(screenPos)
	if worldPos.distance_to(battle.hero.global_position) <= heroDirectDragRadiusWorld:
		return dragCtrl.beginCardDrag("hero", "equippedHero", pointerIdx, screenPos)
	return false

# --- Signal Handlers ---

func onHudStateChanged(_snap: Dictionary) -> void:
	syncHud()

func getAudioManager() -> Node:
	return get_node_or_null("/root/audioManager")

func onLevelUpRequested(choices: Array) -> void:
	if dragCtrl != null:
		dragCtrl.cancelActiveDrag()
	var audio: Node = getAudioManager()
	if audio != null and audio.has_method("playLevelUp"):
		audio.playLevelUp()
	if hud != null:
		if hud.joystick != null:
			hud.joystick.resetJoystick()
		hud.showLevelUpModal(choices)
	syncHud()

func onBattleEnded(result: Dictionary) -> void:
	if dragCtrl != null:
		dragCtrl.cancelActiveDrag()
	var won: bool = bool(result.get("won", false))
	var audio: Node = getAudioManager()
	if audio != null:
		if won and audio.has_method("playVictory"):
			audio.playVictory()
		elif not won and audio.has_method("playDefeat"):
			audio.playDefeat()
	if hud != null:
		if hud.tutorialUi != null and hud.tutorialUi.isActive:
			hud.tutorialUi.isActive = false
			hud.tutorialUi.visible = false
		if hud.joystick != null:
			hud.joystick.resetJoystick()
		hud.showResultModal(result)
	syncHud()

func onFloatingTextSpawned(worldPos: Vector2, textStr: String, color: Color) -> void:
	if hud == null or dragCtrl == null:
		return
	var screenPos: Vector2 = worldToScreen(worldPos)
	hud.spawnFloatingText(screenPos, textStr, color)

func worldToScreen(worldPos: Vector2) -> Vector2:
	var vpSize: Vector2 = getSafeViewportSize()
	var camCenter: Vector2 = camera.position if camera != null else Vector2(800.0, 450.0)
	var camZoom: Vector2 = camera.zoom if camera != null else Vector2(0.8, 0.8)
	return vpSize * 0.5 + Vector2((worldPos.x - camCenter.x) * camZoom.x, (worldPos.y - camCenter.y) * camZoom.y)

func onDragCompleted(kind: String, _itemId: String, _worldPos: Vector2, executed: bool) -> void:
	if not executed:
		return
	if kind == "spell":
		var audio: Node = getAudioManager()
		if audio != null and audio.has_method("playSpell"):
			audio.playSpell()
	if hud == null or hud.tutorialUi == null:
		return
	if kind == "troop":
		hud.tutorialUi.notifyAction("deployTroop")
	elif kind == "spell":
		hud.tutorialUi.notifyAction("castSpell")
	elif kind == "hero":
		hud.tutorialUi.notifyAction("commandOrToggleHero")

func onHeroModeToggled() -> void:
	if battle == null or battle.hero == null:
		return
	var nextManual: bool = not battle.hero.manualMode
	battle.setHeroManualMode(nextManual)
	if hud != null and hud.joystick != null and not nextManual:
		hud.joystick.resetJoystick()
	if hud != null and hud.tutorialUi != null:
		hud.tutorialUi.notifyAction("commandOrToggleHero")
	syncHud()

func onSpeedToggled() -> void:
	if battle != null:
		battle.toggleSpeedScale()

func onPauseRequested() -> void:
	if battle == null or battle.battleState != "playing":
		return
	battle.setPaused(true)
	if dragCtrl != null:
		dragCtrl.cancelActiveDrag()
	if hud != null:
		if hud.joystick != null:
			hud.joystick.resetJoystick()
		hud.setPauseModalVisible(true)
	syncHud()

func onResumeRequested() -> void:
	if hud != null:
		hud.setPauseModalVisible(false)
	if battle != null:
		battle.setPaused(false)
	syncHud()

func onRetryRequested() -> void:
	startCurrentLevel(activeLevelId, activeSaveRef)

func onReturnToFortressRequested() -> void:
	lastRequestedScenePath = fortressHubScenePath
	if not is_inside_tree():
		return
	if ResourceLoader.exists(fortressHubScenePath):
		get_tree().change_scene_to_file(fortressHubScenePath)
	elif ResourceLoader.exists(bootFallbackScenePath):
		get_tree().change_scene_to_file(bootFallbackScenePath)

func onHeroSkillPressed() -> void:
	if battle != null and battle.triggerHeroBasicSkill():
		var audio: Node = getAudioManager()
		if audio != null and audio.has_method("playSpell"):
			audio.playSpell()
		if hud != null and hud.tutorialUi != null:
			hud.tutorialUi.notifyAction("commandOrToggleHero")

func onHeroUltPressed() -> void:
	if battle != null and battle.triggerHeroUltimate():
		var audio: Node = getAudioManager()
		if audio != null and audio.has_method("playLevelUp"):
			audio.playLevelUp()

func onUpgradeCardChosen(card: upgradeCardTemplate) -> void:
	if hud != null:
		hud.hideLevelUpModal()
	if battle != null:
		battle.chooseUpgrade(card)
	if hud != null and hud.tutorialUi != null:
		hud.tutorialUi.notifyAction("pickUpgrade")
	syncHud()

func onSkipTutorialPressed() -> void:
	skipTutorialAndEnterHub(true)

func skipTutorialAndEnterHub(shouldTransition: bool = true) -> String:
	if hud != null and hud.tutorialUi != null:
		hud.tutorialUi.skipTutorial()
	if battle != null:
		battle.setPaused(true)
	if dragCtrl != null:
		dragCtrl.cancelActiveDrag()
	if hud != null and hud.joystick != null:
		hud.joystick.resetJoystick()
	syncHud()
	lastRequestedScenePath = fortressHubScenePath
	if shouldTransition and is_inside_tree():
		onReturnToFortressRequested()
	return fortressHubScenePath

# --- Runtime MCP Telemetry Hook ---

func getRuntimeTelemetry() -> Dictionary:
	var snap: Dictionary = battle.getHudSnapshot() if battle != null else {}
	snap["cameraZoom"] = [camera.zoom.x, camera.zoom.y] if camera != null else [0.8, 0.8]
	snap["tutorialActive"] = hud.tutorialUi.isActive if (hud != null and hud.tutorialUi != null) else false
	snap["tutorialStep"] = hud.tutorialUi.getCurrentStepId() if (hud != null and hud.tutorialUi != null) else ""
	snap["dragActive"] = dragCtrl.isDragging if dragCtrl != null else false
	return snap
