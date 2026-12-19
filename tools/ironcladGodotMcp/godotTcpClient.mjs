// Lightweight local loopback TCP JSON-line client communicating with the Godot EditorPlugin
// (127.0.0.1:6852) and Ironclad debug runtime bridge (127.0.0.1:6853).

import net from "node:net";

export class godotTcpClient {
  constructor(host, port, label) {
    this.host = host;
    this.port = port;
    this.label = label;
    this.nextRequestId = 1;
  }

  // Sends one newline-delimited JSON request and resolves with the parsed response payload
  sendCommand(method, params = {}, timeoutMs = 4000) {
    return new Promise((resolve, reject) => {
      const reqId = this.nextRequestId++;
      const socket = net.createConnection({ host: this.host, port: this.port });
      let buffer = "";
      let settled = false;

      const finish = (err, result) => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        socket.destroy();
        if (err) reject(err);
        else resolve(result);
      };

      const timer = setTimeout(() => {
        finish(new Error(`${this.label} timed out after ${timeoutMs}ms on ${this.host}:${this.port}`));
      }, timeoutMs);

      socket.on("connect", () => {
        const line = JSON.stringify({ id: reqId, method, params }) + "\n";
        socket.write(line, "utf8");
      });

      socket.on("data", (chunk) => {
        buffer += chunk.toString("utf8");
        const nlIdx = buffer.indexOf("\n");
        if (nlIdx === -1) return;
        const rawLine = buffer.slice(0, nlIdx).trim();
        try {
          const parsed = JSON.parse(rawLine);
          if (!parsed.ok) {
            finish(new Error(parsed.error || `${this.label} returned failure for ${method}`));
          } else {
            finish(null, parsed.data ?? {});
          }
        } catch (parseErr) {
          finish(new Error(`Invalid JSON from ${this.label}: ${parseErr.message}`));
        }
      });

      socket.on("error", (err) => {
        if (err.code === "ECONNREFUSED") {
          finish(new Error(`${this.label} is not reachable on ${this.host}:${this.port}. Is Godot open?`));
        } else {
          finish(err);
        }
      });

      socket.on("close", () => {
        if (!settled) {
          finish(new Error(`${this.label} closed connection before sending a response.`));
        }
      });
    });
  }

  // Quick non-throwing connectivity probe used by godot_get_status
  async tryPing(timeoutMs = 800) {
    try {
      const data = await this.sendCommand("ping", {}, timeoutMs);
      return { connected: true, port: this.port, ...data };
    } catch (err) {
      return { connected: false, port: this.port, reason: err.message };
    }
  }
}
