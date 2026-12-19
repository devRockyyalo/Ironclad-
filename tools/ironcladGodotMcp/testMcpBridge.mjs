// Automated end-to-end verification suite for ironclad-godot-mcp.
// Verifies Stdio JSON-RPC 2.0 handshake, all 12 registered tools, project/binary status,
// mock TCP Editor & Runtime bridge round-trips, PNG screenshot encoding, and optional
// --verify-boot headless Godot test + 10-frame boot verification.

import assert from "node:assert/strict";
import fs from "node:fs";
import net from "node:net";
import path from "node:path";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";

const currentDir = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(currentDir, "..", "..");
const projectDir = path.join(repoRoot, "Ironclad");
const serverScript = path.join(currentDir, "server.mjs");
const verifyBoot = process.argv.includes("--verify-boot");

// Exact 12 MCP tools required for Ironclad Build 1
const expectedToolNames = [
  "godot_get_status",
  "godot_launch_editor",
  "godot_list_project_files",
  "godot_open_scene",
  "godot_save_scene",
  "godot_get_editor_scene_tree",
  "godot_inspect_node",
  "godot_set_node_property",
  "godot_play_scene",
  "godot_stop_scene",
  "godot_capture_screenshot",
  "godot_build_and_verify"
];

// Minimal valid 1x1 PNG buffer for screenshot pipeline testing
const samplePngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==";

// Starts a temporary loopback TCP JSON-line server on an ephemeral port
function startMockBridgeServer(handler) {
  return new Promise((resolve) => {
    const server = net.createServer((socket) => {
      let buf = "";
      socket.on("data", (chunk) => {
        buf += chunk.toString("utf8");
        const nl = buf.indexOf("\n");
        if (nl === -1) return;
        const req = JSON.parse(buf.slice(0, nl));
        const resp = handler(req);
        socket.write(JSON.stringify({ id: req.id, ...resp }) + "\n");
      });
    });
    server.listen(0, "127.0.0.1", () => {
      resolve({ server, port: server.address().port });
    });
  });
}

