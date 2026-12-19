extends RefCounted

# Unit and integration tests for Task 10:
# Retro AudioManager autoload, Main Menu routing & Settings Sandbox,
# Fortress Hub live evolution preview, upgrades, Armory/Loadout, Campaign launch.

const mainMenuScenePath: String = "res://scenes/ui/mainMenu.tscn"
const fortressHubScenePath: String = "res://scenes/ui/fortressHub.tscn"
const battleScenePath: String = "res://scenes/battle/battleScene.tscn"
const tempSavePath: String = "user://ironclad_test_task10_save.json"

func runSuite(runner: SceneTree) -> void:
	runner.runTestCase("testAudioManagerReadyAndPlayback", func(): testAudioManagerReadyAndPlayback(runner))
	runner.runTestCase("testMainMenuRouting", func(): testMainMenuRouting(runner))
	runner.runTestCase("testFortressHubUpgradesAndSandbox", func(): testFortressHubUpgradesAndSandbox(runner))
	runner.runTestCase("testProjectMainSceneAndHubRoute", func(): testProjectMainSceneAndHubRoute(runner))

# --- Helpers ---

func createTempSave(runner: SceneTree) -> Node:
	cleanupTempSaveFile()
	var saveScript: Script = load("res://scripts/autoload/saveManager.gd")
	var tempSave: Node = saveScript.new()
	tempSave.name = "tempSaveTask10"
	tempSave.savePath = tempSavePath
	runner.root.add_child(tempSave)
	tempSave.resetSave(false)
	return tempSave

func cleanupTempSave(tempSave: Node) -> void:
	if tempSave != null and is_instance_valid(tempSave):
		if tempSave.get_parent() != null:
			tempSave.get_parent().remove_child(tempSave)
		tempSave.free()
	cleanupTempSaveFile()

func cleanupTempSaveFile() -> void:
	var absPath: String = ProjectSettings.globalize_path(tempSavePath)
	if FileAccess.file_exists(absPath):
		DirAccess.remove_absolute(absPath)

func collectLabelTexts(rootNode: Node, outTexts: Array[String]) -> void:
	if rootNode == null:
		return
	if rootNode is Label:
		outTexts.append((rootNode as Label).text)
	for child in rootNode.get_children():
		collectLabelTexts(child, outTexts)

