// Modular OOP registry defining all 12 Ironclad Godot MCP tools and routing each call
// across the live Editor bridge (6852), running Game runtime bridge (6853), and Godot 4.7.2 CLI.

import fs from "node:fs";
import path from "node:path";
import { spawn, execFile } from "node:child_process";
import { godotTcpClient } from "./godotTcpClient.mjs";

export class godotToolRegistry {
  constructor(config) {
    this.projectDir = config.projectDir;
    this.repoRoot = config.repoRoot;
    this.godotBin = config.godotBin;
    this.godotConsole = config.godotConsole;
    this.editorPort = config.editorPort;
    this.runtimePort = config.runtimePort;
    this.editorClient = new godotTcpClient("127.0.0.1", config.editorPort, "Ironclad Editor Bridge");
    this.runtimeClient = new godotTcpClient("127.0.0.1", config.runtimePort, "Ironclad Runtime Bridge");
  }

  // --- Tool Schema Catalog (12 Tools) ---

  getToolDefinitions() {
    return [
      {
        name: "godot_get_status",
        description: "Check live connectivity to the Ironclad Godot 4.7.2 Editor Bridge, runtime bridge, and local project/binary paths.",
        inputSchema: { type: "object", properties: {} }
      },
      {
        name: "godot_launch_editor",
        description: "Launch Godot 4.7.2 Editor opened directly to the Ironclad project if it is not already running.",
        inputSchema: { type: "object", properties: {} }
      },
      {
        name: "godot_list_project_files",
        description: "List scenes (.tscn), GDScript files (.gd), resources (.tres), shaders (.gdshader), or assets inside Ironclad/.",
        inputSchema: {
          type: "object",
          properties: {
            subdir: { type: "string", description: "Optional subfolder inside Ironclad (e.g. 'scenes', 'scripts', 'assets')." },
            extension: { type: "string", description: "Optional file extension filter (e.g. '.tscn', '.gd', '.png')." }
          }
        }
      },
      {
        name: "godot_open_scene",
        description: "Open a scene file (e.g. res://scenes/bootCheck.tscn) directly inside the Godot Editor.",
        inputSchema: {
          type: "object",
          properties: {
            scenePath: { type: "string", description: "Godot res:// path to the .tscn file." }
          },
          required: ["scenePath"]
        }
      },
      {
        name: "godot_save_scene",
        description: "Save the currently active scene in the Godot Editor.",
        inputSchema: { type: "object", properties: {} }
      },
      {
        name: "godot_get_editor_scene_tree",
        description: "Read the live open Scene Tree hierarchy directly from the Godot Editor.",
        inputSchema: {
          type: "object",
          properties: {
            maxDepth: { type: "integer", description: "Maximum tree depth to return (1-12, default 5)." }
          }
        }
      },
      {
        name: "godot_inspect_node",
        description: "Read live Inspector properties of a node in the open Godot Editor scene.",
        inputSchema: {
          type: "object",
          properties: {
            nodePath: { type: "string", description: "Relative NodePath from the open scene root ('.' for root)." }
          },
          required: ["nodePath"]
        }
      },
      {
        name: "godot_set_node_property",
        description: "Set a property value on a node in the currently open Godot Editor scene.",
        inputSchema: {
          type: "object",
          properties: {
            nodePath: { type: "string", description: "Relative NodePath from the open scene root." },
            propertyName: { type: "string", description: "Property name to update." },
            value: { description: "New value (string, number, boolean, [x, y] for Vector2, or '#RRGGBB' for Color)." }
          },
          required: ["nodePath", "propertyName", "value"]
        }
      },
      {
        name: "godot_play_scene",
        description: "Start playing the main project (F5) or a specific scene inside the running Godot Editor.",
        inputSchema: {
          type: "object",
          properties: {
            scenePath: { type: "string", description: "Optional res:// path. Omit to run main_scene." }
          }
        }
      },
      {
        name: "godot_stop_scene",
        description: "Stop the currently running playtest inside the Godot Editor.",
        inputSchema: { type: "object", properties: {} }
      },
      {
        name: "godot_capture_screenshot",
        description: "Capture a live PNG screenshot from the running Ironclad game viewport or Godot Editor window and return the image directly.",
        inputSchema: {
          type: "object",
          properties: {
            target: {
              type: "string",
              enum: ["auto", "game", "editor", "editor2d"],
              description: "Where to capture from: 'auto' prefers the running game and falls back to the Editor window."
            },
            fileName: { type: "string", description: "Optional PNG filename stored under Ironclad/.godot/mcp_captures/." }
          }
        }
      },
      {
        name: "godot_build_and_verify",
        description: "Run Pure GDScript headless tests (res://tests/runTests.gd) and optional 10-frame headless scene boot verification.",
        inputSchema: {
          type: "object",
          properties: {
            runTests: { type: "boolean", description: "Run res://tests/runTests.gd headless test suite (default true)." },
            runHeadlessBoot: { type: "boolean", description: "Boot main_scene (or scenePath) in headless mode for 10 frames (default false)." },
            scenePath: { type: "string", description: "Optional res:// scene path for headless boot verification." }
          }
        }
      }
    ];
  }