async function runSuite() {
  // Pre-flight check so TDD RED fails immediately and clearly before scaffolding
  assert.ok(fs.existsSync(serverScript), `Missing MCP server entrypoint: ${serverScript}`);
  assert.ok(fs.existsSync(path.join(projectDir, "project.godot")), `Missing Godot project file: ${path.join(projectDir, "project.godot")}`);

  const mockEditor = await startMockBridgeServer((req) => {
    if (req.method === "ping") {
      return { ok: true, data: { bridge: "godotEditor", openScene: "res://scenes/bootCheck.tscn" } };
    }
    if (req.method === "getSceneTree") {
      return { ok: true, data: { hasOpenScene: true, scenePath: "res://scenes/bootCheck.tscn", tree: { name: "bootCheck", type: "Node2D" } } };
    }
    return { ok: false, error: `Unexpected editor call: ${req.method}` };
  });

  const mockRuntime = await startMockBridgeServer((req) => {
    if (req.method === "ping") {
      return { ok: true, data: { bridge: "godotRuntime", scenePath: "res://scenes/bootCheck.tscn" } };
    }
    if (req.method === "capture_screenshot" || req.method === "captureGameScreenshot") {
      fs.mkdirSync(path.dirname(req.params.outputPath), { recursive: true });
      fs.writeFileSync(req.params.outputPath, Buffer.from(samplePngBase64, "base64"));
      return { ok: true, data: { savedPath: req.params.outputPath, width: 1, height: 1, scenePath: "res://scenes/bootCheck.tscn" } };
    }
    return { ok: false, error: `Unexpected runtime call: ${req.method}` };
  });

  const child = spawn(process.execPath, [serverScript], {
    env: {
      ...process.env,
      IRONCLAD_MCP_EDITOR_PORT: String(mockEditor.port),
      IRONCLAD_MCP_RUNTIME_PORT: String(mockRuntime.port)
    },
    stdio: ["pipe", "pipe", "pipe"]
  });

  const pending = new Map();
  let stdoutBuf = "";
  let stderrBuf = "";

  child.stderr.on("data", (chunk) => {
    stderrBuf += chunk.toString("utf8");
  });

  child.stdout.on("data", (chunk) => {
    stdoutBuf += chunk.toString("utf8");
    let nl;
    while ((nl = stdoutBuf.indexOf("\n")) !== -1) {
      const line = stdoutBuf.slice(0, nl).trim();
      stdoutBuf = stdoutBuf.slice(nl + 1);
      if (!line) continue;
      const msg = JSON.parse(line);
      const resolver = pending.get(msg.id);
      if (resolver) {
        pending.delete(msg.id);
        resolver(msg);
      }
    }
  });

  child.on("exit", (code) => {
    for (const [, resolver] of pending.entries()) {
      resolver({ error: { code: -1, message: `MCP server exited prematurely with code ${code}: ${stderrBuf}` } });
    }
    pending.clear();
  });

  let nextId = 1;
  const rpc = (method, params = {}) => new Promise((resolve) => {
    const id = nextId++;
    pending.set(id, resolve);
    child.stdin.write(JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n");
  });

  let passed = 0;
  const recordPass = (label) => {
    passed++;
    console.log(`  [PASS] ${label}`);
  };

  try {
    // 1. Handshake
    const initResp = await rpc("initialize", { protocolVersion: "2025-03-26", clientInfo: { name: "test", version: "1.0" } });
    assert.ok(!initResp.error, `initialize failed: ${initResp.error?.message}`);
    assert.equal(initResp.result.serverInfo.name, "ironclad-godot-mcp");
    assert.equal(initResp.result.protocolVersion, "2025-03-26");
    child.stdin.write(JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" }) + "\n");
    recordPass("mcp_initializeHandshake");

    // 2. Tool discovery (all 12 required tools)
    const listResp = await rpc("tools/list");
    const toolNames = listResp.result.tools.map((t) => t.name).sort();
    assert.equal(listResp.result.tools.length, 12);
    assert.deepEqual(toolNames, [...expectedToolNames].sort());
    recordPass("mcp_toolsListExposesAll12Tools");

    // 3. Status check against Ironclad/project.godot, Godot 4.7.2 binaries, and both mock bridges
    const statusResp = await rpc("tools/call", { name: "godot_get_status", arguments: {} });
    const statusData = JSON.parse(statusResp.result.content[0].text);
    assert.equal(statusData.projectExists, true);
    assert.equal(statusData.godotBinExists, true);
    assert.equal(statusData.godotConsoleExists, true);
    assert.equal(statusData.editorBridge.connected, true);
    assert.equal(statusData.runtimeBridge.connected, true);
    recordPass("mcp_statusResolvesProjectBinariesAndBridges");

    // 4. Project file listing & path traversal guard
    const filesResp = await rpc("tools/call", { name: "godot_list_project_files", arguments: { subdir: "scenes", extension: ".tscn" } });
    const filesData = JSON.parse(filesResp.result.content[0].text);
    assert.ok(filesData.files.includes("res://scenes/bootCheck.tscn"));

    const traversalResp = await rpc("tools/call", { name: "godot_list_project_files", arguments: { subdir: "../IroncladOther" } });
    assert.equal(traversalResp.result.isError, true, "Expected sibling prefix traversal to be rejected");
    assert.match(traversalResp.result.content[0].text, /inside the Ironclad project directory/i);
    recordPass("mcp_listProjectFilesFindsBootCheckSceneAndBlocksTraversal");

    // 5. Editor Scene Tree round-trip
    const treeResp = await rpc("tools/call", { name: "godot_get_editor_scene_tree", arguments: { maxDepth: 4 } });
    const treeData = JSON.parse(treeResp.result.content[0].text);
    assert.equal(treeData.tree.name, "bootCheck");
    recordPass("mcp_editorSceneTreeRoundTrip");

    // 6. Screenshot capture returns PNG image payload and cleans up temp file
    const shotResp = await rpc("tools/call", { name: "godot_capture_screenshot", arguments: { target: "auto", fileName: "unitTestShot.png" } });
    assert.equal(shotResp.result.content.length, 2);
    assert.equal(shotResp.result.content[1].type, "image");
    assert.equal(shotResp.result.content[1].mimeType, "image/png");
    assert.equal(shotResp.result.content[1].data, samplePngBase64);
    const shotMeta = JSON.parse(shotResp.result.content[0].text);
    if (fs.existsSync(shotMeta.savedPath)) fs.unlinkSync(shotMeta.savedPath);
    recordPass("mcp_captureScreenshotReturnsPngImageBlock");

    // 7. Optional full headless tests + 10-frame boot verification
    if (verifyBoot) {
      const verifyResp = await rpc("tools/call", {
        name: "godot_build_and_verify",
        arguments: { runTests: true, runHeadlessBoot: true }
      });
      assert.ok(!verifyResp.result.isError, `godot_build_and_verify returned error: ${verifyResp.result.content?.[0]?.text}`);
      const verifyData = JSON.parse(verifyResp.result.content[0].text);
      assert.equal(verifyData.tests.exitCode, 0, `Headless tests failed:\n${verifyData.tests.stdout}\n${verifyData.tests.stderr}`);
      assert.ok(verifyData.tests.stdout.includes("PASS: testProjectSettings"), "Expected PASS: testProjectSettings in stdout");
      assert.equal(verifyData.headlessBoot.exitCode, 0, `10-frame headless boot failed:\n${verifyData.headlessBoot.stdout}\n${verifyData.headlessBoot.stderr}`);
      recordPass("mcp_buildAndVerifyTestsAndHeadlessBoot");
    }

    console.log(`MCP Bridge Test Summary: ${passed} passed, 0 failed.`);
  } finally {
    child.kill();
    mockEditor.server.close();
    mockRuntime.server.close();
  }
}

runSuite().catch((err) => {
  console.error("MCP test failed:", err.message || err);
  process.exit(1);
});
