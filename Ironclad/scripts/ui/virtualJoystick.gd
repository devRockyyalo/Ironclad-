class_name virtualJoystick
extends Control

# Mobile multi-touch virtual thumbstick for Manual Hero movement.
# Strictly isolates pointer IDs (touch >= 0, desktop mouse = -2) so other fingers never reset it.

# --- Exported & Runtime Properties ---
var activeTouchIndex: int = -1
var baseRadius: float = 52.0
var knobRadius: float = 20.0
var touchVector: Vector2 = Vector2.ZERO
var touchHitScale: float = 1.25

const mousePointerIndex: int = -2

# --- Lifecycle ---

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		var diam: float = (baseRadius + 12.0) * 2.0
		custom_minimum_size = Vector2(diam, diam)
	if size == Vector2.ZERO:
		size = custom_minimum_size
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		resetJoystick()

# --- Geometry Helpers ---

func getCenterLocalPos() -> Vector2:
	if size.x > 0.0 and size.y > 0.0:
		return size * 0.5
	return Vector2(baseRadius + 12.0, baseRadius + 12.0)

func getCenterScreenPos() -> Vector2:
	return global_position + getCenterLocalPos()

func isPointInsideBase(screenPos: Vector2) -> bool:
	return screenPos.distance_to(getCenterScreenPos()) <= baseRadius * touchHitScale

# --- Strict Multi-Touch Pointer Isolation (Review Focus #5) ---

func handlePointerEvent(event: InputEvent) -> bool:
	if not visible or event == null:
		return false

	# Skip touch-emulated mouse duplicates so touch index >= 0 never conflicts with mouse -2.
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == InputEvent.DEVICE_ID_EMULATION:
		return false

	if event is InputEventScreenTouch:
		var touchEv: InputEventScreenTouch = event
		if touchEv.pressed:
			if activeTouchIndex == -1 and isPointInsideBase(touchEv.position):
				activeTouchIndex = touchEv.index
				updateVectorFromScreenPos(touchEv.position)
				return true
			return false
		if touchEv.index == activeTouchIndex:
			resetJoystick()
			return true
		return false

	if event is InputEventScreenDrag:
		var dragEv: InputEventScreenDrag = event
		if activeTouchIndex >= 0 and dragEv.index == activeTouchIndex:
			updateVectorFromScreenPos(dragEv.position)
			return true
		return false

	if event is InputEventMouseButton:
		var btnEv: InputEventMouseButton = event
		if btnEv.button_index != MOUSE_BUTTON_LEFT:
			return false
		if btnEv.pressed:
			if activeTouchIndex == -1 and isPointInsideBase(btnEv.position):
				activeTouchIndex = mousePointerIndex
				updateVectorFromScreenPos(btnEv.position)
				return true
			return false
		if activeTouchIndex == mousePointerIndex:
			resetJoystick()
			return true
		return false

	if event is InputEventMouseMotion:
		var moveEv: InputEventMouseMotion = event
		if activeTouchIndex == mousePointerIndex:
			updateVectorFromScreenPos(moveEv.position)
			return true
		return false

	return false

func updateVectorFromScreenPos(screenPos: Vector2) -> void:
	var offset: Vector2 = screenPos - getCenterScreenPos()
	var maxDist: float = maxf(1.0, baseRadius)
	touchVector = (offset / maxDist).limit_length(1.0)
	queue_redraw()

# --- Public Movement API ---

func getMoveVector() -> Vector2:
	if not visible:
		return Vector2.ZERO
	if touchVector.length_squared() > 0.0001:
		return touchVector.limit_length(1.0)
	return readKeyboardVector()

func readKeyboardVector() -> Vector2:
	var xAxis: float = 0.0
	var yAxis: float = 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		xAxis -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		xAxis += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		yAxis -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		yAxis += 1.0
	return Vector2(xAxis, yAxis).limit_length(1.0)

func resetJoystick() -> void:
	activeTouchIndex = -1
	touchVector = Vector2.ZERO
	queue_redraw()

# --- Pixel-Styled Thumbstick Rendering ---

func _draw() -> void:
	var center: Vector2 = getCenterLocalPos()
	var isHeld: bool = activeTouchIndex != -1

	# Outer translucent iron ring.
	draw_circle(center, baseRadius + 4.0, Color(0.06, 0.08, 0.11, 0.58))
	draw_circle(center, baseRadius, Color(0.14, 0.17, 0.22, 0.72))
	var rimCol: Color = Color(0.95, 0.78, 0.30, 0.92) if isHeld else Color(0.55, 0.62, 0.74, 0.65)
	draw_arc(center, baseRadius, 0.0, TAU, 32, rimCol, 3.0)

	# Subtle cardinal crosshair ticks inside the base pad.
	var tickCol: Color = Color(0.75, 0.80, 0.88, 0.28)
	draw_line(center + Vector2(-baseRadius + 10.0, 0.0), center + Vector2(baseRadius - 10.0, 0.0), tickCol, 1.5)
	draw_line(center + Vector2(0.0, -baseRadius + 10.0), center + Vector2(0.0, baseRadius - 10.0), tickCol, 1.5)

	# Displaced thumb knob.
	var knobTravel: float = maxf(0.0, baseRadius - knobRadius * 0.4)
	var knobCenter: Vector2 = center + touchVector * knobTravel
	draw_circle(knobCenter + Vector2(0.0, 2.0), knobRadius, Color(0.04, 0.05, 0.08, 0.55))
	var knobFill: Color = Color(0.90, 0.72, 0.28, 0.94) if isHeld else Color(0.46, 0.52, 0.62, 0.90)
	draw_circle(knobCenter, knobRadius, knobFill)
	draw_arc(knobCenter, knobRadius, 0.0, TAU, 24, Color(0.98, 0.95, 0.86, 0.88), 2.0)
	draw_circle(knobCenter, knobRadius * 0.35, Color(0.18, 0.20, 0.26, 0.55))
