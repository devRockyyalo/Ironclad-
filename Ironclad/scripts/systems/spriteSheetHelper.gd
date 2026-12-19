class_name spriteSheetHelper
extends RefCounted

# Shared sprite loading and SpriteFrames builder for Ironclad Build 1.
# Handles both 4x3 multi-frame sheets and single-frame/odd-sized sprites safely.

const animationRows: Array[Dictionary] = [
	{"name": "idle", "row": 0, "fps": 6.0, "loop": true},
	{"name": "move", "row": 1, "fps": 8.0, "loop": true},
	{"name": "attack", "row": 2, "fps": 10.0, "loop": false}
]

const sheetCols: int = 4
const sheetRows: int = 3

# Loads a Texture2D from res:// with a safe disk-image fallback if unimported.
static func loadSpriteTexture(spritePath: String) -> Texture2D:
	if spritePath.is_empty():
		return null

	if ResourceLoader.exists(spritePath):
		var loaded: Resource = ResourceLoader.load(spritePath)
		if loaded is Texture2D:
			return loaded as Texture2D

	var absPath: String = ProjectSettings.globalize_path(spritePath)
	if not FileAccess.file_exists(absPath):
		return null

	var img: Image = Image.load_from_file(absPath)
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)

# Returns true only when texture holds at least a full 4x3 grid of frameSize cells.
static func isMultiFrameSheet(texture: Texture2D, frameSize := Vector2i(64, 64)) -> bool:
	if texture == null or frameSize.x <= 0 or frameSize.y <= 0:
		return false
	return texture.get_width() >= frameSize.x * sheetCols and texture.get_height() >= frameSize.y * sheetRows

# Builds idle/move/attack SpriteFrames from a 4x3 sheet or safely wraps single/odd textures.
static func buildSpriteFrames(texture: Texture2D, frameSize := Vector2i(64, 64)) -> SpriteFrames:
	var frames: SpriteFrames = SpriteFrames.new()
	if frames.has_animation("default"):
		frames.remove_animation("default")

	# Always create all 3 standard animations even if texture is null.
	for cfg in animationRows:
		var animName: String = str(cfg.name)
		frames.add_animation(animName)
		frames.set_animation_speed(animName, float(cfg.fps))
		frames.set_animation_loop(animName, bool(cfg.loop))

	if texture == null:
		return frames

	if isMultiFrameSheet(texture, frameSize):
		for cfg in animationRows:
			var animName: String = str(cfg.name)
			var rowIndex: int = int(cfg.row)
			for colIndex in range(sheetCols):
				var atlas: AtlasTexture = AtlasTexture.new()
				atlas.atlas = texture
				atlas.region = Rect2(
					float(colIndex * frameSize.x),
					float(rowIndex * frameSize.y),
					float(frameSize.x),
					float(frameSize.y)
				)
				frames.add_frame(animName, atlas)
	else:
		# Single-frame (64x64, 96x96, 128x128) or odd undersized sprite fallback.
		for cfg in animationRows:
			var animName: String = str(cfg.name)
			frames.add_frame(animName, texture)

	return frames
