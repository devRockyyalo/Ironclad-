extends RefCounted

# Unit test suite for Task 3: 64x64 pixel art pipeline, spriteSheetHelper,
# and 2D unitStatusShader verification.

const helperScriptPath: String = "res://scripts/systems/spriteSheetHelper.gd"
const shaderResPath: String = "res://assets/shaders/unitStatusShader.gdshader"

func runSuite(runner: SceneTree) -> void:
	runner.runTestCase("testAllCatalogSpritesExist", func(): testAllCatalogSpritesExist(runner))
	runner.runTestCase("testSpriteSheetHelperFallback", func(): testSpriteSheetHelperFallback(runner))
	runner.runTestCase("testStatusShaderCompiles", func(): testStatusShaderCompiles(runner))

# --- Helpers ---

func getCatalog(runner: SceneTree) -> Node:
	return runner.root.get_node_or_null("gameCatalog")

# Sprites allowed to contain intentional violet/purple/burgundy art pixels.
const intentionalPurpleSprites: Array[String] = [
	"res://assets/sprites/heroes/summonerHero.png",
	"res://assets/sprites/icons/summonerHero.png",
	"res://assets/sprites/troops/mageTroop.png",
	"res://assets/sprites/icons/mageTroop.png",
	"res://assets/sprites/enemies/harpyScout.png",
	"res://assets/sprites/enemies/hexArcher.png",
	"res://assets/sprites/enemies/summonImp.png"
]

func inspectSpriteAsset(runner: SceneTree, resPath: String, requireTransparency: bool, expectedSize: Vector2i = Vector2i.ZERO) -> void:
	var absPath: String = ProjectSettings.globalize_path(resPath)
	var fileExists: bool = FileAccess.file_exists(resPath) or FileAccess.file_exists(absPath)
	runner.assertTrue(fileExists, "sprite file must exist: " + resPath)
	if not fileExists:
		return

	var img: Image = Image.load_from_file(absPath)
	runner.assertTrue(img != null and not img.is_empty(), "sprite image must decode: " + resPath)
	if img == null or img.is_empty():
		return

	if expectedSize != Vector2i.ZERO:
		runner.assertEq(img.get_width(), expectedSize.x, "sprite width mismatch: " + resPath)
		runner.assertEq(img.get_height(), expectedSize.y, "sprite height mismatch: " + resPath)

	# Load via spriteSheetHelper if present, otherwise via ResourceLoader / ImageTexture.
	var tex: Texture2D = null
	if ResourceLoader.exists(helperScriptPath):
		var helperScript: Script = load(helperScriptPath)
		if helperScript != null:
			tex = helperScript.call("loadSpriteTexture", resPath)
	elif ResourceLoader.exists(resPath):
		tex = load(resPath) as Texture2D
	else:
		tex = ImageTexture.create_from_image(img)
	runner.assertTrue(tex != null, "sprite must load as non-null Texture2D: " + resPath)

	var hasTransparent: bool = false
	var hasOpaque: bool = false
	var brightMagentaCount: int = 0
	var plumLeakCount: int = 0
	var checkStrictMagenta: bool = not intentionalPurpleSprites.has(resPath)
	var width: int = img.get_width()
	var height: int = img.get_height()
	for y in range(height):
		for x in range(width):
			var c: Color = img.get_pixel(x, y)
			if c.a < 0.1:
				hasTransparent = true
			elif c.a > 0.5:
				hasOpaque = true
				# Flag bright hot-pink chroma-key leakage across all 85 PNGs.
				if c.r > 0.85 and c.b > 0.85 and c.g < 0.25:
					brightMagentaCount += 1
				# Flag shadowed/balanced pink and plum chroma pockets on non-purple sprites.
				if checkStrictMagenta:
					var magDominance: float = minf(c.r, c.b) - c.g
					if magDominance > 0.14 and absf(c.r - c.b) < 0.26:
						plumLeakCount += 1

	runner.assertTrue(hasOpaque, "sprite must contain visible opaque pixels: " + resPath)
	if requireTransparency:
		runner.assertTrue(hasTransparent, "sprite must have transparent pixels: " + resPath)
	runner.assertEq(brightMagentaCount, 0, "sprite must have zero bright magenta chroma pixels: " + resPath)
	if checkStrictMagenta:
		runner.assertEq(plumLeakCount, 0, "non-purple sprite must have zero pink/plum chroma pocket pixels: " + resPath)

