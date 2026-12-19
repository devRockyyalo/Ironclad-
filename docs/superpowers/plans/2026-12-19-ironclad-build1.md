# Ironclad Build 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build and verify **Ironclad Build 1**, a modular Pure-GDScript Godot 4.7.2 landscape pixel-art mobile fortress survival game with Main Menu, skippable Tutorial, Chapter 1 Levels 1-1 to 1-3, 3 Heroes, 8 Troops, 8 Turrets, 8 Spells, 3 Fortress Visual Tiers, 5 Facilities, 64x64 pixel art pipeline, dedicated Godot MCP bridge, and Git/GitHub version control.

**Architecture:** Data-driven modular OOP in Pure GDScript. All content definitions live in `camelCase` custom `Resource` templates exposed by `gameCatalog` and persisted via `saveManager`; combat entities compose focused reusable components (`healthComponent`, `statusEffectComponent`, `targetingComponent`, `combatComponent`) inside a fixed `1600x900` logical arena rendered via a `0.8` zoomed `Camera2D` in a `1280x720` landscape viewport. Tooling mirrors the local `Sanctarium` zero-dependency Node MCP + GDScript TCP bridge pattern on dedicated ports `6852`/`6853`.

**Tech Stack:** Godot 4.7.2 (`Godot_v4.7.2-stable_mono_win64`, Pure GDScript), Node.js (MCP server + sprite pipeline), `GodotPrompter` skills, `image-generator` (Nano Banana) + procedural 64x64 fallback, Git + GitHub (`https://github.com/devRockyyalo/Ironclad-.git`).

**Spec:** [2026-12-19-ironclad-design.md](../specs/2026-12-19-ironclad-design.md)

## Global Constraints

