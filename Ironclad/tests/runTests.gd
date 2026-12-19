extends SceneTree

# Headless GDScript test runner for Ironclad Build 1.
# Run with:
#   Godot_v4.7.2-stable_mono_win64_console.exe --headless --path Ironclad --script res://tests/runTests.gd
# Exits with code 0 when all assertions pass, or code 1 when any assertion fails.

var passedCount: int = 0
var failedCount: int = 0
var failureMessages: Array[String] = []

func _initialize() -> void:
	# Defer execution one idle tick so autoloads finish initializing before tests run.
	call_deferred("runAllTests")

# --- Assertion Helpers (reusable by Tasks 2-10 test suites) ---

func assertEq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passedCount += 1
	else:
		var msg: String = "%s | expected: %s, actual: %s" % [label, str(expected), str(actual)]
		failedCount += 1
		failureMessages.append(msg)
		push_error("[FAIL] " + msg)

func assertTrue(cond: bool, label: String) -> void:
	if cond:
		passedCount += 1
	else:
		failedCount += 1
		failureMessages.append(label)
		push_error("[FAIL] " + label)

func assertApprox(actual: float, expected: float, epsilon: float, label: String) -> void:
	if absf(actual - expected) <= epsilon:
		passedCount += 1
	else:
		var msg: String = "%s | expected: %s (+/- %s), actual: %s" % [label, str(expected), str(epsilon), str(actual)]
		failedCount += 1
		failureMessages.append(msg)
		push_error("[FAIL] " + msg)

# --- Test Runner Entrypoint ---

func runAllTests() -> void:
	print("=== Ironclad Headless Test Runner ===")
	runTestCase("testProjectSettings", Callable(self, "testProjectSettings"))
	runTestCase("testExportPresetOrientation", Callable(self, "testExportPresetOrientation"))
	runTestCase("testRuntimeBridgeRunsWhenPaused", Callable(self, "testRuntimeBridgeRunsWhenPaused"))

	# Tasks 2-10 register additional test suites below using runTestCase or helper scripts.
	var catalogSaveSuite: RefCounted = load("res://tests/testCatalogAndSave.gd").new()
	catalogSaveSuite.runSuite(self)

	var spritesShadersSuite: RefCounted = load("res://tests/testSpritesAndShaders.gd").new()
	spritesShadersSuite.runSuite(self)

	var combatComponentsSuite: RefCounted = load("res://tests/testCombatComponents.gd").new()
	combatComponentsSuite.runSuite(self)

	var fortressTurretsSuite: RefCounted = load("res://tests/testFortressAndTurrets.gd").new()
	fortressTurretsSuite.runSuite(self)

	var heroesTroopsSuite: RefCounted = load("res://tests/testHeroesAndTroops.gd").new()
	heroesTroopsSuite.runSuite(self)

	var enemiesWavesSuite: RefCounted = load("res://tests/testEnemiesAndWaves.gd").new()
	enemiesWavesSuite.runSuite(self)

	var spellsBattleSuite: RefCounted = load("res://tests/testSpellsUpgradesAndBattle.gd").new()
	spellsBattleSuite.runSuite(self)

	var touchTutorialSuite: RefCounted = load("res://tests/testTouchAndTutorial.gd").new()
	touchTutorialSuite.runSuite(self)

	var menusHubSuite: RefCounted = load("res://tests/testMenusAndHub.gd").new()
	menusHubSuite.runSuite(self)

	print("-------------------------------------")
	print("Summary: %d passed, %d failed" % [passedCount, failedCount])
	if failedCount > 0:
		for msg in failureMessages:
			print("  FAILURE: " + msg)
		quit(1)
	else:
		print("ALL TESTS PASSED")
		quit(0)

# Executes a single test Callable and prints a concise PASS/FAIL status line.
func runTestCase(testName: String, testFn: Callable) -> void:
	var prevFails: int = failedCount
	testFn.call()
	if failedCount == prevFails:
		print("  PASS: " + testName)
	else:
		print("  FAIL: " + testName)

# --- Task 1 Tests: Project Configuration & Pixel-Art Defaults ---

func testProjectSettings() -> void:
	var vpWidth: int = int(ProjectSettings.get_setting("display/window/size/viewport_width", 0))
	var vpHeight: int = int(ProjectSettings.get_setting("display/window/size/viewport_height", 0))
	var stretchMode: String = str(ProjectSettings.get_setting("display/window/stretch/mode", ""))
	var stretchAspect: String = str(ProjectSettings.get_setting("display/window/stretch/aspect", ""))
	var texFilter: int = int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", -1))
	var orientationRaw: Variant = ProjectSettings.get_setting("display/window/handheld/orientation", -1)
	var emulateMouse: bool = bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", false))

	assertEq(vpWidth, 1280, "viewport_width must be 1280")
	assertEq(vpHeight, 720, "viewport_height must be 720")
	assertEq(stretchMode, "canvas_items", "stretch mode must be canvas_items")
	assertEq(stretchAspect, "expand", "stretch aspect must be expand")
	assertEq(texFilter, 0, "default_texture_filter must be 0 (Nearest)")
	assertEq(int(orientationRaw), int(DisplayServer.SCREEN_SENSOR_LANDSCAPE), "handheld orientation must be sensor_landscape")
	assertTrue(emulateMouse, "emulate_mouse_from_touch must be true")

func testExportPresetOrientation() -> void:
	var presetCfg: ConfigFile = ConfigFile.new()
	var errCode: Error = presetCfg.load("res://export_presets.cfg")
	assertEq(errCode, OK, "export_presets.cfg must load cleanly")
	var androidOrientation: int = int(presetCfg.get_value("preset.0.options", "screen/orientation", -1))
	assertEq(androidOrientation, int(DisplayServer.SCREEN_SENSOR_LANDSCAPE), "Android export orientation must be sensor_landscape (4)")

func testRuntimeBridgeRunsWhenPaused() -> void:
	var bridge: Node = root.get_node_or_null("ironcladRuntimeBridge")
	assertTrue(bridge != null, "ironcladRuntimeBridge autoload must be present")
	if bridge != null:
		assertEq(bridge.process_mode, Node.PROCESS_MODE_ALWAYS, "ironcladRuntimeBridge must run while SceneTree is paused")
