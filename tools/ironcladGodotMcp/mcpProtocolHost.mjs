// Zero-dependency MCP Stdio JSON-RPC 2.0 server host compatible with Antigravity MCP clients.
// Strictly writes newline-delimited JSON-RPC frames to stdout and diagnostics to stderr.

export class mcpProtocolHost {
  constructor(toolRegistry, serverInfo) {
    this.toolRegistry = toolRegistry;
    this.serverInfo = serverInfo;
    this.stdinBuffer = "";
  }

  // Begins listening on stdin for newline-delimited JSON-RPC frames
  start() {
    process.stdin.setEncoding("utf8");
    process.stdin.on("data", (chunk) => this.onStdinChunk(chunk));
    process.stdin.on("end", () => process.exit(0));
    process.stdin.resume();
  }

  onStdinChunk(chunk) {
    this.stdinBuffer += chunk;
    let nlIdx;
    while ((nlIdx = this.stdinBuffer.indexOf("\n")) !== -1) {
      const rawLine = this.stdinBuffer.slice(0, nlIdx).trim();
      this.stdinBuffer = this.stdinBuffer.slice(nlIdx + 1);
      if (!rawLine) continue;
      this.handleRawMessage(rawLine);
    }
  }

  // Dispatches standard MCP lifecycle and tool RPC requests
  async handleRawMessage(rawLine) {
    let msg;
    try {
      msg = JSON.parse(rawLine);
    } catch (err) {
      this.sendError(null, -32700, `Parse error: ${err.message}`);
      return;
    }

    const { id, method, params } = msg;
    const isNotification = id === undefined || id === null;

    try {
      switch (method) {
        case "initialize": {
          const requestedVersion = params?.protocolVersion || "2024-11-05";
          this.sendResult(id, {
            protocolVersion: requestedVersion,
            capabilities: {
              tools: { listChanged: false }
            },
            serverInfo: this.serverInfo
          });
          return;
        }
        case "notifications/initialized":
        case "notifications/cancelled":
          return;
        case "ping":
          this.sendResult(id, {});
          return;
        case "tools/list":
          this.sendResult(id, { tools: this.toolRegistry.getToolDefinitions() });
          return;
        case "tools/call": {
          const toolName = params?.name || "";
          const toolArgs = params?.arguments || {};
          const outcome = await this.toolRegistry.callTool(toolName, toolArgs);
          this.sendResult(id, outcome);
          return;
        }
        case "resources/list":
          this.sendResult(id, { resources: [] });
          return;
        case "prompts/list":
          this.sendResult(id, { prompts: [] });
          return;
        default:
          if (!isNotification) {
            this.sendError(id, -32601, `Method not found: ${method}`);
          }
      }
    } catch (err) {
      if (!isNotification) {
        this.sendError(id, -32603, err.message || String(err));
      }
    }
  }

  sendResult(id, result) {
    const frame = JSON.stringify({ jsonrpc: "2.0", id, result }) + "\n";
    process.stdout.write(frame, "utf8");
  }

  sendError(id, code, message) {
    const frame = JSON.stringify({ jsonrpc: "2.0", id, error: { code, message } }) + "\n";
    process.stdout.write(frame, "utf8");
  }
}