  // --- Tool Call Dispatcher ---

  async callTool(name, args = {}) {
    try {
      switch (name) {
        case "godot_get_status":
          return this.jsonResult(await this.handleGetStatus());
        case "godot_launch_editor":
          return this.jsonResult(await this.handleLaunchEditor());
        case "godot_list_project_files":
          return this.jsonResult(this.handleListProjectFiles(args));
        case "godot_open_scene":
          return this.jsonResult(await this.editorClient.sendCommand("openScene", { scenePath: args.scenePath }));
        case "godot_save_scene":
          return this.jsonResult(await this.editorClient.sendCommand("saveScene", {}));
        case "godot_get_editor_scene_tree":
          return this.jsonResult(await this.editorClient.sendCommand("getSceneTree", { maxDepth: args.maxDepth ?? 5 }));
        case "godot_inspect_node":
          return this.jsonResult(await this.editorClient.sendCommand("inspectNode", { nodePath: args.nodePath ?? "." }));
        case "godot_set_node_property":
          return this.jsonResult(await this.editorClient.sendCommand("setNodeProperty", {
            nodePath: args.nodePath ?? ".",
            propertyName: args.propertyName,
            value: args.value
          }));
        case "godot_play_scene":
          return this.jsonResult(await this.editorClient.sendCommand("playScene", { scenePath: args.scenePath ?? "" }));
        case "godot_stop_scene":
          return this.jsonResult(await this.editorClient.sendCommand("stopScene", {}));
        case "godot_capture_screenshot":
          return await this.handleCaptureScreenshot(args);
        case "godot_build_and_verify":
          return this.jsonResult(await this.handleBuildAndVerify(args));
        default:
          return this.errorResult(`Unknown tool: ${name}`);
      }
    } catch (err) {
      return this.errorResult(err.message || String(err));
    }
  }

  // --- Tool Handlers ---

  async handleGetStatus() {
    const [editorStatus, runtimeStatus] = await Promise.all([
      this.editorClient.tryPing(800),
      this.runtimeClient.tryPing(800)
    ]);
    return {
      projectDir: this.projectDir,
      projectExists: fs.existsSync(path.join(this.projectDir, "project.godot")),
      godotBin: this.godotBin,
      godotBinExists: fs.existsSync(this.godotBin),
      godotConsole: this.godotConsole,
      godotConsoleExists: fs.existsSync(this.godotConsole),
      editorBridge: editorStatus,
      runtimeBridge: runtimeStatus
    };
  }

  async handleLaunchEditor() {
    const probe = await this.editorClient.tryPing(500);
    if (probe.connected) {
      return { launched: false, alreadyRunning: true, editorBridge: probe };
    }
    if (!fs.existsSync(this.godotBin)) {
      throw new Error(`Godot executable not found at: ${this.godotBin}`);
    }
    const child = spawn(this.godotBin, ["--editor", "--path", this.projectDir], {
      detached: true,
      stdio: "ignore",
      windowsHide: false
    });
    child.unref();
    return {
      launched: true,
      pid: child.pid,
      message: `Launched Godot 4.7.2 Editor. Wait a few seconds for ironcladMcpBridge to initialize on 127.0.0.1:${this.editorPort}.`
    };
  }

