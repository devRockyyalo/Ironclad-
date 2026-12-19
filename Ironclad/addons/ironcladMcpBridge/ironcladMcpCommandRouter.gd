@tool
class_name ironcladMcpCommandRouter
extends RefCounted

# Modular OOP command router executing EditorInterface actions requested by ironcladGodotMcp.

func executeCommand(methodName: String, params: Dictionary) -> Dictionary:
	match methodName:
		"ping":
			return okResult({
				"bridge": "godotEditor",
				"godotVersion": Engine.get_version_info().get("string", "unknown"),
				"isPlaying": EditorInterface.is_playing_scene(),
				"openScene": getOpenScenePath()
			})
		"getSceneTree":
			return handleGetSceneTree(params)
		"openScene":
			return handleOpenScene(params)
		"saveScene":
			return handleSaveScene()
		"inspectNode":
			return handleInspectNode(params)
		"setNodeProperty":
			return handleSetNodeProperty(params)
		"playScene":
			return handlePlayScene(params)
		"stopScene":
			return handleStopScene()
		"captureEditorScreenshot":
			return handleCaptureScreenshot(params)
		_:
			return errResult("Unknown editor command: " + methodName)

# --- 1. Scene Tree & Navigation Commands ---

func handleGetSceneTree(params: Dictionary) -> Dictionary:
	var rootNode: Node = EditorInterface.get_edited_scene_root()
	if rootNode == null:
		return okResult({
			"hasOpenScene": false,
			"scenePath": "",
			"tree": null
		})
	var maxDepth: int = clampi(int(params.get("maxDepth", 5)), 1, 12)
	return okResult({
		"hasOpenScene": true,
		"scenePath": rootNode.scene_file_path,
		"tree": serializeNode(rootNode, 0, maxDepth)
	})

func handleOpenScene(params: Dictionary) -> Dictionary:
	var scenePath: String = str(params.get("scenePath", ""))
	if scenePath.is_empty():
		return errResult("Missing required parameter: scenePath")
	if not ResourceLoader.exists(scenePath):
		return errResult("Scene not found: " + scenePath)
	EditorInterface.open_scene_from_path(scenePath)
	return okResult({
		"opened": true,
		"scenePath": scenePath
	})

func handleSaveScene() -> Dictionary:
	var errCode: Error = EditorInterface.save_scene()
	if errCode != OK:
		return errResult("Failed to save scene (Error " + str(errCode) + ")")
	return okResult({
		"saved": true,
		"scenePath": getOpenScenePath()
	})

# --- 2. Live Node Inspector & Property Editing Commands ---

func handleInspectNode(params: Dictionary) -> Dictionary:
	var rootNode: Node = EditorInterface.get_edited_scene_root()
	if rootNode == null:
		return errResult("No open scene in Godot Editor.")
	var nodePathStr: String = str(params.get("nodePath", "."))
	var target: Node = rootNode if (nodePathStr.is_empty() or nodePathStr == ".") else rootNode.get_node_or_null(NodePath(nodePathStr))
	if target == null:
		return errResult("Node not found: " + nodePathStr)

	var props: Dictionary = {}
	for propInfo in target.get_property_list():
		var usage: int = int(propInfo.get("usage", 0))
		if (usage & PROPERTY_USAGE_EDITOR) == 0:
			continue
		var propName: String = str(propInfo.get("name", ""))
		if propName.is_empty() or propName.begins_with("_"):
			continue
		props[propName] = toJsonSafe(target.get(propName))

	return okResult({
		"name": str(target.name),
		"type": target.get_class(),
		"path": str(rootNode.get_path_to(target)),
		"properties": props
	})

func handleSetNodeProperty(params: Dictionary) -> Dictionary:
	var rootNode: Node = EditorInterface.get_edited_scene_root()
	if rootNode == null:
		return errResult("No open scene in Godot Editor.")
	var nodePathStr: String = str(params.get("nodePath", "."))
	var propName: String = str(params.get("propertyName", ""))
	if propName.is_empty():
		return errResult("Missing required parameter: propertyName")

	var target: Node = rootNode if (nodePathStr.is_empty() or nodePathStr == ".") else rootNode.get_node_or_null(NodePath(nodePathStr))
	if target == null:
		return errResult("Node not found: " + nodePathStr)

	var declaredType: int = findPropertyType(target, propName)
	if declaredType < 0:
		return errResult("Property not found on " + target.get_class() + ": " + propName)

	var currentVal: Variant = target.get(propName)
	var targetType: int = declaredType if declaredType != TYPE_NIL else typeof(currentVal)
	var coercedVal: Variant = coerceValue(params.get("value"), targetType)
	target.set(propName, coercedVal)
	EditorInterface.mark_scene_as_unsaved()
	return okResult({
		"updated": true,
		"nodePath": str(rootNode.get_path_to(target)),
		"propertyName": propName,
		"newValue": toJsonSafe(target.get(propName))
	})

# --- 3. Playtest & Screenshot Capture Commands ---

