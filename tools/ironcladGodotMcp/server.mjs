// Entry point for the local zero-dependency Ironclad Godot 4.7.2 MCP Server.

import path from "node:path";
import { fileURLToPath } from "node:url";
import { godotToolRegistry } from "./godotToolRegistry.mjs";
import { mcpProtocolHost } from "./mcpProtocolHost.mjs";

const currentDir = path.dirname(fileURLToPath(import.meta.url));
const defaultRepoRoot = path.resolve(currentDir, "..", "..");
const defaultProjectDir = path.join(defaultRepoRoot, "Ironclad");
const defaultGodotDir = "C:\\Users\\Admin\\Downloads\\Rock's Folder\\Mystica\\Godot_v4.7.2-stable_mono_win64";

const config = {
  repoRoot: process.env.IRONCLAD_REPO_ROOT || defaultRepoRoot,
  projectDir: process.env.IRONCLAD_PROJECT_DIR || defaultProjectDir,
  godotBin: process.env.IRONCLAD_GODOT_BIN || path.join(defaultGodotDir, "Godot_v4.7.2-stable_mono_win64.exe"),
  godotConsole: process.env.IRONCLAD_GODOT_CONSOLE || path.join(defaultGodotDir, "Godot_v4.7.2-stable_mono_win64_console.exe"),
  editorPort: Number(process.env.IRONCLAD_MCP_EDITOR_PORT || 6852),
  runtimePort: Number(process.env.IRONCLAD_MCP_RUNTIME_PORT || 6853)
};

const toolRegistry = new godotToolRegistry(config);
const host = new mcpProtocolHost(toolRegistry, {
  name: "ironclad-godot-mcp",
  version: "1.0.0"
});

host.start();