func makeSolidTexture(width: int, height: int, fill: Color) -> ImageTexture:
	var img: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	img.fill(fill)
	return ImageTexture.create_from_image(img)

# --- Test Cases ---

func testAllCatalogSpritesExist(runner: SceneTree) -> void:
	var catalog: Node = getCatalog(runner)
	runner.assertTrue(catalog != null, "gameCatalog autoload must exist")
	if catalog == null:
		return

	# Heroes (3)
	for hero in catalog.getAllHeroes():
		inspectSpriteAsset(runner, hero.spriteSheetPath, true, Vector2i(64, 64))
		inspectSpriteAsset(runner, hero.iconPath, true, Vector2i(64, 64))

	# Troops (8)
	for troop in catalog.getAllTroops():
		inspectSpriteAsset(runner, troop.spriteSheetPath, true, Vector2i(64, 64))
		inspectSpriteAsset(runner, troop.iconPath, true, Vector2i(64, 64))

	# Turrets (8)
	for turret in catalog.getAllTurrets():
		inspectSpriteAsset(runner, turret.baseTexturePath, true, Vector2i(64, 64))
		inspectSpriteAsset(runner, turret.headTexturePath, true, Vector2i(64, 64))
		inspectSpriteAsset(runner, turret.iconPath, true, Vector2i(64, 64))

	# Spells (8)
	for spell in catalog.getAllSpells():
		inspectSpriteAsset(runner, spell.iconPath, true, Vector2i(64, 64))

	# Fortress Tiers (3) & Wall Overlays (2)
	for tier in catalog.getAllFortressTiers():
		inspectSpriteAsset(runner, tier.keepSpritePath, true, Vector2i(128, 128))
		inspectSpriteAsset(runner, tier.wallSpritePath, true, Vector2i(128, 128))
	inspectSpriteAsset(runner, "res://assets/sprites/fortress/wall_reinforce.png", true, Vector2i(128, 128))
	inspectSpriteAsset(runner, "res://assets/sprites/fortress/wall_spikes.png", true, Vector2i(128, 128))

	# Facilities (5)
	for facility in catalog.getAllFacilities():
		inspectSpriteAsset(runner, facility.spritePath, true, Vector2i(64, 64))
		inspectSpriteAsset(runner, facility.iconPath, true, Vector2i(64, 64))

	# Enemies (6) + Summoner Minions (2)
	for enemy in catalog.getAllEnemies():
		var expectedEnemySize: Vector2i = Vector2i(128, 128) if enemy.id == "ironRamBoss" else Vector2i(64, 64)
		inspectSpriteAsset(runner, enemy.spriteSheetPath, true, expectedEnemySize)
	inspectSpriteAsset(runner, "res://assets/sprites/enemies/summonImp.png", true, Vector2i(64, 64))
	inspectSpriteAsset(runner, "res://assets/sprites/enemies/summonGolem.png", true, Vector2i(96, 96))

	# World Props & Terrain Tiles (5)
	inspectSpriteAsset(runner, "res://assets/sprites/world/barricade.png", true, Vector2i(64, 64))
	inspectSpriteAsset(runner, "res://assets/sprites/world/rockObstacle.png", true, Vector2i(64, 64))
	inspectSpriteAsset(runner, "res://assets/sprites/world/treeObstacle.png", true, Vector2i(64, 64))
	inspectSpriteAsset(runner, "res://assets/sprites/world/groundTile.png", false, Vector2i(64, 64))
	inspectSpriteAsset(runner, "res://assets/sprites/world/roadTile.png", false, Vector2i(64, 64))