- Engine console binary: `C:\Users\Admin\Downloads\Rock's Folder\Mystica\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe`
- Engine editor binary: `C:\Users\Admin\Downloads\Rock's Folder\Mystica\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64.exe`
- Scripting language: Pure GDScript (no `.csproj` / C# dependencies in `Ironclad/`).
- Naming & style: Modular OOP, simple readable syntax, **`camelCase`** for all class names, objects, variables, functions, and file names (`heroUnit`, `turretTemplate`, `healthComponent`, etc.), short concise comments per section/UI block.
- Viewport & pixel art: `1280x720` base viewport (`canvas_items`, `expand`), `default_texture_filter = 0` (`Nearest`), `sensor_landscape` Android orientation, static `Camera2D` zoom `0.8` showing fixed `1600x900` logical arena.
- Throwaway isolation: `demo-prototype/` remains untouched and excluded via `.gitignore` along with `.agents/` and `Ironclad/.godot/`.
- Git repository root: workspace root (`c:\Users\Admin\Downloads\Rock's Folder\Random Tower or fortress game`), remote `origin = https://github.com/devRockyyalo/Ironclad-.git`, `user.name = "Rock devRockyyalo"`, `user.email = "rockalojado06@gmail.com"`.

## Review Focus

1. **Corrupted or schema-mismatched save JSON (`user://ironclad_save.json`):** Invalid JSON, missing fields, or unknown equipped IDs must recover gracefully to valid starter defaults without crashing on launch (pinned in Task 2).
2. **Single-frame `64x64` placeholders vs `256x192` (4x3) animated sprite sheets:** `spriteSheetHelper` must handle both layouts (and odd fallback textures) cleanly and always produce valid `idle`, `move`, and `attack` animations without divide-by-zero errors (pinned in Task 3).
3. **Stacked armor buffs exceeding 100% reduction (e.g., Iron Citadel + Wall Reinforce + Fortress Defense):** Effective armor must clamp at `0.85` (85% max reduction) so damage never becomes zero-lock, negative, or heals the target (pinned in Task 4).
4. **Concurrent troop deployment + Barracks auto-spawn at the 16-troop cap (and Summoner 3-imp / 1-golem cap):** Attempting to deploy at `16/16` must reject cleanly without deducting Energy or spawning extra nodes; Barracks must defer auto-spawns until below cap (pinned in Task 6).
5. **Simultaneous Android multi-touch (left thumb on Virtual Joystick + right thumb dragging a Hotbar card):** Touch pointer IDs must stay isolated so releasing or canceling a card drag never resets joystick input, and dragging the joystick never hijacks card placement (pinned in Task 9).

---

### File Structure Map

| Directory / File | Responsibility |
| :--- | :--- |
| `.gitignore` | Excludes `demo-prototype/`, `.agents/`, `Ironclad/.godot/`, exports, temp files |
| `tools/ironcladGodotMcp/*` | Dedicated zero-dependency Node MCP server for Ironclad (ports `6852`/`6853`) |
| `tools/generatePlaceholderSprites.mjs` & `tools/cleanPixelSprite.mjs` | Deterministic 64x64/128x128/256x192 pixel art generator & generated-image cleaner |
| `Ironclad/project.godot` & `Ironclad/export_presets.cfg` | Godot 4.7.2 config (1280x720, Nearest filter, Android landscape export preset) |
| `Ironclad/addons/ironcladMcpBridge/*` | EditorPlugin TCP bridge (`127.0.0.1:6852`) for scene/node/screenshot MCP calls |
| `Ironclad/scripts/autoload/*` | `saveManager.gd`, `gameCatalog.gd`, `audioManager.gd`, `ironcladRuntimeBridge.gd` |
| `Ironclad/scripts/resources/*` | 11 modular OOP `Resource` templates (`combatStatsTemplate` .. `upgradeCardTemplate`) |
| `Ironclad/scripts/components/*` | `healthComponent.gd`, `statusEffectComponent.gd`, `targetingComponent.gd`, `combatComponent.gd` |
| `Ironclad/scripts/entities/*` | `fortressCore.gd`, `turretUnit.gd`, `heroUnit.gd`, `troopUnit.gd`, `enemyUnit.gd`, `barricadeUnit.gd`, `projectileUnit.gd` |
| `Ironclad/scripts/systems/*` | `spriteSheetHelper.gd`, `facilitySystem.gd`, `waveSpawner.gd`, `spellSystem.gd`, `upgradeSystem.gd`, `battleManager.gd` |
| `Ironclad/scripts/ui/*` | `virtualJoystick.gd`, `dragController.gd`, `battleHudUi.gd`, `tutorialOverlay.gd`, `mainMenuUi.gd`, `fortressHubUi.gd` |
| `Ironclad/scenes/*` | Modular `.tscn` scenes for entities, 4 playable maps, battle scene, main menu, and fortress hub |
| `Ironclad/tests/*` | `runTests.gd` + per-subsystem headless test suites |

---

### Task 1: Git/GitHub Repo, `GodotPrompter`, Godot 4.7.2 Project Scaffold & `ironcladGodotMcp`

**Files:**
- Create: `.gitignore`
- Create: `Ironclad/project.godot`
- Create: `Ironclad/export_presets.cfg`
- Create: `Ironclad/addons/ironcladMcpBridge/plugin.cfg`
- Create: `Ironclad/addons/ironcladMcpBridge/ironcladMcpPlugin.gd`
- Create: `Ironclad/addons/ironcladMcpBridge/ironcladMcpCommandRouter.gd`
- Create: `Ironclad/scripts/autoload/ironcladRuntimeBridge.gd`
- Create: `tools/ironcladGodotMcp/server.mjs`
- Create: `tools/ironcladGodotMcp/godotTcpClient.mjs`
- Create: `tools/ironcladGodotMcp/godotToolRegistry.mjs`
- Create: `tools/ironcladGodotMcp/mcpProtocolHost.mjs`
- Create: `tools/ironcladGodotMcp/testMcpBridge.mjs`
- Modify: `C:\Users\Admin\.gemini\config\mcp_config.json` (add `ironclad-godot` server entry alongside `sanctarium-godot`)
- Test: `Ironclad/tests/runTests.gd`

**Interfaces:**
- Consumes: Local Godot 4.7.2 binaries; reference MCP files in `C:\Users\Admin\Downloads\Rock's Folder\Mystica\tools\sanctariumGodotMcp\`.
- Produces:
  - Headless test runner command: `Godot_v4.7.2-stable_mono_win64_console.exe --headless --path Ironclad --script res://tests/runTests.gd` exiting `0` on pass, `1` on fail.
  - `ironcladRuntimeBridge` autoload listening on `127.0.0.1:6853` (`capture_screenshot`, `get_runtime_state`).
  - `ironcladGodotMcp` server supporting `godot_get_status`, `godot_launch_editor`, `godot_list_project_files`, `godot_open_scene`, `godot_save_scene`, `godot_get_editor_scene_tree`, `godot_inspect_node`, `godot_set_node_property`, `godot_play_scene`, `godot_stop_scene`, `godot_capture_screenshot`, `godot_build_and_verify` (adapted for Pure GDScript headless tests + boot check).

- [ ] **Step 1: Initialize Git repository, `.gitignore`, and clone `GodotPrompter` locally**
  - Run `git init -b main`, set local `user.name = "Rock devRockyyalo"` and `user.email = "rockalojado06@gmail.com"`, add remote `origin https://github.com/devRockyyalo/Ironclad-.git`.
  - Write `.gitignore` excluding `demo-prototype/`, `.agents/`, `Ironclad/.godot/`, `*.apk`, `*.aab`, `*.import.tmp`, `.DS_Store`, `Thumbs.db`.
  - Clone `https://github.com/jame581/GodotPrompter.git` into `.agents/skills/godot-prompter` (if offline, log warning and continue).

- [ ] **Step 2: Write failing headless runner test & MCP bridge smoke test**
  - Create `Ironclad/tests/runTests.gd` (`extends SceneTree`) with `assertEq(actual, expected, label)` / `assertTrue(cond, label)` helpers and `testProjectSettings()` asserting `DisplayServer` / `ProjectSettings` viewport width `1280`, height `720`, stretch mode `"canvas_items"`, stretch aspect `"expand"`, and `default_texture_filter == 0`.
  - Create `tools/ironcladGodotMcp/testMcpBridge.mjs` verifying `godotToolRegistry.getToolDefinitions()` exposes all 12 tools and `godot_get_status` resolves `Ironclad/project.godot` and local Godot 4.7.2 binaries.

- [ ] **Step 3: Run tests to verify failure before scaffolding**
  - Run `node tools/ironcladGodotMcp/testMcpBridge.mjs` -> Expected: FAIL (missing `Ironclad/project.godot` / MCP modules).

- [ ] **Step 4: Create `Ironclad/project.godot`, `Ironclad/export_presets.cfg`, MCP addon, and `tools/ironcladGodotMcp/`**
  - Configure `project.godot` (`config/name="Ironclad"`, `1280x720`, `canvas_items`, `expand`, `sensor_landscape`, `default_texture_filter=0`, `emulate_mouse_from_touch=true`, `ironcladMcpBridge` enabled, autoload `ironcladRuntimeBridge`).
  - Write `export_presets.cfg` with Android landscape preset (`Ironclad`, package `com.rock.ironclad`, `screen/orientation=0` landscape, `arm64-v8a`).
  - Adapt `tools/ironcladGodotMcp/*` from `sanctariumGodotMcp` to Pure GDScript (ports `6852`/`6853`, `godot_build_and_verify` runs `--headless --script res://tests/runTests.gd` and optional 10-frame boot check instead of `dotnet build`).
  - Register `ironclad-godot` in `C:\Users\Admin\.gemini\config\mcp_config.json`.

- [ ] **Step 5: Run verification commands**
  - Run: `node tools/ironcladGodotMcp/testMcpBridge.mjs` -> Expected: `PASS` (all 12 MCP tools registered, Godot 4.7.2 binary & `Ironclad` project verified).
  - Run: `& "C:\Users\Admin\Downloads\Rock's Folder\Mystica\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe" --headless --path Ironclad --script res://tests/runTests.gd` -> Expected: exit code `0`, `PASS: testProjectSettings`.

- [ ] **Step 6: Commit**
  - `git add .gitignore docs/ Ironclad/ tools/ironcladGodotMcp/`
  - `git commit -m "chore: scaffold Ironclad Godot 4.7 project, MCP bridge, and test harness"`

---

### Task 2: Modular OOP Resource Templates, `gameCatalog` & Persistent `saveManager`

**Files:**
- Create: `Ironclad/scripts/resources/combatStatsTemplate.gd`
- Create: `Ironclad/scripts/resources/heroTemplate.gd`
- Create: `Ironclad/scripts/resources/troopTemplate.gd`
- Create: `Ironclad/scripts/resources/turretTemplate.gd`
- Create: `Ironclad/scripts/resources/spellTemplate.gd`
- Create: `Ironclad/scripts/resources/fortressTierTemplate.gd`
- Create: `Ironclad/scripts/resources/facilityTemplate.gd`
- Create: `Ironclad/scripts/resources/enemyTemplate.gd`
- Create: `Ironclad/scripts/resources/waveConfigTemplate.gd`
- Create: `Ironclad/scripts/resources/levelTemplate.gd`
- Create: `Ironclad/scripts/resources/upgradeCardTemplate.gd`
- Create: `Ironclad/scripts/autoload/gameCatalog.gd`
- Create: `Ironclad/scripts/autoload/saveManager.gd`
- Modify: `Ironclad/project.godot` (register `gameCatalog` and `saveManager` autoloads)
- Test: `Ironclad/tests/testCatalogAndSave.gd` (wired into `runTests.gd`)

**Interfaces:**
- Consumes: `runTests.gd` assertions from Task 1.
- Produces:
  - Custom `Resource` classes (`class_name` in `camelCase`) with every field pinned in Spec Section 5.4.
  - `gameCatalog` autoload methods: `getHero(id) -> heroTemplate`, `getTroop(id) -> troopTemplate`, `getTurret(id) -> turretTemplate`, `getSpell(id) -> spellTemplate`, `getFortressTier(tier: int) -> fortressTierTemplate`, `getFacility(id) -> facilityTemplate`, `getEnemy(id) -> enemyTemplate`, `getLevel(id) -> levelTemplate`, `getAllUpgrades() -> Array[upgradeCardTemplate]`, plus `getAllHeroes()`, `getAllTroops()`, `getAllTurrets()`, `getAllSpells()`, `getAllFacilities()`, `getAllLevels()`.
  - `saveManager` autoload API: `loadSave(pathOverride := "")`, `saveToDisk(pathOverride := "")`, `resetSave()`, `addGold(amount: int)`, `spendGold(amount: int) -> bool`, `isUnlocked(category: String, id: String) -> bool`, `unlockItem(category: String, id: String, cost: int) -> bool`, `upgradeFortressTier() -> bool`, `upgradeWallTrack(trackId: String) -> bool`, `upgradeOrUnlockFacility(facilityId: String) -> bool`, `setFacilitySlot(slotIndex: int, facilityId: String) -> bool`, `setTurretPad(padIndex: int, turretId: String) -> bool`, `setEquippedHero(heroId: String) -> bool`, `setEquippedTroops(troopIds: Array[String]) -> bool`, `setEquippedSpells(spellIds: Array[String]) -> bool`, `markTutorialDone()`, `markLevelCleared(levelId: String)`, `setSandboxUnlockAll(enabled: bool)`, `getEffectiveUnlocked(category: String, id: String) -> bool`.

- [ ] **Step 1: Write failing tests in `Ironclad/tests/testCatalogAndSave.gd`**
  - `testCatalogRosterCounts()`: assert `3` heroes, `8` troops, `8` turrets, `8` spells, `3` fortress tiers (4/6/8 pads; 1/2/3 facility slots), `5` facilities, `6` enemies, `4` levels (`tutorialLevel`, `level1_1`, `level1_2`, `level1_3`), `14` upgrade cards (`8` standard + `6` combo).
  - `testStarterUnlocksAndLoadout()`: assert fresh save unlocks Tier 1, `knightHero`, `warriorTroop`/`archerTroop`/`spearmanTroop`, `archerTower`/`cannonTower`, `fireNova`/`fortressDefense`, `barracksFacility`, and equips `1 Hero + 3 Troops + 2 Spells`.
  - `testMetaUpgradesAndDuplicateTurrets()`: grant Gold, assert Tier 1 -> 2 upgrade unlocks 6 pads & 2 facility slots, duplicate `archerTower` can be assigned to pads 0 and 1, insufficient Gold returns `false` without mutating state.
  - `testCorruptedSaveRecovery()` (**Review Focus #1**): write malformed JSON `"{bad json"` and partial JSON missing required keys to a temp save file, call `loadSave(tempPath)`, assert zero crash and clean recovery to valid starter defaults and valid loadout IDs.

- [ ] **Step 2: Run headless test suite to confirm failure**
  - Run `Godot_v4.7.2-stable_mono_win64_console.exe --headless --path Ironclad --script res://tests/runTests.gd` -> Expected: FAIL (missing templates/autoloads).

- [ ] **Step 3: Implement all 11 `Resource` templates, `gameCatalog.gd`, and `saveManager.gd`**
  - Implement exact Build 1 stat values from Spec Section 5.3 & 5.5 inside `gameCatalog.gd` (with support for loading `.tres` overrides from `res://resources/` if present).
  - Implement `saveManager.gd` with `schemaVersion = 1`, JSON validation/sanitization on load, and `sandboxUnlockAll` support.

- [ ] **Step 4: Run headless test suite to confirm PASS**
  - Expected: `PASS: testCatalogRosterCounts`, `testStarterUnlocksAndLoadout`, `testMetaUpgradesAndDuplicateTurrets`, `testCorruptedSaveRecovery`.

- [ ] **Step 5: Commit**
  - `git add Ironclad/project.godot Ironclad/scripts/resources/ Ironclad/scripts/autoload/ Ironclad/tests/`
  - `git commit -m "feat: add modular OOP Resource templates, gameCatalog, and saveManager"`

---

### Task 3: 64x64 Pixel Art Pipeline, `spriteSheetHelper` & 2D Status Shaders

**Files:**
- Create: `tools/cleanPixelSprite.mjs`
- Create: `tools/generatePlaceholderSprites.mjs`
- Create: `Ironclad/assets/sprites/**` (all Fortress Tiers 1-3 + wall overlays, 5 Facilities, 3 Heroes, 8 Troops, 8 Turrets [base + head], 6 Enemies, 8 Spell icons, Barricade, terrain tiles)
- Create: `Ironclad/scripts/systems/spriteSheetHelper.gd`
- Create: `Ironclad/assets/shaders/unitStatusShader.gdshader`
- Test: `Ironclad/tests/testSpritesAndShaders.gd` (wired into `runTests.gd`)

**Interfaces:**
- Consumes: `gameCatalog` IDs from Task 2.
- Produces:
  - `spriteSheetHelper.buildSpriteFrames(texture: Texture2D, frameSize := Vector2i(64, 64)) -> SpriteFrames` always guaranteeing `"idle"`, `"move"`, and `"attack"` animations for both `256x192` (4x3) sheets and single-frame `64x64` sprites.
  - `spriteSheetHelper.loadSpriteTexture(spritePath: String) -> Texture2D`
  - `unitStatusShader.gdshader` uniforms: `hitFlash: float`, `freezeAmount: float`, `burnAmount: float`, `blessingAmount: float`.

- [ ] **Step 1: Write failing test in `Ironclad/tests/testSpritesAndShaders.gd`**
  - `testAllCatalogSpritesExist()`: iterate every Hero, Troop, Turret (base & head), Spell icon, Fortress Tier, Facility, Enemy, and Barricade; assert file exists and loads as non-null `Texture2D`.
  - `testSpriteSheetHelperFallback()` (**Review Focus #2**): pass a `256x192` texture, a `64x64` single-frame texture, and an odd `32x32` texture to `spriteSheetHelper.buildSpriteFrames()`; assert all three return valid `SpriteFrames` containing `"idle"`, `"move"`, and `"attack"` with `>= 1` frame each.
  - `testStatusShaderCompiles()`: load `unitStatusShader.gdshader` and assign to a `ShaderMaterial` with `hitFlash`, `freezeAmount`, `burnAmount`, `blessingAmount`.

- [ ] **Step 2: Run test to verify failure**
  - Run headless `runTests.gd` -> Expected: FAIL (missing sprites & `spriteSheetHelper`).

- [ ] **Step 3: Generate priority 64x64 pixel art + deterministic 64x64 placeholder generator & cleaner**
  - Use `image-generator` (Nano Banana) for priority showcase art anchors (Ironclad Fortress Tiers 1-3, Knight/Archer/Summoner Heroes, Iron Ram Boss) within quota, then process them via `tools/cleanPixelSprite.mjs` (nearest-neighbor resize to exact `64x64`/`128x128`, chroma/edge alpha cleanup).
  - Run `tools/generatePlaceholderSprites.mjs` (pure Node PNG encoder, zero external npm dependencies) to generate crisp, high-contrast, color-coded `64x64` / `256x192` pixel-art sprites for every remaining unit, turret base/head, facility, wall overlay, barricade, spell icon, and terrain tile so 100% of Build 1 assets exist and drop-in swap cleanly later.
  - Implement `spriteSheetHelper.gd` and `unitStatusShader.gdshader` (clearly labeled shader section comments).

- [ ] **Step 4: Run headless test suite to verify PASS**
  - Expected: `PASS: testAllCatalogSpritesExist`, `testSpriteSheetHelperFallback`, `testStatusShaderCompiles`.

- [ ] **Step 5: Commit**
  - `git add tools/cleanPixelSprite.mjs tools/generatePlaceholderSprites.mjs Ironclad/assets/ Ironclad/scripts/systems/spriteSheetHelper.gd Ironclad/tests/`
  - `git commit -m "feat: add 64x64 pixel art pipeline, spriteSheetHelper, and status shaders"`

---

### Task 4: Reusable Combat Components (`health`, `statusEffect`, `targeting`, `combat`)

**Files:**
- Create: `Ironclad/scripts/components/healthComponent.gd`
- Create: `Ironclad/scripts/components/statusEffectComponent.gd`
- Create: `Ironclad/scripts/components/targetingComponent.gd`
- Create: `Ironclad/scripts/components/combatComponent.gd`
- Test: `Ironclad/tests/testCombatComponents.gd` (wired into `runTests.gd`)

**Interfaces:**
- Consumes: `combatStatsTemplate` from Task 2.
- Produces:
  - `healthComponent`: `setup(maxHpVal: float, armorVal: float)`, `applyDamage(rawDamage: float, armorPierce := 0.0, bonusArmor := 0.0, armorBreak := 0.0) -> float`, `heal(amount: float) -> float`, `grantShield(amount: float)`, `setInvincible(duration: float)`, `getEffectiveArmor(bonusArmor, armorBreak) -> float`, signals `damaged(amount, remainingHp)`, `died()`.
  - `statusEffectComponent`: `applySlow(power: float, duration: float)`, `applyFreeze(duration: float, isBoss: bool)`, `applyBurn(dps: float, duration: float)`, `applyStun(duration: float, isBoss: bool)`, `applyArmorBreak(amount: float, duration: float)`, `applyTimedBuff(buffId: String, amount: float, duration: float)`, `setAuraBonus(auraId: String, amount: float)` (non-stacking: tracks highest active value), `tick(delta: float) -> float` (returns burn damage this tick), `isImmobilized() -> bool`, `isChilledOrFrozen() -> bool`, `getSpeedMultiplier() -> float`, `getArmorBreak() -> float`, `getBuffBonus(buffId: String) -> float`.
  - `targetingComponent`: `selectTarget(origin: Vector2, candidates: Array, range: float, minRange: float, canHitFlying: bool, priority: String, allowTauntOverride := false) -> Node2D`.
  - `combatComponent`: `computeDamage(baseDmg: float, isChilledCrit: bool, isBoss: bool, bossMult: float) -> float`, `computeLifesteal(dealtDmg: float, lifestealPercent: float) -> float`.

- [ ] **Step 1: Write failing tests in `Ironclad/tests/testCombatComponents.gd`**
  - `testArmorClampAndShield()` (**Review Focus #3**): verify `baseArmor = 0.25` + `bonusArmor = 0.90` clamps at `0.85` (100 raw damage -> `15.0` dealt, never `<= 0` or healing); verify `armorPierce = 0.40` cuts effective armor; verify `grantShield(30)` absorbs damage first; verify `setInvincible(3.0)` makes `applyDamage` return `0.0`.
  - `testStatusEffectsAndNonStackingAura()`: verify freeze on boss scales to `~0.43x` duration (`2.8s -> 1.2s`), burn ticks return exact DPS damage, and applying two `bannerTower` auras (`0.20` and `0.20`) returns `0.20` (non-stacking).
  - `testTargetingFlyingMinRangeAndTaunt()`: verify ground-only turret ignores `isFlying` enemy, Mortar `minRange = 140` skips enemy at `80px`, Healer `lowestAllyHp` picks 30% HP ally over closer 90% HP ally, and enemy targeting with `allowTauntOverride` locks onto `tankTroop` within `135px` over closer Warrior.

- [ ] **Step 2: Run headless tests to confirm failure**
  - Expected: FAIL (components missing).

- [ ] **Step 3: Implement all 4 modular OOP components**
  - Clean, concise, `camelCase` GDScript classes with zero dependency on global scene trees so unit tests run instantaneously.

- [ ] **Step 4: Run headless tests to confirm PASS**
  - Expected: All 3 component test groups PASS.

- [ ] **Step 5: Commit**
  - `git add Ironclad/scripts/components/ Ironclad/tests/`
  - `git commit -m "feat: add reusable health, statusEffect, targeting, and combat components"`

---

### Task 5: Central Fortress Core, Layered Evolution, Facility System & All 8 Turrets

**Files:**
- Create: `Ironclad/scripts/entities/fortressCore.gd`
- Create: `Ironclad/scenes/entities/fortressCore.tscn`
- Create: `Ironclad/scripts/systems/facilitySystem.gd`
- Create: `Ironclad/scripts/entities/turretUnit.gd`
- Create: `Ironclad/scenes/entities/turretUnit.tscn`
- Create: `Ironclad/scripts/entities/projectileUnit.gd`
- Create: `Ironclad/scenes/entities/projectileUnit.tscn`
- Test: `Ironclad/tests/testFortressAndTurrets.gd` (wired into `runTests.gd`)

**Interfaces:**
- Consumes: `gameCatalog`, `fortressTierTemplate`, `facilityTemplate`, `turretTemplate`, `healthComponent`, `statusEffectComponent`, `targetingComponent`, `combatComponent`.
- Produces:
  - `fortressCore`: `configureFromSave(tier: int, wallReinforceLv: int, wallSpikesLv: int, facilitySlots: Array, padTurrets: Array)`, `getTurretPadPositions() -> Array[Vector2]` (4/6/8 around `135px` ring), `getFacilitySlotPositions() -> Array[Vector2]` (3 courtyard positions at `~78px`), `getDeployRadius() -> float` (`205/225/245`), `getThornsDamage() -> float`, `applyHit(rawDamage: float, attacker: Node2D)`.
  - `facilitySystem`: `setup(fortress: fortressCore, slottedIds: Array, facilityLevels: Dictionary)`, `getPassiveModifiers() -> Dictionary` (`troopHpMult`, `troopDamageMult`, `turretDamageMult`, `turretFireRateMult`, `energyRegenMult`, `spellCooldownMult`, `heroUltChargeMult`, `heroRespawnMult`), `tick(delta: float, battleRef)`.
  - `turretUnit`: `setup(template: turretTemplate, padIdx: int)`, `tickTurret(delta: float, enemies: Array, allies: Array, turrets: Array, mods: Dictionary, battleRef)`.
  - `projectileUnit`: pooled resettable projectile supporting homing/target-point travel, splash AoE, pierce count, chain lightning visual arc, slow/burn/armor-break application.

- [ ] **Step 1: Write failing tests in `Ironclad/tests/testFortressAndTurrets.gd`**
  - `testFortressTierScalingAndWalls()`: assert Tier 1/2/3 yield `500/800/1200` base HP, `4/6/8` pads, `1/2/3` facility slots, `205/225/245` deploy radii; assert `wallReinforceLv = 2` adds `+200 HP` and `+10%` armor; assert `wallSpikesLv = 2` returns `16` thorns damage.
  - `testAllFiveFacilities()`: verify passive multipliers for `barracksFacility`, `forgeFacility`, `obeliskFacility`, `heroHallFacility`, plus periodic heal from `shrineFacility` every `3.0s` and periodic Warrior spawn callback from `barracksFacility` (paused when troop count == `16`).
  - `testAllEightTurretMechanics()`: verify Archer hits flying, Cannon skips flying & splashes `72px`, Frost applies `45%` slow, Flame applies `8` burn DPS, Lightning chains up to `3` targets, Ballista pierces `3` enemies & deals `+50%` vs boss, Mortar respects `minRange = 140`, Banner buffs nearby turrets/allies `+20%` without stacking two Banners.

- [ ] **Step 2: Run headless tests to confirm failure**
  - Expected: FAIL.

- [ ] **Step 3: Implement `fortressCore`, `facilitySystem`, `turretUnit`, `projectileUnit`, and their `.tscn` scenes**
  - Keep `fortressCore.tscn` layered visually (Keep, Wall, Reinforce overlay, Spikes overlay, Facility nodes, Turret Pad nodes, Deploy Ring `Node2D` custom draw) so both `battleScene` and `fortressHub` preview reuse the exact same scene!

- [ ] **Step 4: Run headless tests to confirm PASS**
  - Expected: All 3 test groups PASS.

- [ ] **Step 5: Commit**
  - `git add Ironclad/scripts/entities/ Ironclad/scripts/systems/facilitySystem.gd Ironclad/scenes/entities/ Ironclad/tests/`
  - `git commit -m "feat: implement layered fortressCore, 5 facilities, and all 8 turrets"`

---

### Task 6: All 3 Heroes (Dual Control + Skills + Ultimates) & All 8 Troops (AI, Taunt, Cap)

**Files:**
- Create: `Ironclad/scripts/entities/heroUnit.gd`
- Create: `Ironclad/scenes/entities/heroUnit.tscn`
- Create: `Ironclad/scripts/entities/troopUnit.gd`
- Create: `Ironclad/scenes/entities/troopUnit.tscn`
- Test: `Ironclad/tests/testHeroesAndTroops.gd` (wired into `runTests.gd`)

**Interfaces:**
- Consumes: `heroTemplate`, `troopTemplate`, `combatComponents`, `spriteSheetHelper`.
- Produces:
  - `heroUnit`: `setup(template: heroTemplate, startPos: Vector2)`, `setRallyPoint(pos: Vector2)`, `setManualMode(enabled: bool)`, `tickHero(delta: float, moveInput: Vector2, enemies: Array, mods: Dictionary, battleRef)`, `tryCastBasicSkill(enemies: Array, battleRef) -> bool`, `tryCastUltimate(enemies: Array, battleRef) -> bool`, `addUltimateCharge(amount: float)`, `getUltimateRatio() -> float`, `getActiveMinionCount() -> int`, `hasActiveGolem() -> bool`.
  - `troopUnit`: `setup(template: troopTemplate, guardPos: Vector2, mods: Dictionary, isSummon := false)`, `tickTroop(delta: float, enemies: Array, allies: Array, mods: Dictionary, battleRef)`.

- [ ] **Step 1: Write failing tests in `Ironclad/tests/testHeroesAndTroops.gd`**
  - `testHeroDualControlAndUltCharge()`: verify Tactical rally movement toward `rallyPoint` & enemy intercept; verify Manual mode moves via `moveInput` AND auto-attacks while moving; verify Ultimate charge (`+4%` per attack, `+8%` per kill, `+2%/s` passive) scales with `heroUltChargeMult`.
  - `testAllThreeHeroSkillsAndUltimates()`: verify `knightHero` Sword Wave pierces enemies & Aegis Overdrive grants `+45% Dmg, +35% Speed, +30% Armor, 25% Lifesteal` for `8s`; verify `archerHero` Multishot fires `5` arrows & Arrow Flurry triples attack speed for `3.5s`; verify `summonerHero` caps small minions at `3` and Colossal Golem at `1` (`18s` duration).
  - `testAllEightTroopBehaviorsAndPopCap()` (**Review Focus #4**): verify Warrior/Archer/Spearman (40% armor pierce)/Healer (heals lowest-HP ally)/Gunman (high damage + knockback)/Tank (`135px` taunt radius)/Elemental Mage (cycles `fire -> frost -> lightning`)/Drake (`isFlying == true`, applies `-20%` armor break); verify `200px` leash returns troops to guard spot; verify `16`-troop active cap rejects deployment at `16/16` without spending Energy (while Summoner minions do not consume the 16-troop cap).

- [ ] **Step 2: Run headless tests to confirm failure**
  - Expected: FAIL.

- [ ] **Step 3: Implement `heroUnit`, `troopUnit`, and their `.tscn` scenes**
  - Attach `unitStatusShader.gdshader` to unit sprites for hit-flash, freeze, burn, and invincibility glow feedback.

- [ ] **Step 4: Run headless tests to confirm PASS**
  - Expected: All 3 test groups PASS.

- [ ] **Step 5: Commit**
  - `git add Ironclad/scripts/entities/heroUnit.gd Ironclad/scripts/entities/troopUnit.gd Ironclad/scenes/entities/ Ironclad/tests/`
  - `git commit -m "feat: implement all 3 heroes with skills/ultimates and all 8 troops"`

---

### Task 7: All 6 Enemies, Frontier Barricades, Navigation Maps & Wave Spawner

**Files:**
- Create: `Ironclad/scripts/entities/enemyUnit.gd`
- Create: `Ironclad/scenes/entities/enemyUnit.tscn`
- Create: `Ironclad/scripts/entities/barricadeUnit.gd`
- Create: `Ironclad/scenes/entities/barricadeUnit.tscn`
- Create: `Ironclad/scripts/systems/waveSpawner.gd`
- Create: `Ironclad/scenes/maps/tutorialMap.tscn`
- Create: `Ironclad/scenes/maps/level1_1Map.tscn`
- Create: `Ironclad/scenes/maps/level1_2Map.tscn`
- Create: `Ironclad/scenes/maps/level1_3Map.tscn`
- Test: `Ironclad/tests/testEnemiesAndWaves.gd` (wired into `runTests.gd`)

**Interfaces:**
- Consumes: `enemyTemplate`, `levelTemplate`, `waveConfigTemplate`, `combatComponents`, `fortressCore`.
- Produces:
  - `barricadeUnit`: destructible `150 HP` ground obstacle halting adjacent ground enemies until broken.
  - `enemyUnit`: `setup(template: enemyTemplate, waveScale: float)`, `tickEnemy(delta: float, fortress: fortressCore, defenders: Array, barricades: Array, battleRef)` (ground uses `NavigationAgent2D` pathing; `harpyScout` flies straight over obstacles; `ironRamBoss` triggers periodic ground slam AoE + goblin summon).
  - `waveSpawner`: `setup(level: levelTemplate, arenaRect := Rect2(0, 0, 1600, 900))`, `tick(delta: float, activeEnemyCount: int, spawnCallback: Callable)`, `isAllWavesCleared(activeEnemyCount: int) -> bool`, `getSpawnPointOnBorder(laneHint: String) -> Vector2`.

- [ ] **Step 1: Write failing tests in `Ironclad/tests/testEnemiesAndWaves.gd`**
  - `testFixedArenaSpawnBounds()`: generate 100 spawn points via `waveSpawner.getSpawnPointOnBorder()` and assert every coordinate lies strictly on the `1600x900` boundary regardless of viewport aspect ratio.
  - `testBarricadeBlockingAndFlyingBypass()`: verify ground `goblinRaider` stops and attacks `150 HP` `barricadeUnit` until destroyed, while flying `harpyScout` bypasses barricades directly toward Fortress.
  - `testBossAbilityAndWaveClear()`: verify `ironRamBoss` executes slam AoE & spawns goblin reinforcements on cooldown; verify `waveSpawner` advances waves cleanly and signals completion once final wave enemies are defeated.

- [ ] **Step 2: Run headless tests to confirm failure**
  - Expected: FAIL.

- [ ] **Step 3: Implement `enemyUnit`, `barricadeUnit`, `waveSpawner`, and all 4 map scenes**
  - Author `tutorialMap.tscn`, `level1_1Map.tscn` (open meadow + 4 Frontier Barricades), `level1_2Map.tscn` (rocky wooded obstacles creating 2 road bottlenecks + baked `NavigationRegion2D` + Barricades), and `level1_3Map.tscn` (fortified frontier approaches + Barricades + outer scenic border beyond `1600x900` for wide Android displays).

- [ ] **Step 4: Run headless tests to confirm PASS**
  - Expected: All 3 test groups PASS.

- [ ] **Step 5: Commit**
  - `git add Ironclad/scripts/entities/enemyUnit.gd Ironclad/scripts/entities/barricadeUnit.gd Ironclad/scripts/systems/waveSpawner.gd Ironclad/scenes/entities/ Ironclad/scenes/maps/ Ironclad/tests/`
  - `git commit -m "feat: add 6 enemies, frontier barricades, 4 navigation maps, and waveSpawner"`

---

### Task 8: All 8 Spells, Roguelite Level-Up Upgrades (6 Combos) & `battleManager`

**Files:**
- Create: `Ironclad/scripts/systems/spellSystem.gd`
- Create: `Ironclad/scripts/systems/upgradeSystem.gd`
- Create: `Ironclad/scripts/systems/battleManager.gd`
- Test: `Ironclad/tests/testSpellsUpgradesAndBattle.gd` (wired into `runTests.gd`)

**Interfaces:**
- Consumes: `fortressCore`, `facilitySystem`, `heroUnit`, `troopUnit`, `turretUnit`, `enemyUnit`, `waveSpawner`, `saveManager`, `gameCatalog`.
- Produces:
  - `spellSystem`: `setup(equippedSpellIds: Array[String])`, `tick(delta: float, battleRef)`, `canCast(spellId: String) -> bool`, `castSpell(spellId: String, targetPos: Vector2, battleRef) -> bool`, `reduceAllCooldowns(seconds: float)`.
  - `upgradeSystem`: `setup()`, `addXp(amount: float) -> bool` (returns `true` on level-up), `rollThreeChoices() -> Array[upgradeCardTemplate]`, `applyUpgrade(card: upgradeCardTemplate, battleRef)`, `getMods() -> Dictionary`, `hasCombo(synergyId: String) -> bool`.
  - `battleManager`: Central run coordinator managing battle state (`playing`, `paused`, `levelup`, `victory`, `defeat`), Energy (`0..100`, passive regen + kill drop), auto-magnetizing XP gems, run Gold tally, `2x` speed toggle, troop deploy validation (Energy + 16-cap + walkable Deploy Zone), and Victory/Defeat Gold commit to `saveManager`.

- [ ] **Step 1: Write failing tests in `Ironclad/tests/testSpellsUpgradesAndBattle.gd`**
  - `testAllEightSpells()`: verify `frostBlast` freeze, `fireNova` burn, `meteorSpell` `0.8s` telegraph delay before `165` dmg + stun, `arrowShower` `3s` tick damage hitting flying enemies, `fortressDefense` +50% armor/thorns, `turretOverclock` +55% speed, `battleEnrage` +40% dmg/+30% speed, `divineBlessing` `3.0s` troop invincibility.
  - `testUpgradeRollsAndAllSixCombos()`: verify `rollThreeChoices()` returns 3 distinct cards respecting `maxStacks` and includes a purple Combo by Lv 2+; verify each of the 6 Combo Synergies (`blazingVolleys`, `shatterFocus`, `vanguardRally`, `blessedSteel`, `overchargedSummons`, `siegeThorns`) triggers its exact effect.
  - `testBattleEndPayoutAndEnergy()`: verify first-clear vs replay Gold + kill Gold payout on Victory, and partial Gold retention on Defeat.

- [ ] **Step 2: Run headless tests to confirm failure**
  - Expected: FAIL.

- [ ] **Step 3: Implement `spellSystem.gd`, `upgradeSystem.gd`, and `battleManager.gd`**
  - Include lightweight pooled XP gems & floating damage numbers inside `battleManager` for crisp mobile performance.

- [ ] **Step 4: Run headless tests to confirm PASS**
  - Expected: All 3 test groups PASS.

- [ ] **Step 5: Commit**
  - `git add Ironclad/scripts/systems/spellSystem.gd Ironclad/scripts/systems/upgradeSystem.gd Ironclad/scripts/systems/battleManager.gd Ironclad/tests/`
  - `git commit -m "feat: implement all 8 spells, 14 roguelite upgrades with 6 combos, and battleManager"`

---

### Task 9: Multi-Touch Battle HUD, Drag Controller, Virtual Joystick & Skippable Tutorial

**Files:**
- Create: `Ironclad/scripts/ui/virtualJoystick.gd`
- Create: `Ironclad/scripts/ui/dragController.gd`
- Create: `Ironclad/scripts/ui/battleHudUi.gd`
- Create: `Ironclad/scripts/ui/tutorialOverlay.gd`
- Create: `Ironclad/scenes/battle/battleScene.tscn`
- Test: `Ironclad/tests/testTouchAndTutorial.gd` (wired into `runTests.gd`)

**Interfaces:**
- Consumes: `battleManager`, `fortressCore`, `saveManager`, `gameCatalog`.
- Produces:
  - `virtualJoystick`: tracks explicit `activeTouchIndex: int = -1`, exposes `getMoveVector() -> Vector2` (combining touch stick + WASD/Arrow keys when visible).
  - `dragController`: tracks explicit `dragTouchIndex: int = -1`, exposes `beginCardDrag(kind, id, touchIdx, screenPos)`, `updateDrag(touchIdx, screenPos)`, `endDrag(touchIdx, screenPos)`, `clampToWalkableDeployZone(worldPos) -> Vector2`.
  - `tutorialOverlay`: 5-step guided flow (`observeTurrets`, `deployTroop`, `castSpell`, `commandOrToggleHero`, `pickUpgrade`) + `skipTutorial()` marking `saveManager.markTutorialDone()` and granting starter Gold.
  - `battleScene.tscn`: complete playable battle scene (`Camera2D` zoom `0.8`, Map container, `battleManager`, `battleHudUi`, `virtualJoystick`, `dragController`, `tutorialOverlay`).

- [ ] **Step 1: Write failing tests in `Ironclad/tests/testTouchAndTutorial.gd`**
  - `testMultiTouchIsolation()` (**Review Focus #5**): simulate touch index `0` dragging `virtualJoystick` right (`x > 0.7`) while touch index `1` drags and releases a Spell card; assert touch `1` release casts the spell AND touch `0` joystick vector remains active (`x > 0.7`) untouched; then verify touch `0` release resets joystick to `Vector2.ZERO`.
  - `testDeployClampingAndInstantSpellTap()`: assert Troop drag outside Deploy Zone clamps inside `getDeployRadius()` on walkable ground; assert tapping `fortressDefense` casts immediately.
  - `testTutorialStepsAndSkip()`: assert advancing all 5 steps completes tutorial; assert calling `skipTutorial()` on step 0 immediately sets `tutorialCompleted == true` and awards starter Gold.

- [ ] **Step 2: Run headless tests to confirm failure**
  - Expected: FAIL.

- [ ] **Step 3: Implement `virtualJoystick`, `dragController`, `battleHudUi`, `tutorialOverlay`, and `battleScene.tscn`**
  - Enforce clean hotbar card spacing (zero tag/cost overlap), circular Hero Skill & Ultimate buttons with radial progress overlays, and clear `SKIP TUTORIAL` top-right button on `tutorialLevel`.

- [ ] **Step 4: Run headless tests to confirm PASS**
  - Expected: All 3 test groups PASS.

- [ ] **Step 5: Commit**
  - `git add Ironclad/scripts/ui/virtualJoystick.gd Ironclad/scripts/ui/dragController.gd Ironclad/scripts/ui/battleHudUi.gd Ironclad/scripts/ui/tutorialOverlay.gd Ironclad/scenes/battle/ Ironclad/tests/`
  - `git commit -m "feat: add multi-touch battle HUD, dragController, joystick, and skippable tutorial"`

---

### Task 10: Main Menu, Fortress Hub (Evolution, Facilities, Pads, Armory, Campaign) & Retro Audio

**Files:**
- Create: `Ironclad/scripts/autoload/audioManager.gd`
- Create: `Ironclad/scripts/ui/mainMenuUi.gd`
- Create: `Ironclad/scenes/ui/mainMenu.tscn`
- Create: `Ironclad/scripts/ui/fortressHubUi.gd`
- Create: `Ironclad/scenes/ui/fortressHub.tscn`
- Modify: `Ironclad/project.godot` (set `run/main_scene = "res://scenes/ui/mainMenu.tscn"`, register `audioManager`)
- Test: `Ironclad/tests/testMenusAndHub.gd` (wired into `runTests.gd`)

**Interfaces:**
- Consumes: `saveManager`, `gameCatalog`, `fortressCore`, `battleScene.tscn`.
- Produces:
  - `audioManager`: procedural `AudioStreamGenerator` / synthesized WAV retro SFX (`playClick()`, `playHit()`, `playSpell()`, `playLevelUp()`, `playVictory()`, `setVolume(linear)`).
  - `mainMenu.tscn`: Entry scene routing Play -> `tutorialLevel` when `!saveManager.tutorialCompleted`, else `fortressHub.tscn`; includes Settings modal (Volume, Default Hero Mode, Sandbox Unlock-All toggle, Reset Save).
  - `fortressHub.tscn`: 3 tabs (`Fortress`, `Armory & Loadout`, `Chapter 1 Map`) with live `fortressCore` visual preview reflecting Tier/Wall/Facility/Pad upgrades immediately, roster unlocks, `1 Hero + 3 Troops + 2 Spells` loadout picker, and Level 1-1 / 1-2 / 1-3 launch buttons (plus Replay Tutorial & locked 1-4..1-10 previews).

- [ ] **Step 1: Write failing tests in `Ironclad/tests/testMenusAndHub.gd`**
  - `testMainMenuRouting()`: assert fresh save routes Play -> `tutorialLevel`, completed tutorial routes Play -> `fortressHub`.
  - `testFortressHubUpgradesAndSandbox()`: instantiate `fortressHub.tscn`, verify upgrading Fortress Tier / Wall Spikes / Facility updates live preview & `saveManager`; verify Sandbox Unlock-All enables equipping all 3 Heroes, 8 Troops, 8 Turrets, 8 Spells.

- [ ] **Step 2: Run headless tests to confirm failure**
  - Expected: FAIL.

- [ ] **Step 3: Implement `audioManager.gd`, `mainMenuUi.gd`, `mainMenu.tscn`, `fortressHubUi.gd`, `fortressHub.tscn`, and set `main_scene`**
  - Ensure every UI control uses clean landscape anchors (`1280x720` scaling smoothly to 20:9 phones) with clear pixel-themed borders and readable fonts.

- [ ] **Step 4: Run headless tests to confirm PASS**
  - Expected: `PASS: testMainMenuRouting`, `testFortressHubUpgradesAndSandbox`.

- [ ] **Step 5: Commit**
  - `git add Ironclad/project.godot Ironclad/scripts/autoload/audioManager.gd Ironclad/scripts/ui/ Ironclad/scenes/ui/ Ironclad/tests/`
  - `git commit -m "feat: add main menu, fortress hub evolution UI, campaign select, and retro audio"`

---

### Task 11: Full End-to-End Verification, Live Godot MCP Visual Check & GitHub Push

**Files:**
- Modify: Any polish fixes discovered during live Godot verification.

**Interfaces:**
- Consumes: Complete `Ironclad/` project and `tools/ironcladGodotMcp/`.
- Produces: Fully verified Build 1 repository pushed to `https://github.com/devRockyyalo/Ironclad-`.

- [ ] **Step 1: Run complete headless test suite & 10-frame boot verification across all main scenes**
  - Run: `& "C:\Users\Admin\Downloads\Rock's Folder\Mystica\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe" --headless --path Ironclad --script res://tests/runTests.gd` -> Expected: `0` failures, every task & Review Focus test PASS.
  - Run 10-frame headless boot check on `mainMenu.tscn`, `fortressHub.tscn`, and `battleScene.tscn` via `node tools/ironcladGodotMcp/testMcpBridge.mjs --verify-boot` -> Expected: clean boot with zero GDScript errors or warnings.

- [ ] **Step 2: Launch Godot 4.7.2 Editor + Runtime Bridge and inspect live visual screenshots**
  - Launch Godot via `tools/ironcladGodotMcp` bridge (or Godot binary with `ironcladMcpBridge` active), capture live PNG screenshots of:
    1. Main Menu (`mainMenu.tscn`)
    2. Fortress Hub (`fortressHub.tscn` showing layered Fortress preview & turret pads)
    3. Active Battle (`battleScene.tscn` with central fortress, turrets, enemies, hotbar, and Manual joystick)
  - Visually inspect every screenshot via `read_file` to verify crisp pixel art, zero overlapping text/UI, and readable 16:9 mobile framing. Fix any visual defect found and re-verify.

- [ ] **Step 3: Verify Git hygiene and push to `https://github.com/devRockyyalo/Ironclad-`**
  - Run `git status` and confirm `demo-prototype/`, `.agents/`, and `Ironclad/.godot/` are untracked/ignored.
  - Run `git push -u origin main` (if Git Credential Manager opens the browser OAuth prompt on Rock's screen, inform Rock so he can click Authorize).
  - Verify remote push succeeds cleanly.