func freeNode(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()

# --- Test 1: AudioManager Autoload & 8-bit Playback ---

func testAudioManagerReadyAndPlayback(runner: SceneTree) -> void:
	var audio: Node = runner.root.get_node_or_null("audioManager")
	runner.assertTrue(audio != null, "audioManager autoload must be registered in project.godot")
	if audio == null:
		return

	runner.assertTrue(audio.has_method("playClick"), "audioManager must expose playClick()")
	runner.assertTrue(audio.has_method("playHit"), "audioManager must expose playHit()")
	runner.assertTrue(audio.has_method("playSpell"), "audioManager must expose playSpell()")
	runner.assertTrue(audio.has_method("playLevelUp"), "audioManager must expose playLevelUp()")
	runner.assertTrue(audio.has_method("playVictory"), "audioManager must expose playVictory()")
	runner.assertTrue(audio.has_method("playDefeat"), "audioManager must expose playDefeat()")
	runner.assertTrue(audio.has_method("setMasterVolume"), "audioManager must expose setMasterVolume()")
	runner.assertTrue(audio.has_method("getMasterVolume"), "audioManager must expose getMasterVolume()")

	var originalVolume: float = float(audio.getMasterVolume())
	audio.setMasterVolume(0.5)
	runner.assertApprox(float(audio.getMasterVolume()), 0.5, 0.01, "setMasterVolume(0.5) sets volume to 0.5")
	if "playerPool" in audio:
		var pool: Array = audio.get("playerPool")
		for p in pool:
			if p is AudioStreamPlayer:
				runner.assertApprox((p as AudioStreamPlayer).volume_db, 0.0, 0.001, "pooled AudioStreamPlayer stays at 0.0 dB (no double attenuation)")
	if AudioServer.get_bus_count() > 0:
		runner.assertApprox(AudioServer.get_bus_volume_db(0), linear_to_db(0.5), 0.05, "Master bus 0 reflects setMasterVolume(0.5)")
		runner.assertEq(AudioServer.is_bus_mute(0), false, "Master bus 0 is unmuted at 0.5 volume")

	audio.setMasterVolume(-0.4)
	runner.assertApprox(float(audio.getMasterVolume()), 0.0, 0.01, "setMasterVolume clamps negative values to 0.0")
	if AudioServer.get_bus_count() > 0:
		runner.assertEq(AudioServer.is_bus_mute(0), true, "Master bus 0 is muted at 0.0 volume")
	audio.setMasterVolume(1.8)
	runner.assertApprox(float(audio.getMasterVolume()), 1.0, 0.01, "setMasterVolume clamps values above 1.0 to 1.0")
	audio.setMasterVolume(0.5)

	# Trigger all synthesized retro SFX cleanly in headless mode and confirm no player attenuation.
	audio.playClick()
	audio.playHit()
	audio.playSpell()
	audio.playLevelUp()
	audio.playVictory()
	audio.playDefeat()
	if "playerPool" in audio:
		for p in audio.get("playerPool"):
			if p is AudioStreamPlayer:
				runner.assertApprox((p as AudioStreamPlayer).volume_db, 0.0, 0.001, "playSfx leaves pooled player at 0.0 dB")
	audio.setMasterVolume(originalVolume)

	if "sfxStreams" in audio:
		var streams: Dictionary = audio.get("sfxStreams")
		runner.assertTrue(streams.size() >= 6, "audioManager synthesizes at least 6 in-memory AudioStreamWAV samples")
		var clickStream: Variant = streams.get("click", null)
		runner.assertTrue(clickStream is AudioStreamWAV, "click SFX must be an AudioStreamWAV")
		if clickStream is AudioStreamWAV:
			runner.assertEq((clickStream as AudioStreamWAV).format, AudioStreamWAV.FORMAT_8_BITS, "click SFX uses 8-bit PCM")

# --- Test 2: Main Menu Routing & Sandbox Toggle ---

func testMainMenuRouting(runner: SceneTree) -> void:
	runner.assertTrue(ResourceLoader.exists(mainMenuScenePath), "mainMenu.tscn must exist")
	if not ResourceLoader.exists(mainMenuScenePath):
		return

	var packed: PackedScene = load(mainMenuScenePath)
	runner.assertTrue(packed != null, "mainMenu.tscn must load cleanly")
	if packed == null:
		return

	var tempSave: Node = createTempSave(runner)
	var menu: Control = packed.instantiate() as Control
	runner.root.add_child(menu)
	menu.bindSaveReference(tempSave)

	# Fresh player routes to tutorialLevel inside battleScene.tscn.
	var freshRoute: Dictionary = menu.resolvePlayRoute(tempSave)
	runner.assertEq(str(freshRoute.get("scenePath", "")), battleScenePath, "fresh save routes to battleScene.tscn")
	runner.assertEq(str(freshRoute.get("levelId", "")), "tutorialLevel", "fresh save routes to tutorialLevel")
	runner.assertEq(menu.playButton.text, "PLAY", "fresh save shows PLAY button label")

	# Returning player routes to fortressHub.tscn.
	tempSave.markTutorialDone()
	menu.refreshUi()
	var returningRoute: Dictionary = menu.resolvePlayRoute(tempSave)
	runner.assertEq(str(returningRoute.get("scenePath", "")), fortressHubScenePath, "completed tutorial routes to fortressHub.tscn")
	runner.assertEq(str(returningRoute.get("levelId", "")), "", "completed tutorial clears levelId override")
	runner.assertEq(menu.playButton.text, "CONTINUE", "completed tutorial shows CONTINUE button label")

	# Sandbox toggle flips saveManager.sandboxUnlockAll cleanly.
	runner.assertEq(tempSave.sandboxUnlockAll, false, "sandbox starts disabled")
	menu.setSandboxMode(true, tempSave)
	runner.assertEq(tempSave.sandboxUnlockAll, true, "setSandboxMode(true) enables sandboxUnlockAll")
	menu.setSandboxMode(false, tempSave)
	runner.assertEq(tempSave.sandboxUnlockAll, false, "setSandboxMode(false) disables sandboxUnlockAll")

	var telemetry: Dictionary = menu.getRuntimeTelemetry()
	runner.assertTrue(telemetry.has("playRoute"), "mainMenu telemetry includes playRoute")
	runner.assertTrue(telemetry.has("sandboxUnlockAll"), "mainMenu telemetry includes sandboxUnlockAll")

	freeNode(menu)
	cleanupTempSave(tempSave)

# --- Test 3: Fortress Hub Upgrades, Live Preview, Sandbox & Campaign Launch ---

func testFortressHubUpgradesAndSandbox(runner: SceneTree) -> void:
	runner.assertTrue(ResourceLoader.exists(fortressHubScenePath), "fortressHub.tscn must exist")
	if not ResourceLoader.exists(fortressHubScenePath):
		return

	var packed: PackedScene = load(fortressHubScenePath)
	runner.assertTrue(packed != null, "fortressHub.tscn must load cleanly")
	if packed == null:
		return

	var tempSave: Node = createTempSave(runner)
	var hub: Control = packed.instantiate() as Control
	runner.root.add_child(hub)
	hub.bindSaveReference(tempSave)

	# Grant 1500 Gold and evolve Fortress Tier 1 -> Tier 2.
	tempSave.addGold(1500)
	hub.refreshAll()
	runner.assertTrue(hub.attemptUpgradeFortressTier(), "attemptUpgradeFortressTier succeeds with 1500G")
	runner.assertEq(tempSave.fortressTier, 2, "save fortressTier advances to 2")
	runner.assertEq(hub.previewFortress.tierLevel, 2, "live preview fortressCore updates to tier 2")
	runner.assertEq(tempSave.turretPads.size(), 6, "tier 2 exposes 6 turret pads")
	runner.assertEq(tempSave.slottedFacilities.size(), 2, "tier 2 exposes 2 facility slots")

	# Upgrade Wall Spikes Lv 0 -> Lv 1 and verify live preview sprite visibility.
	runner.assertTrue(hub.attemptUpgradeWall("wallSpikes"), "attemptUpgradeWall(wallSpikes) succeeds")
	runner.assertEq(tempSave.wallSpikesLevel, 1, "save wallSpikesLevel advances to 1")
	runner.assertEq(hub.previewFortress.wallSpikesLevel, 1, "live preview wallSpikesLevel matches 1")
	runner.assertTrue(hub.previewFortress.wallSpikesSprite.visible, "live preview shows wall spikes overlay")

	# Unlock Forge facility and slot it into courtyard slot 1.
	runner.assertTrue(hub.attemptUpgradeOrUnlockFacility("forgeFacility"), "attemptUpgradeOrUnlockFacility(forgeFacility) unlocks Forge")
	runner.assertTrue(hub.attemptSlotFacility(1, "forgeFacility"), "attemptSlotFacility(1, forgeFacility) succeeds")
	runner.assertTrue(hub.previewFortress.slottedFacilityIds.has("forgeFacility"), "live preview mounts forgeFacility")
	runner.assertEq(tempSave.slottedFacilities[1], "forgeFacility", "save records forgeFacility in slot 1")

	# Unlock frostSpire turret and assign to newly unlocked pad 4.
	runner.assertTrue(hub.attemptUnlockItem("turret", "frostSpire"), "attemptUnlockItem unlocks frostSpire")
	runner.assertTrue(hub.attemptAssignTurretPad(4, "frostSpire"), "attemptAssignTurretPad(4, frostSpire) succeeds")
	runner.assertEq(tempSave.turretPads[4], "frostSpire", "save assigns frostSpire to pad 4")
	runner.assertTrue(hub.previewFortress.turretsRoot.get_node_or_null("turretPad_4_frostSpire") != null, "live preview mounts frostSpire on pad 4")

	# Verify scoped refresh avoids re-instantiating previewFortress when equipping Armory items or refreshing Tab 0 UI only.
	var pad0NodeBefore: Node = hub.previewFortress.turretsRoot.get_node_or_null("turretPad_0_archerTower")
	var pad0IdBefore: int = pad0NodeBefore.get_instance_id() if pad0NodeBefore != null else 0
	hub.refreshFortressTab(false)
	var pad0NodeAfterBrush: Node = hub.previewFortress.turretsRoot.get_node_or_null("turretPad_0_archerTower")
	runner.assertEq(pad0NodeAfterBrush.get_instance_id() if pad0NodeAfterBrush != null else -1, pad0IdBefore, "refreshFortressTab(false) preserves live preview turret nodes")

	# Reset to fresh save (gold == 0), enable Sandbox Unlock-All, verify all locked items equip immediately.
	tempSave.resetSave(false)
	runner.assertEq(tempSave.gold, 0, "fresh save has 0 gold")
	tempSave.setSandboxUnlockAll(true)
	hub.refreshAll()
	var sandboxPad0Before: Node = hub.previewFortress.turretsRoot.get_node_or_null("turretPad_0_archerTower")
	var sandboxPad0Id: int = sandboxPad0Before.get_instance_id() if sandboxPad0Before != null else 0
	runner.assertTrue(hub.attemptEquipHero("summonerHero"), "sandbox allows equipping summonerHero with 0 gold")
	runner.assertTrue(hub.attemptToggleEquipTroop("drakeTroop"), "sandbox allows equipping drakeTroop with 0 gold")
	runner.assertTrue(hub.attemptToggleEquipSpell("divineBlessing"), "sandbox allows equipping divineBlessing with 0 gold")
	var sandboxPad0AfterEquip: Node = hub.previewFortress.turretsRoot.get_node_or_null("turretPad_0_archerTower")
	runner.assertEq(sandboxPad0AfterEquip.get_instance_id() if sandboxPad0AfterEquip != null else -1, sandboxPad0Id, "armory equip calls do not rebuild previewFortress")
	runner.assertTrue(hub.attemptAssignTurretPad(0, "ballistaTower"), "sandbox allows mounting ballistaTower on pad 0")
	runner.assertEq(tempSave.equippedHero, "summonerHero", "summonerHero equipped in sandbox")
	runner.assertEq(tempSave.equippedTroops.size(), 3, "equippedTroops stays valid at length 3")
	runner.assertTrue(tempSave.equippedTroops.has("drakeTroop"), "drakeTroop rotated into equippedTroops")
	runner.assertEq(tempSave.equippedSpells.size(), 2, "equippedSpells stays valid at length 2")
	runner.assertTrue(tempSave.equippedSpells.has("divineBlessing"), "divineBlessing rotated into equippedSpells")
	runner.assertEq(tempSave.turretPads[0], "ballistaTower", "ballistaTower mounted on pad 0 in sandbox")

	# Test campaign level launch parameter handoff without transitioning scenes, then restore original value.
	var battleCtrlScript: Script = load("res://scripts/systems/battleSceneController.gd")
	var originalPendingLevelId: String = str(battleCtrlScript.get("pendingLevelId"))
	battleCtrlScript.set("pendingLevelId", "level1_1")
	var route: Dictionary = hub.launchLevel("level1_3", false)
	runner.assertEq(str(route.get("scenePath", "")), battleScenePath, "launchLevel targets battleScene.tscn")
	runner.assertEq(str(route.get("levelId", "")), "level1_3", "launchLevel returns level1_3")
	runner.assertEq(str(battleCtrlScript.get("pendingLevelId")), "level1_3", "launchLevel sets battleSceneController.pendingLevelId")
	battleCtrlScript.set("pendingLevelId", originalPendingLevelId)

	# Verify UI copy polish helpers and facility (SANDBOX) vs (LOCKED) tags.
	runner.assertEq(hub.formatMechanicTag("bossSiege"), "BOSS SIEGE", "formatMechanicTag maps bossSiege")
	runner.assertEq(hub.formatMechanicTag("barricades"), "FRONTIER BARRICADES", "formatMechanicTag maps barricades")
	runner.assertEq(hub.formatMechanicTag("frontierBarricades"), "FRONTIER BARRICADES", "formatMechanicTag maps frontierBarricades")
	runner.assertEq(hub.formatMechanicTag("bottlenecks"), "ROAD BOTTLENECKS", "formatMechanicTag maps bottlenecks")
	runner.assertEq(hub.formatMechanicTag("roadBottlenecks"), "ROAD BOTTLENECKS", "formatMechanicTag maps roadBottlenecks")
	runner.assertEq(hub.formatMechanicTag("tutorial"), "TUTORIAL", "formatMechanicTag maps tutorial")
	runner.assertEq(hub.formatTargetMode("dragAoe"), "Drag AoE", "formatTargetMode maps dragAoe")
	runner.assertEq(hub.formatTargetMode("instantGlobal"), "Instant Buff", "formatTargetMode maps instantGlobal")

	var sandboxTexts: Array[String] = []
	collectLabelTexts(hub.fortressRightVBox, sandboxTexts)
	var sawSandboxFac: bool = false
	for txt in sandboxTexts:
		if txt.contains("(SANDBOX)"):
			sawSandboxFac = true
	runner.assertTrue(sawSandboxFac, "facility cards show (SANDBOX) when sandboxUnlockAll is enabled")

	tempSave.setSandboxUnlockAll(false)
	hub.refreshAll()
	var lockedTexts: Array[String] = []
	collectLabelTexts(hub.fortressRightVBox, lockedTexts)
	var sawLockedFac: bool = false
	for txt in lockedTexts:
		if txt.contains("(LOCKED)"):
			sawLockedFac = true
	runner.assertTrue(sawLockedFac, "facility cards show (LOCKED) when sandboxUnlockAll is disabled")

	# Verify tab switching and telemetry hook.
	hub.selectTab(1)
	hub.selectTab(2)
	hub.selectTab(0)
	var telemetry: Dictionary = hub.getRuntimeTelemetry()
	runner.assertEq(int(telemetry.get("activeTab", -1)), 0, "hub telemetry reports activeTab == 0")
	runner.assertEq(int(telemetry.get("fortressTier", 0)), 1, "hub telemetry reports current fortressTier")

	freeNode(hub)
	cleanupTempSave(tempSave)

# --- Test 4: project.godot Main Scene & Battle Hub Return Path ---

func testProjectMainSceneAndHubRoute(runner: SceneTree) -> void:
	var mainScene: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	runner.assertEq(mainScene, mainMenuScenePath, "project.godot main_scene must be res://scenes/ui/mainMenu.tscn")

	var battleCtrlScript: Script = load("res://scripts/systems/battleSceneController.gd")
	var hubPath: String = str(battleCtrlScript.get("fortressHubScenePath"))
	runner.assertEq(hubPath, fortressHubScenePath, "battleSceneController.fortressHubScenePath must target res://scenes/ui/fortressHub.tscn")
