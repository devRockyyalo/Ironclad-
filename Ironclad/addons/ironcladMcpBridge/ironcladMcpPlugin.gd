@tool
extends EditorPlugin

# Local loopback TCP server (127.0.0.1:6852) bridging Godot 4.7.2 Editor to ironcladGodotMcp.

const listenHost: String = "127.0.0.1"
const listenPort: int = 6852
const commandRouterScript: Script = preload("res://addons/ironcladMcpBridge/ironcladMcpCommandRouter.gd")

var tcpServer: TCPServer = null
var activePeers: Array[StreamPeerTCP] = []
var peerBuffers: Dictionary = {}
var commandRouter: RefCounted = null

# --- Plugin Lifecycle ---

func _enter_tree() -> void:
	commandRouter = commandRouterScript.new()
	tcpServer = TCPServer.new()
	var errCode: Error = tcpServer.listen(listenPort, listenHost)
	if errCode == OK:
		print("[ironcladMcpBridge] Listening on ", listenHost, ":", listenPort)
	else:
		push_warning("[ironcladMcpBridge] Could not bind port " + str(listenPort) + " (Error " + str(errCode) + ")")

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

	# Accept any new local MCP connections
	while tcpServer.is_connection_available():
		var incoming: StreamPeerTCP = tcpServer.take_connection()
		if incoming != null:
			incoming.set_no_delay(true)
			activePeers.append(incoming)
			peerBuffers[incoming.get_instance_id()] = ""

	# Poll and process newline-delimited JSON requests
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

# --- JSON-Line Request Dispatch ---

func handleRequestLine(peer: StreamPeerTCP, rawLine: String) -> void:
	var parsed: Variant = JSON.parse_string(rawLine)
	if not (parsed is Dictionary):
		sendJson(peer, {"id": null, "ok": false, "error": "Invalid JSON payload"})
		return

	var req: Dictionary = parsed
	var reqId: Variant = req.get("id", null)
	var methodName: String = str(req.get("method", ""))
	var params: Dictionary = req.get("params", {}) if (req.get("params") is Dictionary) else {}

	var response: Dictionary = commandRouter.executeCommand(methodName, params)
	response["id"] = reqId
	sendJson(peer, response)

func sendJson(peer: StreamPeerTCP, payload: Dictionary) -> void:
	var wireText: String = JSON.stringify(payload) + "\n"
	peer.put_data(wireText.to_utf8_buffer())
