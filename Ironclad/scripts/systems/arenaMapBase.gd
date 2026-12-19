class_name arenaMapBase
extends Node2D

# Reusable battle map base providing NavigationRegion2D baking, walkability/deploy clamping,
# scenic tiled terrain extending beyond 1600x900 for ultra-wide 20:9 Android displays, and obstacles.

const groundTilePath: String = "res://assets/sprites/world/groundTile.png"
const roadTilePath: String = "res://assets/sprites/world/roadTile.png"
const rockObstaclePath: String = "res://assets/sprites/world/rockObstacle.png"
const treeObstaclePath: String = "res://assets/sprites/world/treeObstacle.png"

const scenicBounds: Rect2 = Rect2(-320.0, -180.0, 2240.0, 1260.0)
const tileSize: float = 64.0
const navObstacleMargin: float = 18.0

# --- Exported Map Layout Data ---
@export var mapId: String = ""
@export var fortressSpawnPos: Vector2 = Vector2(800.0, 395.0)
@export var arenaRect: Rect2 = Rect2(0.0, 0.0, 1600.0, 900.0)
@export var obstacleRects: Array[Rect2] = []
@export var obstacleKinds: Array[String] = []
@export var barricadePositions: Array[Vector2] = []
@export var roadRects: Array[Rect2] = []

# --- Runtime References & Cached Textures ---
var navRegion: NavigationRegion2D = null
var groundTexture: Texture2D = null
var roadTexture: Texture2D = null
var rockTexture: Texture2D = null
var treeTexture: Texture2D = null

# --- Lifecycle & Navigation Baking ---

func _ready() -> void:
	loadTerrainTextures()
	ensureNavRegion()
	rebuildNavigation()
	queue_redraw()

func loadTerrainTextures() -> void:
	if groundTexture == null:
		groundTexture = spriteSheetHelper.loadSpriteTexture(groundTilePath)
	if roadTexture == null:
		roadTexture = spriteSheetHelper.loadSpriteTexture(roadTilePath)
	if rockTexture == null:
		rockTexture = spriteSheetHelper.loadSpriteTexture(rockObstaclePath)
	if treeTexture == null:
		treeTexture = spriteSheetHelper.loadSpriteTexture(treeObstaclePath)

func ensureNavRegion() -> NavigationRegion2D:
	if navRegion == null or not is_instance_valid(navRegion):
		var existing: Node = get_node_or_null("navRegion")
		if existing is NavigationRegion2D:
			navRegion = existing
		else:
			navRegion = NavigationRegion2D.new()
			navRegion.name = "navRegion"
			add_child(navRegion)
	return navRegion

# Bakes a clean NavigationPolygon covering arenaRect minus obstacleRects expanded by 18px.
func rebuildNavigation() -> void:
	var region: NavigationRegion2D = ensureNavRegion()
	var navPoly: NavigationPolygon = NavigationPolygon.new()
	navPoly.agent_radius = 0.0

	var srcGeo: NavigationMeshSourceGeometryData2D = NavigationMeshSourceGeometryData2D.new()
	var outerOutline: PackedVector2Array = PackedVector2Array([
		arenaRect.position,
		Vector2(arenaRect.end.x, arenaRect.position.y),
		arenaRect.end,
		Vector2(arenaRect.position.x, arenaRect.end.y)
	])
	srcGeo.add_traversable_outline(outerOutline)

	var innerSafe: Rect2 = arenaRect.grow(-2.0)
	for rect in obstacleRects:
		var expanded: Rect2 = rect.grow(navObstacleMargin).intersection(innerSafe)
		if expanded.size.x <= 2.0 or expanded.size.y <= 2.0:
			continue
		var holeOutline: PackedVector2Array = PackedVector2Array([
			expanded.position,
			Vector2(expanded.end.x, expanded.position.y),
			expanded.end,
			Vector2(expanded.position.x, expanded.end.y)
		])
		srcGeo.add_obstruction_outline(holeOutline)

	NavigationServer2D.bake_from_source_geometry_data(navPoly, srcGeo)
	region.navigation_polygon = navPoly

# --- Query & Deploy-Zone Clamping API ---

func getBarricadeSpawnPositions() -> Array[Vector2]:
	var copyList: Array[Vector2] = []
	copyList.assign(barricadePositions)
	return copyList

func isPointWalkable(worldPos: Vector2) -> bool:
	if not arenaRect.has_point(worldPos):
		return false
	for rect in obstacleRects:
		if rect.has_point(worldPos):
			return false
	return true

