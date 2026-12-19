extends Node

# Debug-only local loopback TCP bridge (127.0.0.1:6853) inside the running Ironclad game.
# Lets ironcladGodotMcp capture live viewport screenshots and inspect runtime state.
# Never activates in release builds (guarded by OS.is_debug_build()).

const listenHost: String = "127.0.0.1"
const listenPort: int = 6853

var tcpServer: TCPServer = null
var activePeers: Array[StreamPeerTCP] = []
var peerBuffers: Dictionary = {}

# --- Node Lifecycle ---

func _ready() -> void:
	# Keep processing network requests while SceneTree is paused (pause menu, victory/defeat overlays).
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not OS.is_debug_build():
		set_process(false)
		return

	tcpServer = TCPServer.new()
	var errCode: Error = tcpServer.listen(listenPort, listenHost)
	if errCode != OK:
		tcpServer = null
		set_process(false)

func _exit_tree() -> void:
	for peer in activePeers:
		if peer != null:
			peer.disconnect_from_host()
	activePeers.clear()
	peerBuffers.clear()
	if tcpServer != null:
		tcpServer.stop()
		tcpServer = null

# --- TCP Polling Loop ---

func _process(_delta: float) -> void:
	if tcpServer == null or not tcpServer.is_listening():
		return

	while tcpServer.is_connection_available():
		var incoming: StreamPeerTCP = tcpServer.take_connection()
		if incoming != null:
			incoming.set_no_delay(true)
			activePeers.append(incoming)
			peerBuffers[incoming.get_instance_id()] = ""

	for i in range(activePeers.size() - 1, -1, -1):
		var peer: StreamPeerTCP = activePeers[i]
		peer.poll()
		var status: int = peer.get_status()
		if status == StreamPeerTCP.STATUS_ERROR or status == StreamPeerTCP.STATUS_NONE:
			peerBuffers.erase(peer.get_instance_id())
			activePeers.remove_at(i)
			continue
		if status != StreamPeerTCP.STATUS_CONNECTED:
			continue

		var availableBytes: int = peer.get_available_bytes()
		if availableBytes <= 0:
			continue

		var chunk: String = peer.get_utf8_string(availableBytes)
		var key: int = peer.get_instance_id()
		var buffer: String = str(peerBuffers.get(key, "")) + chunk

		while buffer.find("\n") != -1:
			var nlIdx: int = buffer.find("\n")
			var rawLine: String = buffer.substr(0, nlIdx).strip_edges()
			buffer = buffer.substr(nlIdx + 1)
			if rawLine.is_empty():
				continue
			handleRequestLine(peer, rawLine)

		peerBuffers[key] = buffer

# --- JSON-Line Command Router ---

func handleRequestLine(peer: StreamPeerTCP, rawLine: String) -> void:
	var parsed: Variant = JSON.parse_string(rawLine)
	if not (parsed is Dictionary):
		sendJson(peer, {"id": null, "ok": false, "error": "Invalid JSON payload"})
		return

	var req: Dictionary = parsed
	var reqId: Variant = req.get("id", null)
	var methodName: String = str(req.get("method", ""))
	var params: Dictionary = req.get("params", {}) if (req.get("params") is Dictionary) else {}

	var response: Dictionary = dispatchMethod(methodName, params)
	response["id"] = reqId
	sendJson(peer, response)

func dispatchMethod(methodName: String, params: Dictionary) -> Dictionary:
	match methodName:
		"ping":
			return handlePing()
		"get_runtime_state", "getRuntimeState":
			return handleGetRuntimeState()
		"capture_screenshot", "captureGameScreenshot":
			return handleCaptureScreenshot(params)
		"get_runtime_scene_tree", "getRuntimeSceneTree":
			return handleGetRuntimeSceneTree(params)
		_:
			return errResult("Unknown runtime command: " + methodName)

# --- Runtime Telemetry & Screenshot Handlers ---

func handlePing() -> Dictionary:
	var currentScene: Node = get_tree().current_scene
	return okResult({
		"bridge": "godotRuntime",
		"scenePath": currentScene.scene_file_path if currentScene != null else "",
		"fps": Engine.get_frames_per_second(),
		"displayDriver": DisplayServer.get_name()
	})

func handleGetRuntimeState() -> Dictionary:
	var tree: SceneTree = get_tree()
	var currentScene: Node = tree.current_scene
	var state: Dictionary = {
		"scenePath": currentScene.scene_file_path if currentScene != null else "",
		"sceneName": str(currentScene.name) if currentScene != null else "",
		"paused": tree.paused,
		"fps": Engine.get_frames_per_second(),
		"frameCount": Engine.get_process_frames(),
		"treeNodeCount": tree.get_node_count(),
		"displayDriver": DisplayServer.get_name()
	}
	# Hook for battleScene/fortressHud telemetry once Tasks 7-10 are loaded.
	if currentScene != null and currentScene.has_method("getRuntimeTelemetry"):
		state["sceneTelemetry"] = currentScene.call("getRuntimeTelemetry")
	return okResult(state)

func handleGetRuntimeSceneTree(params: Dictionary) -> Dictionary:
	var rootNode: Node = get_tree().current_scene
	if rootNode == null:
		return errResult("No active runtime scene.")
	var maxDepth: int = clampi(int(params.get("maxDepth", 4)), 1, 10)
	return okResult({
		"rootName": str(rootNode.name),
		"tree": serializeNode(rootNode, 0, maxDepth)
	})

func handleCaptureScreenshot(params: Dictionary) -> Dictionary:
	var outputPath: String = str(params.get("outputPath", ""))
	if outputPath.is_empty():
		outputPath = ProjectSettings.globalize_path("res://.godot/mcp_captures/gameCapture.png")

	var vp: Viewport = get_viewport()
	if vp == null or vp.get_texture() == null:
		return errResult("Game viewport texture unavailable (running headless or uninitialized).")

	var img: Image = vp.get_texture().get_image()
	if img == null or img.is_empty():
		return errResult("Game viewport image unavailable (window may be minimized or running headless).")

	var dirPath: String = outputPath.get_base_dir()
	DirAccess.make_dir_recursive_absolute(dirPath)
	var saveErr: Error = img.save_png(outputPath)
	if saveErr != OK:
		return errResult("Failed to save game screenshot PNG (Error " + str(saveErr) + "): " + outputPath)

	var currentScene: Node = get_tree().current_scene
	return okResult({
		"savedPath": outputPath,
		"width": img.get_width(),
		"height": img.get_height(),
		"scenePath": currentScene.scene_file_path if currentScene != null else ""
	})

# --- Helpers ---

func serializeNode(node: Node, depth: int, maxDepth: int) -> Dictionary:
	var entry: Dictionary = {
		"name": str(node.name),
		"type": node.get_class()
	}
	if node is Node2D:
		var n2d: Node2D = node
		entry["position"] = [n2d.position.x, n2d.position.y]
	if depth < maxDepth and node.get_child_count() > 0:
		var kids: Array = []
		for child in node.get_children():
			kids.append(serializeNode(child, depth + 1, maxDepth))
		entry["children"] = kids
	else:
		entry["childCount"] = node.get_child_count()
	return entry

func sendJson(peer: StreamPeerTCP, payload: Dictionary) -> void:
	var wireText: String = JSON.stringify(payload) + "\n"
	peer.put_data(wireText.to_utf8_buffer())

func okResult(data: Dictionary) -> Dictionary:
	return {"ok": true, "data": data}

func errResult(message: String) -> Dictionary:
	return {"ok": false, "error": message}