func testSpriteSheetHelperFallback(runner: SceneTree) -> void:
	runner.assertTrue(ResourceLoader.exists(helperScriptPath), "spriteSheetHelper.gd must exist")
	if not ResourceLoader.exists(helperScriptPath):
		return
	var helperScript: Script = load(helperScriptPath)
	runner.assertTrue(helperScript != null, "spriteSheetHelper.gd must load")
	if helperScript == null:
		return

	# Full 4x3 sprite sheet (256x192 for 64x64 frames)
	var sheetTex: ImageTexture = makeSolidTexture(256, 192, Color(0.2, 0.7, 0.4, 1.0))
	runner.assertTrue(bool(helperScript.call("isMultiFrameSheet", sheetTex, Vector2i(64, 64))), "256x192 must be detected as multi-frame sheet")
	var sheetFrames: SpriteFrames = helperScript.call("buildSpriteFrames", sheetTex, Vector2i(64, 64))
	for animName in ["idle", "move", "attack"]:
		runner.assertTrue(sheetFrames.has_animation(animName), "sheet frames must include animation: " + animName)
		runner.assertEq(sheetFrames.get_frame_count(animName), 4, "256x192 sheet must slice 4 frames for: " + animName)

	# Single-frame textures (64x64, 96x96 golem, 128x128 boss, 32x32 odd undersized)
	var singleCases: Array[Array] = [
		["64x64", makeSolidTexture(64, 64, Color(0.8, 0.3, 0.2, 1.0))],
		["96x96", makeSolidTexture(96, 96, Color(0.3, 0.7, 0.8, 1.0))],
		["128x128", makeSolidTexture(128, 128, Color(0.5, 0.5, 0.9, 1.0))],
		["32x32", makeSolidTexture(32, 32, Color(0.9, 0.8, 0.2, 1.0))]
	]
	for pair in singleCases:
		var label: String = str(pair[0])
		var tex: ImageTexture = pair[1]
		runner.assertTrue(not bool(helperScript.call("isMultiFrameSheet", tex, Vector2i(64, 64))), label + " must not be multi-frame sheet")
		var frames: SpriteFrames = helperScript.call("buildSpriteFrames", tex, Vector2i(64, 64))
		for animName in ["idle", "move", "attack"]:
			runner.assertTrue(frames.has_animation(animName), label + " must include animation: " + animName)
			runner.assertTrue(frames.get_frame_count(animName) >= 1, label + " must have >= 1 frame for: " + animName)

	# Null texture safety check
	runner.assertTrue(not bool(helperScript.call("isMultiFrameSheet", null, Vector2i(64, 64))), "null texture must return false for isMultiFrameSheet")
	var nullFrames: SpriteFrames = helperScript.call("buildSpriteFrames", null, Vector2i(64, 64))
	for animName in ["idle", "move", "attack"]:
		runner.assertTrue(nullFrames.has_animation(animName), "null texture must still contain animation: " + animName)
		runner.assertEq(nullFrames.get_frame_count(animName), 0, "null texture must have 0 frames for: " + animName)

func testStatusShaderCompiles(runner: SceneTree) -> void:
	runner.assertTrue(ResourceLoader.exists(shaderResPath), "unitStatusShader.gdshader must exist")
	if not ResourceLoader.exists(shaderResPath):
		return
	var shader: Shader = load(shaderResPath) as Shader
	runner.assertTrue(shader != null, "unitStatusShader.gdshader must load as Shader")
	if shader == null:
		return

	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader
	var params: Dictionary = {
		"hitFlash": 0.75,
		"freezeAmount": 0.50,
		"burnAmount": 0.35,
		"blessingAmount": 0.90
	}
	for paramName in params.keys():
		var targetVal: float = float(params[paramName])
		mat.set_shader_parameter(paramName, targetVal)
		var actualVal: float = float(mat.get_shader_parameter(paramName))
		runner.assertApprox(actualVal, targetVal, 0.001, "shader parameter readback failed for: " + paramName)