# Keeps a dropped troop/hero rally inside [innerMinRadius, deployRadius] and outside obstacleRects.
func clampToWalkableDeployZone(worldPos: Vector2, center: Vector2, deployRadius: float, innerMinRadius := 82.0) -> Vector2:
	var candidate: Vector2 = clampToRingAndArena(worldPos, center, deployRadius, innerMinRadius)
	if isPointWalkable(candidate):
		return candidate

	# Try pushing straight out past the four edges of the blocking obstacle first.
	var blockingRect: Rect2 = findBlockingObstacle(candidate)
	if blockingRect.size.x > 0.0 and blockingRect.size.y > 0.0:
		var pad: float = 8.0
		var edgeCandidates: Array[Vector2] = [
			Vector2(blockingRect.position.x - pad, candidate.y),
			Vector2(blockingRect.end.x + pad, candidate.y),
			Vector2(candidate.x, blockingRect.position.y - pad),
			Vector2(candidate.x, blockingRect.end.y + pad)
		]
		var bestEdge: Vector2 = candidate
		var bestEdgeDist: float = INF
		var foundEdge: bool = false
		for pt in edgeCandidates:
			if isInsideDeployRing(pt, center, deployRadius, innerMinRadius) and isPointWalkable(pt):
				var d: float = pt.distance_to(worldPos)
				if d < bestEdgeDist:
					bestEdge = pt
					bestEdgeDist = d
					foundEdge = true
		if foundEdge:
			return bestEdge

	# Fallback radial sweep around candidate so corner wedges always resolve cleanly.
	var bestSample: Vector2 = candidate
	var bestSampleDist: float = INF
	var foundSample: bool = false
	for radiusStep in range(12, int(deployRadius * 1.6), 12):
		for angleIdx in range(24):
			var ang: float = float(angleIdx) * TAU / 24.0
			var pt: Vector2 = candidate + Vector2(cos(ang), sin(ang)) * float(radiusStep)
			if isInsideDeployRing(pt, center, deployRadius, innerMinRadius) and isPointWalkable(pt):
				var d: float = pt.distance_to(worldPos)
				if d < bestSampleDist:
					bestSample = pt
					bestSampleDist = d
					foundSample = true
		if foundSample:
			return bestSample

	# Last-resort scan around the deploy ring perimeter.
	var targetRad: float = clampf(worldPos.distance_to(center), innerMinRadius, deployRadius)
	for angleIdx in range(36):
		var ang: float = float(angleIdx) * TAU / 36.0
		var pt: Vector2 = center + Vector2(cos(ang), sin(ang)) * targetRad
		if isPointWalkable(pt):
			return pt

	return center + Vector2(0.0, innerMinRadius)

func clampToRingAndArena(worldPos: Vector2, center: Vector2, deployRadius: float, innerMinRadius: float) -> Vector2:
	var offset: Vector2 = worldPos - center
	var dist: float = offset.length()
	var dir: Vector2 = offset / dist if dist > 0.001 else Vector2.DOWN
	var clampedRad: float = clampf(dist, innerMinRadius, deployRadius)
	var pos: Vector2 = center + dir * clampedRad
	var safeRect: Rect2 = arenaRect.grow(-12.0)
	pos.x = clampf(pos.x, safeRect.position.x, safeRect.end.x)
	pos.y = clampf(pos.y, safeRect.position.y, safeRect.end.y)
	return pos

func isInsideDeployRing(pt: Vector2, center: Vector2, deployRadius: float, innerMinRadius: float) -> bool:
	var dist: float = pt.distance_to(center)
	return dist >= innerMinRadius - 0.05 and dist <= deployRadius + 0.05

func findBlockingObstacle(pt: Vector2) -> Rect2:
	for rect in obstacleRects:
		if rect.has_point(pt):
			return rect
	return Rect2()

# --- Scenic Pixel Terrain & Obstacle Rendering ---

func _draw() -> void:
	loadTerrainTextures()

	# 1. Seamless ground tiling extending well outside 1600x900 for ultra-wide 20:9 displays.
	if groundTexture != null:
		var y: float = scenicBounds.position.y
		while y < scenicBounds.end.y:
			var x: float = scenicBounds.position.x
			while x < scenicBounds.end.x:
				draw_texture_rect(groundTexture, Rect2(x, y, tileSize, tileSize), false)
				x += tileSize
			y += tileSize
	else:
		draw_rect(scenicBounds, Color(0.24, 0.42, 0.22, 1.0))

	# 2. Approach roads clipped cleanly to exact roadRects.
	if roadTexture != null:
		for road in roadRects:
			var ry: float = road.position.y
			while ry < road.end.y:
				var cellH: float = minf(tileSize, road.end.y - ry)
				var rx: float = road.position.x
				while rx < road.end.x:
					var cellW: float = minf(tileSize, road.end.x - rx)
					draw_texture_rect_region(
						roadTexture,
						Rect2(rx, ry, cellW, cellH),
						Rect2(0.0, 0.0, cellW, cellH)
					)
					rx += tileSize
				ry += tileSize
			# Subtle dusty curb line framing each approach road.
			draw_rect(road, Color(0.32, 0.25, 0.16, 0.28), false, 2.0)

	# 3. Rock & tree obstacle clusters stamped across each obstacleRect.
	for i in range(obstacleRects.size()):
		var rect: Rect2 = obstacleRects[i]
		var kind: String = obstacleKinds[i] if i < obstacleKinds.size() else ("tree" if i % 2 == 1 else "rock")
		draw_rect(rect, Color(0.11, 0.17, 0.10, 0.35))
		var tex: Texture2D = treeTexture if kind == "tree" else rockTexture
		if tex != null:
			var stepX: float = 54.0
			var stepY: float = 48.0
			var py: float = rect.position.y + 4.0
			while py < rect.end.y - 8.0:
				var drawH: float = minf(tileSize, rect.end.y - py + 8.0)
				var px: float = rect.position.x + 2.0
				while px < rect.end.x - 8.0:
					var drawW: float = minf(tileSize, rect.end.x - px + 8.0)
					draw_rect(Rect2(px + 8.0, py + drawH - 12.0, maxf(12.0, drawW - 16.0), 8.0), Color(0.06, 0.07, 0.08, 0.34))
					draw_texture_rect(tex, Rect2(px, py - 8.0, drawW, drawH), false)
					px += stepX
				py += stepY

	# 4. Subtle frontier boundary markers indicating the playable 1600x900 spawn border.
	draw_rect(arenaRect, Color(0.90, 0.84, 0.62, 0.14), false, 2.0)