func handlePlayScene(params: Dictionary) -> Dictionary:
	var scenePath: String = str(params.get("scenePath", ""))
	if scenePath.is_empty():
		EditorInterface.play_main_scene()
		return okResult({"playing": true, "mode": "mainScene"})
	if not ResourceLoader.exists(scenePath):
		return errResult("Scene not found: " + scenePath)
	EditorInterface.play_custom_scene(scenePath)
	return okResult({"playing": true, "mode": "customScene", "scenePath": scenePath})

func handleStopScene() -> Dictionary:
	EditorInterface.stop_playing_scene()
	return okResult({"stopped": true})

func handleCaptureScreenshot(params: Dictionary) -> Dictionary:
	var outputPath: String = str(params.get("outputPath", ""))
	if outputPath.is_empty():
		outputPath = ProjectSettings.globalize_path("res://.godot/mcp_captures/editorCapture.png")

	var mode: String = str(params.get("mode", "window"))
	var vp: Viewport = null
	if mode == "viewport2d":
		vp = EditorInterface.get_editor_viewport_2d()
	if vp == null:
		var baseCtrl: Control = EditorInterface.get_base_control()
		if baseCtrl != null:
			vp = baseCtrl.get_viewport()
	if vp == null or vp.get_texture() == null:
		return errResult("Could not access active Godot Editor viewport texture.")

	var img: Image = vp.get_texture().get_image()
	if img == null or img.is_empty():
		return errResult("Captured editor image was empty.")

	var dirPath: String = outputPath.get_base_dir()
	DirAccess.make_dir_recursive_absolute(dirPath)
	var saveErr: Error = img.save_png(outputPath)
	if saveErr != OK:
		return errResult("Failed to write PNG (Error " + str(saveErr) + "): " + outputPath)

	return okResult({
		"savedPath": outputPath,
		"width": img.get_width(),
		"height": img.get_height(),
		"mode": mode
	})

# --- 4. Serialization & Value Coercion Helpers ---

func serializeNode(node: Node, depth: int, maxDepth: int) -> Dictionary:
	var entry: Dictionary = {
		"name": str(node.name),
		"type": node.get_class()
	}
	var scr: Script = node.get_script()
	if scr != null:
		entry["script"] = scr.resource_path
	if node is Node2D:
		var n2d: Node2D = node
		entry["position"] = [n2d.position.x, n2d.position.y]
	elif node is Control:
		var ctrl: Control = node
		entry["position"] = [ctrl.position.x, ctrl.position.y]
		entry["size"] = [ctrl.size.x, ctrl.size.y]

	if depth < maxDepth and node.get_child_count() > 0:
		var kids: Array = []
		for child in node.get_children():
			kids.append(serializeNode(child, depth + 1, maxDepth))
		entry["children"] = kids
	else:
		entry["childCount"] = node.get_child_count()
	return entry

# Returns the declared Variant type for propName on target, or -1 if no such property exists.
func findPropertyType(target: Node, propName: String) -> int:
	for propInfo in target.get_property_list():
		if str(propInfo.get("name", "")) == propName:
			return int(propInfo.get("type", TYPE_NIL))
	return -1

func coerceValue(rawVal: Variant, targetType: int) -> Variant:
	match targetType:
		TYPE_BOOL:
			return bool(rawVal)
		TYPE_INT:
			return int(rawVal)
		TYPE_FLOAT:
			return float(rawVal)
		TYPE_STRING:
			return str(rawVal)
		TYPE_VECTOR2:
			if rawVal is Array and rawVal.size() >= 2:
				return Vector2(float(rawVal[0]), float(rawVal[1]))
			if rawVal is Dictionary:
				return Vector2(float(rawVal.get("x", 0.0)), float(rawVal.get("y", 0.0)))
		TYPE_VECTOR2I:
			if rawVal is Array and rawVal.size() >= 2:
				return Vector2i(int(rawVal[0]), int(rawVal[1]))
			if rawVal is Dictionary:
				return Vector2i(int(rawVal.get("x", 0)), int(rawVal.get("y", 0)))
		TYPE_COLOR:
			if rawVal is String:
				return Color(rawVal)
	return rawVal

func toJsonSafe(val: Variant) -> Variant:
	match typeof(val):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return val
		TYPE_VECTOR2:
			var v2: Vector2 = val
			return {"x": v2.x, "y": v2.y}
		TYPE_VECTOR2I:
			var v2i: Vector2i = val
			return {"x": v2i.x, "y": v2i.y}
		TYPE_COLOR:
			var col: Color = val
			return "#" + col.to_html(true)
		TYPE_OBJECT:
			if val == null:
				return null
			if val is Resource:
				var res: Resource = val
				return res.resource_path if not res.resource_path.is_empty() else res.get_class()
			return str(val)
		_:
			return str(val)

func getOpenScenePath() -> String:
	var rootNode: Node = EditorInterface.get_edited_scene_root()
	return rootNode.scene_file_path if rootNode != null else ""

func okResult(data: Dictionary) -> Dictionary:
	return {"ok": true, "data": data}

func errResult(message: String) -> Dictionary:
	return {"ok": false, "error": message}
