class_name dragController
extends Node2D

# Pointer-isolated drag-and-drop controller for Hero rally, Troop deploy, and Spell targeting.
# Tracks dragTouchIndex (touch >= 0, desktop mouse = -2) so joystick touches never interfere.

# --- Signals ---
signal dragStarted(kind: String, itemId: String)
signal dragCompleted(kind: String, itemId: String, worldPos: Vector2, executed: bool)
signal dragCanceled()

# --- Constants ---
const fallbackViewportSize: Vector2 = Vector2(1280.0, 720.0)
const fallbackCameraCenter: Vector2 = Vector2(800.0, 450.0)
const fallbackCameraZoom: Vector2 = Vector2(0.8, 0.8)

# --- Public State Properties ---
var dragTouchIndex: int = -1
var isDragging: bool = false
var dragKind: String = ""
var dragItemId: String = ""
var dragWorldPos: Vector2 = Vector2.ZERO
var hotbarCancelScreenY: float = 610.0

# --- Internal References & Visual Preview ---
var battleRef: battleManager = null
var cameraRef: Camera2D = null
var dragScreenPos: Vector2 = Vector2.ZERO
var dragAoeRadius: float = 0.0
var dragIconTex: Texture2D = null

# --- Setup ---

func setup(battleNode: battleManager, cameraNode: Camera2D = null) -> void:
	battleRef = battleNode
	cameraRef = cameraNode
	z_index = 20
	cancelStateSilently()

func getCatalog() -> Node:
	var mainLoop: MainLoop = Engine.get_main_loop()
	if mainLoop is SceneTree:
		return (mainLoop as SceneTree).root.get_node_or_null("gameCatalog")
	return get_node_or_null("/root/gameCatalog")

# --- Drag Lifecycle with Strict Pointer Isolation ---

func beginCardDrag(kind: String, itemId: String, pointerIndex: int, screenPos: Vector2) -> bool:
	if battleRef == null or not is_instance_valid(battleRef) or battleRef.battleState != "playing":
		return false
	if isDragging:
		return false

	var catalog: Node = getCatalog()
	dragAoeRadius = 0.0
	dragIconTex = null

	match kind:
		"spell":
			var spellTpl: spellTemplate = catalog.getSpell(itemId) if catalog != null else null
			if spellTpl == null:
				return false
			# Instant-global buff spells cast immediately on press without entering drag mode.
			if spellTpl.targetMode == "instantGlobal":
				var fortPos: Vector2 = battleRef.fortress.global_position if battleRef.fortress != null else fallbackCameraCenter
				var castOk: bool = battleRef.castSpellAt(itemId, fortPos)
				dragCompleted.emit(kind, itemId, fortPos, castOk)
				return castOk
			if battleRef.spellSys == null or not battleRef.spellSys.canCast(itemId):
				return false
			dragAoeRadius = maxf(24.0, spellTpl.radius)
			dragIconTex = spriteSheetHelper.loadSpriteTexture(spellTpl.iconPath)

		"troop":
			var troopTpl: troopTemplate = catalog.getTroop(itemId) if catalog != null else null
			if troopTpl == null:
				return false
			if battleRef.energy < float(troopTpl.energyCost) or not battleRef.canSpawnPlayerTroop():
				return false
			if battleRef.fortress != null and is_instance_valid(battleRef.fortress):
				battleRef.fortress.setDeployZoneHighlight(true)
			dragAoeRadius = 32.0
			dragIconTex = spriteSheetHelper.loadSpriteTexture(troopTpl.iconPath)

		"hero":
			if battleRef.hero == null or not is_instance_valid(battleRef.hero) or not battleRef.hero.isAlive():
				return false
			dragAoeRadius = 26.0
			if battleRef.hero.template != null:
				dragIconTex = spriteSheetHelper.loadSpriteTexture(battleRef.hero.template.iconPath)

		_:
			return false

	isDragging = true
	dragTouchIndex = pointerIndex
	dragKind = kind
	dragItemId = itemId
	dragScreenPos = screenPos
	dragWorldPos = computeTargetWorldPos(kind, screenPos)
	dragStarted.emit(kind, itemId)
	queue_redraw()
	return true