  handleListProjectFiles(args) {
    const subdir = typeof args.subdir === "string" ? args.subdir.replace(/^[/\\]+/, "") : "";
    const extension = typeof args.extension === "string" ? args.extension.toLowerCase() : "";
    const rootResolved = path.resolve(this.projectDir);
    const startDir = path.resolve(this.projectDir, subdir);
    const relToRoot = path.relative(rootResolved, startDir);
    if (relToRoot === ".." || relToRoot.startsWith("../") || relToRoot.startsWith("..\\") || path.isAbsolute(relToRoot)) {
      throw new Error("subdir must stay inside the Ironclad project directory.");
    }
    if (!fs.existsSync(startDir)) {
      throw new Error(`Directory not found: ${startDir}`);
    }

    const files = [];
    const skipDirs = new Set([".godot", ".git", "build"]);
    const walk = (dir) => {
      for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        if (entry.isDirectory()) {
          if (!skipDirs.has(entry.name)) walk(path.join(dir, entry.name));
        } else {
          if (extension && !entry.name.toLowerCase().endsWith(extension)) continue;
          const rel = path.relative(rootResolved, path.join(dir, entry.name)).replace(/\\/g, "/");
          files.push(`res://${rel}`);
        }
      }
    };
    walk(startDir);
    files.sort();
    return { count: files.length, files };
  }

  async handleCaptureScreenshot(args) {
    const target = args.target || "auto";
    const safeName = (args.fileName || `capture_${Date.now()}.png`).replace(/[^a-zA-Z0-9._-]/g, "_");
    const finalName = safeName.endsWith(".png") ? safeName : `${safeName}.png`;
    const captureDir = path.join(this.projectDir, ".godot", "mcp_captures");
    fs.mkdirSync(captureDir, { recursive: true });
    const outputPath = path.join(captureDir, finalName);

    let captureMeta = null;
    if (target === "game") {
      captureMeta = await this.runtimeClient.sendCommand("capture_screenshot", { outputPath }, 5000);
    } else if (target === "editor" || target === "editor2d") {
      const mode = target === "editor2d" ? "viewport2d" : "window";
      captureMeta = await this.editorClient.sendCommand("captureEditorScreenshot", { outputPath, mode }, 5000);
    } else {
      const runtimeProbe = await this.runtimeClient.tryPing(600);
      if (runtimeProbe.connected) {
        captureMeta = await this.runtimeClient.sendCommand("capture_screenshot", { outputPath }, 5000);
      } else {
        captureMeta = await this.editorClient.sendCommand("captureEditorScreenshot", { outputPath, mode: "window" }, 5000);
      }
    }

    const pngBytes = fs.readFileSync(captureMeta.savedPath);
    return {
      content: [
        { type: "text", text: JSON.stringify(captureMeta, null, 2) },
        { type: "image", data: pngBytes.toString("base64"), mimeType: "image/png" }
      ]
    };
  }

  async handleBuildAndVerify(args) {
    const runTests = args.runTests !== false;
    const runHeadlessBoot = args.runHeadlessBoot === true;
    const report = {};

    if (!fs.existsSync(this.godotConsole)) {
      throw new Error(`Godot console binary not found at: ${this.godotConsole}`);
    }

    if (runTests) {
      report.tests = await this.execProcess(
        this.godotConsole,
        ["--headless", "--path", this.projectDir, "--script", "res://tests/runTests.gd"],
        this.repoRoot,
        60000
      );
    }

    if (runHeadlessBoot) {
      const bootArgs = ["--headless", "--path", this.projectDir, "--quit-after", "10"];
      if (typeof args.scenePath === "string" && args.scenePath.trim().length > 0) {
        bootArgs.push(args.scenePath.trim());
      }
      report.headlessBoot = await this.execProcess(this.godotConsole, bootArgs, this.repoRoot, 60000);
    }

    return report;
  }

  // --- Subprocess & MCP Formatting Helpers ---

  execProcess(cmd, args, cwd, timeoutMs) {
    return new Promise((resolve) => {
      execFile(cmd, args, { cwd, timeout: timeoutMs, windowsHide: true }, (err, stdout, stderr) => {
        resolve({
          exitCode: err ? (typeof err.code === "number" ? err.code : 1) : 0,
          stdout: (stdout || "").trim(),
          stderr: (stderr || "").trim()
        });
      });
    });
  }

  jsonResult(data) {
    return {
      content: [{ type: "text", text: JSON.stringify(data, null, 2) }]
    };
  }

  errorResult(message) {
    return {
      isError: true,
      content: [{ type: "text", text: message }]
    };
  }
}