func updateDrag(pointerIndex: int, screenPos: Vector2) -> bool:
	if not isDragging or pointerIndex != dragTouchIndex:
		return false
	dragScreenPos = screenPos
	dragWorldPos = computeTargetWorldPos(dragKind, screenPos)
	queue_redraw()
	return true

func endDrag(pointerIndex: int, screenPos: Vector2) -> bool:
	if not isDragging or pointerIndex != dragTouchIndex:
		return false

	dragScreenPos = screenPos
	var kind: String = dragKind
	var itemId: String = dragItemId
	var finalWorldPos: Vector2 = computeTargetWorldPos(kind, screenPos)
	dragWorldPos = finalWorldPos

	clearDeployHighlight()
	cancelStateSilently()

	# Dropping back over the bottom hotbar cancels cleanly without spending Energy or cooldown.
	if screenPos.y >= hotbarCancelScreenY:
		dragCanceled.emit()
		queue_redraw()
		return true

	var executed: bool = false
	if battleRef != null and is_instance_valid(battleRef) and battleRef.battleState == "playing":
		match kind:
			"hero":
				battleRef.commandHeroRally(finalWorldPos)
				executed = true
			"troop":
				executed = battleRef.deployTroop(itemId, clampToWalkableDeployZone(finalWorldPos))
			"spell":
				executed = battleRef.castSpellAt(itemId, finalWorldPos)

	dragCompleted.emit(kind, itemId, finalWorldPos, executed)
	queue_redraw()
	return true

func cancelActiveDrag() -> void:
	if not isDragging:
		return
	clearDeployHighlight()
	cancelStateSilently()
	dragCanceled.emit()
	queue_redraw()

func cancelStateSilently() -> void:
	isDragging = false
	dragTouchIndex = -1
	dragKind = ""
	dragItemId = ""
	dragAoeRadius = 0.0
	dragIconTex = null

func clearDeployHighlight() -> void:
	if battleRef != null and is_instance_valid(battleRef) and battleRef.fortress != null and is_instance_valid(battleRef.fortress):
		battleRef.fortress.setDeployZoneHighlight(false)

# --- Coordinate Mapping & Deploy Clamping ---

func computeTargetWorldPos(kind: String, screenPos: Vector2) -> Vector2:
	var rawWorld: Vector2 = screenToWorld(screenPos)
	if kind == "troop":
		return clampToWalkableDeployZone(rawWorld)
	return rawWorld

func clampToWalkableDeployZone(worldPos: Vector2) -> Vector2:
	if battleRef == null or not is_instance_valid(battleRef):
		return worldPos
	var fortPos: Vector2 = battleRef.fortress.global_position if battleRef.fortress != null else Vector2(800.0, 395.0)
	var deployRad: float = battleRef.fortress.getDeployRadius() if battleRef.fortress != null else 205.0
	if battleRef.activeMap != null and is_instance_valid(battleRef.activeMap):
		return battleRef.activeMap.clampToWalkableDeployZone(worldPos, fortPos, deployRad)
	return battleRef.clampDeployPoint(worldPos)

func screenToWorld(screenPos: Vector2) -> Vector2:
	var vpSize: Vector2 = fallbackViewportSize
	if DisplayServer.get_name() != "headless" and is_inside_tree() and get_viewport() != null:
		var visibleSize: Vector2 = get_viewport().get_visible_rect().size
		if visibleSize.x > 1.0 and visibleSize.y > 1.0 and DisplayServer.window_get_size() != Vector2i.ZERO:
			vpSize = visibleSize
	var camCenter: Vector2 = cameraRef.position if (cameraRef != null and is_instance_valid(cameraRef)) else fallbackCameraCenter
	var camZoom: Vector2 = cameraRef.zoom if (cameraRef != null and is_instance_valid(cameraRef)) else fallbackCameraZoom
	var safeZoomX: float = camZoom.x if absf(camZoom.x) > 0.001 else fallbackCameraZoom.x
	var safeZoomY: float = camZoom.y if absf(camZoom.y) > 0.001 else fallbackCameraZoom.y
	return camCenter + Vector2((screenPos.x - vpSize.x * 0.5) / safeZoomX, (screenPos.y - vpSize.y * 0.5) / safeZoomY)

# --- World-Space Targeting Reticle Rendering ---

func _draw() -> void:
	if not isDragging:
		return

	var overCancel: bool = dragScreenPos.y >= hotbarCancelScreenY
	if overCancel:
		draw_circle(dragWorldPos, 30.0, Color(0.95, 0.22, 0.22, 0.22))
		draw_arc(dragWorldPos, 30.0, 0.0, TAU, 24, Color(1.0, 0.34, 0.34, 0.90), 3.0)
		draw_line(dragWorldPos + Vector2(-14.0, -14.0), dragWorldPos + Vector2(14.0, 14.0), Color(1.0, 0.45, 0.45, 0.95), 3.0)
		draw_line(dragWorldPos + Vector2(14.0, -14.0), dragWorldPos + Vector2(-14.0, 14.0), Color(1.0, 0.45, 0.45, 0.95), 3.0)
		return

	if dragKind == "troop":
		if battleRef != null and battleRef.fortress != null:
			draw_line(battleRef.fortress.global_position, dragWorldPos, Color(0.38, 0.88, 1.0, 0.45), 2.0)
		draw_circle(dragWorldPos, 30.0, Color(0.24, 0.82, 1.0, 0.22))
		draw_arc(dragWorldPos, 30.0, 0.0, TAU, 28, Color(0.45, 0.94, 1.0, 0.95), 3.0)
		drawPreviewIcon(dragWorldPos, 44.0)
	elif dragKind == "spell":
		var spellCol: Color = Color(0.42, 0.85, 1.0, 0.90) if dragItemId == "frostBlast" else Color(1.0, 0.56, 0.18, 0.92)
		var fillCol: Color = Color(spellCol.r, spellCol.g, spellCol.b, 0.18)
		var rad: float = maxf(24.0, dragAoeRadius)
		draw_circle(dragWorldPos, rad, fillCol)
		draw_arc(dragWorldPos, rad, 0.0, TAU, 40, spellCol, 3.0)
		draw_line(dragWorldPos + Vector2(-18.0, 0.0), dragWorldPos + Vector2(18.0, 0.0), spellCol, 2.0)
		draw_line(dragWorldPos + Vector2(0.0, -18.0), dragWorldPos + Vector2(0.0, 18.0), spellCol, 2.0)
		drawPreviewIcon(dragWorldPos, 42.0)
	elif dragKind == "hero":
		if battleRef != null and battleRef.hero != null and is_instance_valid(battleRef.hero):
			draw_line(battleRef.hero.global_position, dragWorldPos, Color(0.98, 0.82, 0.28, 0.65), 2.5)
		draw_circle(dragWorldPos, 24.0, Color(0.98, 0.82, 0.28, 0.20))
		draw_arc(dragWorldPos, 24.0, 0.0, TAU, 28, Color(1.0, 0.86, 0.32, 0.95), 3.0)
		drawPreviewIcon(dragWorldPos, 40.0)

func drawPreviewIcon(center: Vector2, iconSize: float) -> void:
	if dragIconTex == null:
		return
	var half: float = iconSize * 0.5
	draw_texture_rect(dragIconTex, Rect2(center.x - half, center.y - half, iconSize, iconSize), false, Color(1.0, 1.0, 1.0, 0.82))
