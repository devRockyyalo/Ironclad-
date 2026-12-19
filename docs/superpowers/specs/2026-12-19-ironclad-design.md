# Ironclad - Build 1 Game Design & Architecture Specification

**Date:** 2026-12-19  
**Project Title:** Ironclad  
**Target Platform:** Android (Landscape 16:9, verified in Godot + `export_presets.cfg` ready)  
**Engine:** Godot 4.7.2 (Pure GDScript)  
**Art Style:** Detailed ~64x64 Pixel Art (with seamless 64x64 procedural placeholder fallback)  
**Status:** Ready for User Approval

---

## 1. Intent & Vision

**Ironclad** is a chaotic, 360-degree mobile pixel-art fortress survival game. Each battle centers on the player's evolving fortress in a 3/4 top-down arena while waves of enemies swarm in from around the map.

The game fuses two loops:
1. **Permanent Fortress Growth (Meta Hub):** Between battles, players spend earned Gold to visually and mechanically evolve their Fortress (size/tier, walls, and interior facilities) and unlock new Heroes, Troops, Turrets, and Spells.
2. **Chaotic Tactical Survival + Roguelite Combos (In-Run):** During combat, players deploy defensive troops into a deploy zone around the fortress, command their Hero (via tactical drag-and-drop or a live toggle to direct manual control), fire Hero skills and ultimates, and cast spells from a bottom hotbar. Leveling up mid-run pauses the action to pick random upgrades and rare cross-system **Combo Synergies** that tie turrets, troops, hero, and spells together.

Long-term vision: Multi-chapter campaign where every chapter has a distinct terrain mechanic and 10 unique levels culminating in an enemy base/boss siege. **Build 1** delivers the complete playable vertical slice and modular OOP foundation for the full game.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals (Build 1 Scope)
- **Full Core Loop:** Main Menu -> Skippable Tutorial Level (auto-launched on first play) -> Fortress Hub & Level Select -> Levels 1-1, 1-2, and 1-3 -> Post-run Gold reward -> Meta Upgrades -> Replay/Progress.
- **Complete Build 1 Content Roster:**
  - **3 Heroes** (Knight, Archer, Summoner), each with 1 Basic Skill and 1 Ultimate.
  - **8 Troops** (Warrior, Archer, Spearman, Healer, Gunman, Shield Tank, Elemental Mage, Spitter Drake).
  - **8 Turrets** (Archer Tower, Heavy Cannon, Frost Spire, Flame Brazier, Lightning Coil, Heavy Ballista, Siege Mortar, War Banner Tower).
  - **8 Skills/Spells** (Frost Blast, Fire Nova, Meteor, Arrow Shower, Fortress Defense, Turret Overclock, Battle Enrage, Divine Blessing).
  - **3 Fortress Visual Tiers** (Tier 1 Timber Outpost -> Tier 2 Stone Bastion -> Tier 3 Iron Citadel), **2 Wall Upgrade Tracks** (Reinforce & Spikes), and **5 Interior Facilities** (Barracks, Blacksmith Forge, Arcane Obelisk, Apothecary Shrine, Hero Hall).
- **Fixed Run Hotbar:** `1 Hero + 3 Troops + 2 Spells` chosen before entering a battle, plus Hero Basic Skill and Ultimate triggers.
- **Dual Hero Control:** Tactical drag-and-drop rally point by default, plus a live HUD toggle to Manual Hero Control (virtual thumbstick on Android, WASD/Arrow keys on desktop).
- **Modular OOP Architecture:** Data-driven custom GDScript `Resource` templates (`camelCase`) so future chapters, levels, and units require zero hardcoded switch/`if-else` chains.
- **Tooling & Verification:** `GodotPrompter` skills installed locally, dedicated `ironcladGodotMcp` bridge (adapted from the local `Sanctarium` MCP architecture), automated Godot headless unit/simulation tests, Android export configuration ready, and Git/GitHub public repository workflow.

### Non-Goals (Out of Scope for Build 1)
- Levels 1-4 through 1-10 and Chapters 2+ (data templates support them, but only Tutorial + Levels 1-1, 1-2, 1-3 are authored in Build 1).
- Permanent Gold stat-leveling (Lv 1-5) for individual Heroes, Troops, Turrets, and Spells (template scaffolding is included; Build 1 Gold meta-upgrades focus on Fortress Tier, Walls, Facilities, and unlocking the roster).
- Compiling and sideloading an Android `.apk` (Android SDK/JDK/non-Mono export templates follow immediately after Build 1 verification in Godot).
- Online multiplayer, cloud saves, accounts, leaderboards, ads, or in-app purchases.
- Cutscenes, branching dialogue, or voice acting.

### Anti-Goals (Failure Conditions)
- **Unreadable Mobile Controls:** Tiny touch targets, overlapping hotbar labels, or thumb-blocking layouts on landscape phones.
- **Monolithic Spaghetti Code:** Hardcoding hero, troop, turret, or spell behavior in giant `if/else` chains instead of modular OOP templates and components.
- **Blurry Pixel Art or Stalled Art Production:** Non-nearest filtering, mismatched pixel density, or letting image-generation quota limits block Build 1 completion.
- **Frame Drops Under Swarm Load:** Unpooled projectiles/VFX or uncapped troop spawning causing mobile lag.

---

## 3. Constraints & Coding Standards

- **Engine Binary (Exact Local Path):**
  - Editor: `C:\Users\Admin\Downloads\Rock's Folder\Mystica\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64.exe`
  - Console: `C:\Users\Admin\Downloads\Rock's Folder\Mystica\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe`
  - Scripting language: Pure GDScript.
- **Coding Style (Mandatory User Rules):**
  - Modular Object-Oriented Programming (OOP) separating data (`Resource` templates), behavior (`components`), entities, systems, and UI.
  - Simple, clean, human-readable, easily changeable syntax.
  - **`camelCase`** naming for class names, objects, variables, functions, and file identifiers (e.g., `heroUnit`, `turretTemplate`, `healthComponent`, `fortressCore`).
  - Short, concise comments labeling every section and key UI/logic block.
  - Advanced shader/animation code is permitted when clearly labeled by section.
- **Workspace Hygiene:** The existing throwaway `demo-prototype/` browser spike remains untouched and excluded from Git so it never mixes with the real `Ironclad/` Godot project.

---

## 4. Approaches Considered & Picked

1. **Approach A: Pure GDScript + Modular `Resource` Architecture + Early 64x64 Art Pipeline (PICKED)**
   - Pure GDScript `class_name` OOP modules + `.tres` `Resource` templates, reusable node components, `GodotPrompter` skills, dedicated `ironcladGodotMcp` bridge, and 64x64 pixel art generated via `image-generator` + pixel-cleaning script (with seamless 64x64 procedural pixel placeholders wherever image-generation limits apply).
   - *Why picked:* Cleanest readable code, zero C# compile delay, smooth Android export path without Mono runtime overhead, and locking real 64x64 sprites early keeps fortress pad spacing and mobile touch targets accurately sized from day one.
2. **Approach B: C# (.NET) Core + Godot 4.7.2 Mono Scene Wrappers (Rejected)**
   - Mirrors the user's `Sanctarium` C# stack with `dotnet test`. Rejected because GDScript offers faster iteration, simpler syntax, and cleaner Android export without .NET/Mono overhead.
3. **Approach C: Pure GDScript Mechanics-First, Detailed Art Pass Second (Rejected)**
   - Defers all detailed 64x64 art until after mechanics finish. Rejected in favor of locking priority 64x64 sprites and Fortress layers early while using clean 64x64 drop-in placeholders for remaining units if generation limits are reached.

---

## 5. Detailed Gameplay & Systems Design

### 5.1 Arena Scale, Camera & Spatial Layout
- **Fixed Single-Screen Arena (User Confirmed):** A static `Camera2D` zoomed to `0.8` displays a fixed **`1600x900` logical battlefield** inside the `1280x720` (`canvas_items`, `expand`) base viewport. Players always see all 360 degrees of the siege with zero camera-pan gesture conflicts against card dragging.
- **Spawn Bounds on Wide Android Screens (Gemi Call):** Enemy spawn boundaries stay locked to the fixed `1600x900` logical world rectangle (not stretched viewport edges), so 20:9 Android phones display scenic outer border terrain without altering wave timing or balance.
- **Fortress & Courtyard Spatial Fit (Gemi Call):**
  - Central Fortress Keep (`128x128` layered pixel-art asset) sits at logical coordinates `(800, 395)`, leaving generous room above the bottom hotbar (`~130` logical units tall at screen bottom) and below the top HUD (`~85` logical units tall).
  - **Interior Facility Slots (1 / 2 / 3):** Placed inside the courtyard immediately flanking the Keep (`~78` logical units from center: South-West, South-East, North-Center) so all 3 facilities stay clearly visible without covering the Keep.
  - **Turret Pads (4 / 6 / 8):** Arranged evenly on an outer battlement ring (`~135` logical units from center) with generous spacing so `64x64` turrets never overlap visually.
  - **Deploy Zone Ring:** `205 / 225 / 245` logical units radius (Tier 1 / 2 / 3), sitting comfortably inside the `1600x900` visible battlefield between the Top HUD and Bottom Hotbar.

### 5.2 Screen Flow, Controls & Combat Rules
1. **Main Menu (`mainMenu.tscn`):** Title art ("IRONCLAD"), `Play` (auto-launches `tutorialLevel` on a fresh save, otherwise opens `fortressHub`), `Settings` (audio sliders, default hero control mode, Sandbox "Unlock All" test toggle, reset save).
2. **Skippable Tutorial (`tutorialLevel`):** Auto-launched on a fresh save with a prominent `SKIP TUTORIAL` button at top-right. Guided 5-step overlay teaching: (a) turrets auto-defend, (b) drag a Troop into the dashed deploy zone, (c) drag an AoE Spell onto enemies, (d) move Hero via drag OR toggle Manual Control + tap Hero Skill, (e) pick a Level-Up Upgrade card. Completing or skipping awards starter Gold and enters `fortressHub`.
3. **Fortress Hub (`fortressHub.tscn`):**
   - **Fortress Tab:** Interactive visual preview of the Fortress showing live Tier, Wall Reinforce/Spikes overlays, slotted Facilities, and Turret Pads. Spend Gold to upgrade Fortress Tier (1-3), Wall Reinforce (0-3), Wall Spikes (0-3), and unlock/slot/upgrade Facilities (Lv 1-3). Tap any unlocked Turret Pad to mount any unlocked Turret.
   - **Armory & Loadout Tab:** Unlock Heroes, Troops, Turrets, and Spells with Gold; equip `1 Hero + 3 Troops + 2 Spells` for the active hotbar. *(Build 1 focuses on unlocking the roster plus Fortress/Wall/Facility upgrades; permanent unit leveling is deferred to Build 2.)*
   - **Chapter Map / Level Select:** Chapter 1 ("Greenwood Frontier") showing playable Levels 1-1, 1-2, and 1-3 plus locked preview nodes for Levels 1-4..1-10.
4. **Battle Scene (`battleScene.tscn`):**
   - **Top HUD:** Fortress HP + armor badge, Level & XP bar, Chapter/Level/Wave indicator, Boss HP bar (when active), `HERO: TACTICAL / MANUAL` toggle, `2x Speed` toggle (Gemi call), and `Pause` button.
   - **Bottom Hotbar:** Energy bar + active troop counter (`Troops: X/16`) + `1 Hero card + 3 Troop cards + 2 Spell cards`, plus two circular **Hero Action Buttons** docked on the right side of the hotbar (Gemi call): **Basic Skill** (cooldown sweep) and **Ultimate** (0-100% charge ring).
   - **Multi-Touch & Dual Hero Controls:**
     - **Tactical Mode (Default):** Dragging the Hero card (or dragging the Hero directly on the arena) sets a rally flag anywhere on walkable ground. Hero auto-intercepts nearby enemies around the rally point.
     - **Manual Mode (`HERO: MANUAL`):** Reveals left-thumb virtual joystick (desktop also supports WASD/Arrows). Heroes **auto-attack while moving** (Gemi call) so mobile kiting feels responsive without a separate attack button. Multi-touch pointer IDs allow steering with the left thumb while dragging cards or tapping Skills/Ultimates with the right thumb.
     - **Hero Ultimate Charge (Gemi Call):** Fills from Hero attacks (+4%), Hero/Minion kills (+8%), and a steady passive trickle (+2%/sec), scaled by `heroHallFacility`.
   - **Drag & Drop Rules:**
     - Dragging a Troop card highlights the circular **Deploy Zone** and clamps drops to the nearest walkable spot inside that ring.
     - Dragging an AoE Spell (`dragAoe`) previews the radius reticle anywhere on the battlefield and casts on release.
     - Tapping an Instant Buff Spell (`instantGlobal`) activates immediately (dragging and releasing onto the battlefield also casts it).
   - **Troop AI, Taunt & Population Cap (Gemi Calls):**
     - Deployed troops guard around their drop position with a `200px` enemy-intercept leash and return to post when clear (Barracks free Warriors guard the south gate).
     - Enemies engage nearby defenders within `65px`; `tankTroop` radiates a `135px` high-priority taunt radius so swarms lock onto Tanks instead of walking past to the Fortress.
     - **Active Troop Cap:** `16` simultaneous player troops (prevents infinite Healer+Barracks performance spikes on mobile). Summoner minions use a separate cap (`3` small minions + `1` Colossal Golem).
   - **Terrain Pathfinding & Frontier Barricades (Gemi Calls):**
     - Each map scene includes a baked `NavigationRegion2D` for ground obstacles (trees, boulders, Level 1-2 road bottlenecks). Ground units route cleanly around obstacles via `NavigationAgent2D`; flying units (`harpyScout`, `drakeTroop`) steer directly over obstacles.
     - Chapter 1 **Frontier Barricades** are destructible wooden barriers (`150 HP`, positioned along map roads, non-repairable mid-run, reset each battle) that halt approaching ground enemies briefly until broken.
   - **Drops & Economy Collection (Gemi Call):**
     - **Auto-collected on kill:** Energy adds immediately; XP gems pop visually and magnetize into the Fortress after `0.35s`; per-enemy `goldDrop` tallies into the end-of-run payout alongside `firstClearGold` / `replayGold` (defeat keeps collected kill Gold plus partial wave Gold).

### 5.3 Fortress Evolution, Walls & Facilities

| Fortress Tier | Visual Style (Layered 64x64) | Max HP | Base Armor | Turret Pads (Free w/ Tier) | Facility Slots | Deploy Radius | Upgrade Cost (Gemi Call) |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Tier 1: Timber Outpost** | Wood palisades, compact stone keep | 500 | 0% | 4 | 1 | 205 px | Starter |
| **Tier 2: Stone Bastion** | Reinforced stone battlements, taller keep | 800 | 12% | 6 | 2 | 225 px | 220 Gold |
| **Tier 3: Iron Citadel** | Iron-plated fortress, red/gold war banners | 1200 | 25% | 8 | 3 | 245 px | 500 Gold |

- **Turret Pad & Duplicate Rules (Gemi Calls):** All 4 / 6 / 8 pads unlock automatically with each Fortress Tier (no separate pad fee). Duplicate unlocked turrets may be mounted on multiple pads; multiple `bannerTower` auras do **not** stack (highest active aura bonus applies).
- **Wall Upgrade Tracks (Meta, Levels 0-3):**
  - `wallReinforce`: +100 Max HP and +5% Armor per level; adds visible reinforced stone/iron wall trim.
  - `wallSpikes`: Deals `8 / 16 / 26` thorns damage to melee attackers hitting the Fortress; adds visible iron spike overlays.
- **Interior Facilities (5 Types, Levels 1-3):**
  1. `barracksFacility`: +12/24/36% Troop HP & Damage; auto-spawns 1 free Warrior every `20 / 17 / 14s` at south gate (respecting 16-troop cap).
  2. `forgeFacility`: +12/24/36% Turret Damage and +10/18/26% Turret Fire Rate.
  3. `obeliskFacility`: +20/35/50% Energy Regen and -10/18/25% Spell Cooldowns.
  4. `shrineFacility`: Repairs Fortress for `8 / 14 / 22 HP` every 3s and heals Hero/Troops inside the deploy zone for `6 / 11 / 16 HP` every 3s.
  5. `heroHallFacility`: +25/45/65% Hero Ultimate charge speed and -20/35/50% Hero respawn timer.

### 5.4 Modular Data Template Schemas (`Resource` Classes)

All templates inherit Godot `Resource` and use `camelCase` identifiers.

1. **`combatStatsTemplate` (Base Resource):** `id`, `displayName`, `description`, `spriteSheet: Texture2D`, `iconTexture: Texture2D`, `maxHp`, `armorPercent`, `moveSpeed`, `attackDamage`, `attackRate`, `attackRange`, `attackMode` (`melee`, `ranged`, `magic`, `heal`), `damageElement` (`physical`, `fire`, `frost`, `lightning`, `holy`), `isFlying`, `canHitFlying`, `collisionRadius`.
2. **`heroTemplate` (Extends `combatStatsTemplate`):** `lifestealPercent`, `respawnTime`, `activeSkillId`, `activeSkillName`, `activeSkillCooldown`, `ultimateId`, `ultimateName`, `ultimateChargeNeeded`, `ultimateDuration`, `unlockCostGold`, plus Build 2 scaffolding fields `metaHpPerLevel`, `metaDamagePerLevel`.
3. **`troopTemplate` (Extends `combatStatsTemplate`):** `energyCost`, `squadCount`, `deployCooldown`, `targetPriority` (`nearest`, `lowestAllyHp`, `strongest`), `healAmount`, `armorPiercePercent`, `aggroRadius`, `statusOnHit`, `knockbackForce`, `unlockCostGold`.
4. **`turretTemplate` (Resource):** `id`, `displayName`, `baseTexture: Texture2D`, `headTexture: Texture2D`, `iconTexture: Texture2D`, `damage`, `fireRate`, `range`, `minRange`, `projectileSpeed`, `splashRadius`, `pierceCount`, `chainCount`, `bossDamageMult`, `statusOnHit`, `statusDuration`, `statusPower`, `canHitFlying`, `isAuraTower`, `auraRadius`, `auraTurretSpeedBonus`, `auraAllyDamageBonus`, `unlockCostGold`.
5. **`spellTemplate` (Resource):** `id`, `displayName`, `description`, `iconTexture: Texture2D`, `targetMode` (`dragAoe`, `instantGlobal`), `cooldown`, `radius`, `damage`, `tickDamage`, `duration`, `telegraphDelay`, `canHitFlying`, `statusEffect`, `statusDuration`, `buffType`, `buffAmount`, `unlockCostGold`.
6. **`fortressTierTemplate`, `facilityTemplate`, `enemyTemplate`, `levelTemplate`, `upgradeCardTemplate`:** Modular data resources driving Fortress evolution, Facilities, Enemies, Levels/Waves, and In-Run Upgrade Cards.

### 5.5 Build 1 Content Roster

- **Starter Unlocks (Fresh Save, Gemi Call):** Tier 1 Timber Outpost, `knightHero`, `warriorTroop`, `archerTroop`, `spearmanTroop`, `archerTower`, `cannonTower`, `fireNova`, `fortressDefense`, `barracksFacility`. *(Plus a Settings "Unlock All Sandbox" toggle for quick testing.)*
- **3 Heroes:**
  1. `knightHero` (Starter): 320 HP, 20% Armor, 28 Dmg, 1.25/s, Melee (50). Skill: *Sword Wave* (piercing arc, 6s CD). Ult: *Aegis Overdrive* (+45% Dmg, +35% Speed, +30% Armor, 25% Lifesteal for 8s).
  2. `archerHero` (150 Gold): 200 HP, 5% Armor, 22 Dmg, 1.6/s, Ranged (250, hits air). Skill: *Multishot* (5-arrow cone, 5.5s CD). Ult: *Arrow Flurry* (3.5s rapid 3x speed piercing barrage).
  3. `summonerHero` (200 Gold): 210 HP, 10% Armor, 18 Dmg, 1.2/s, Magic (220, hits air). Skill: *Summon Minion* (spawns battle imp, max 3 active, 7s CD). Ult: *Colossal Golem* (summons giant tanky AoE slam Golem for 18s).
- **8 Troops:** `warriorTroop` (25E, x2), `archerTroop` (30E, x2, hits air), `spearmanTroop` (32E, x2, 40% armor pierce), `healerTroop` (35E, x1, heals lowest-HP ally), `gunmanTroop` (38E, x1, heavy short-range burst + knockback, hits air), `tankTroop` (45E, x1, 320 HP, 35% Armor, 135px taunt), `mageTroop` (40E, x1, cycles Fire/Frost/Lightning bolts), `drakeTroop` (42E, x1, **Flying**, acid spit lowers enemy armor).
- **8 Turrets (Ranges scaled for `1600x900` arena):**
  1. `archerTower` (16 Dmg, 1.6/s, Range 300, hits air)
  2. `cannonTower` (34 Dmg, 0.6/s, Range 265, Splash 72, ground)
  3. `frostSpire` (12 Dmg, 1.0/s, Range 260, Splash 56, 45% slow 2.5s, hits air)
  4. `flameBrazier` (12 Dmg, 2.1/s, Range 235, 8 burn DPS for 3s)
  5. `lightningCoil` (22 Dmg, 0.85/s, Range 270, Chain 3, hits air)
  6. `ballistaTower` (45 Dmg, 0.5/s, Range 390, Pierce 3, +50% boss dmg)
  7. `mortarTower` (52 Dmg, 0.38/s, MinRange 140 / MaxRange 410, Splash 95)
  8. `bannerTower` (Aura Range 185, +20% nearby Turret speed & +20% Hero/Troop dmg, non-stacking)
- **8 Skills/Spells:** `fireNova` (Drag AoE, 7s), `fortressDefense` (Instant, 12s, +50% armor + thorns), `frostBlast` (Drag AoE, 8s, freeze 2.8s), `arrowShower` (Drag AoE, 9s, 3s rain, hits air), `turretOverclock` (Instant, 11s, +55% turret speed), `battleEnrage` (Instant, 12s, +40% dmg & +30% speed to Hero/Troops), `meteorSpell` (Drag AoE, 13s, 0.8s telegraph + 165 Dmg + stun), `divineBlessing` (Instant, 16s, Troops invincible 3s).
- **Enemies & Build 1 Levels:**
  - *6 Enemies:* `goblinRaider`, `direWolf`, `armoredOrc`, `hexArcher` (ranged), `harpyScout` (flying), `ironRamBoss` (Level 1-3 Boss with ground slam & goblin summon).
  - *4 Playable Maps:* `tutorialLevel` (skippable guided wave), `level1_1` (Meadow Outskirts, open 360-degree + Frontier Barricades), `level1_2` (Crossroad Watch, 2 rocky/wooded bottlenecks + `hexArcher` & `harpyScout`), `level1_3` (Siege of the Iron Ram, 5 waves culminating in `ironRamBoss`).
- **In-Run Roguelite Upgrades (14 Cards: 8 Standard + 6 Purple Combo Synergies):**
  - *Combos:* Blazing Volleys (Spells ignite Turrets), Shatter Focus (Chilled/Frozen take +60% crit from Turrets/Troops), Vanguard Rally (Deploying Troops heals Hero + shockwave), Blessed Steel (Buff Spells shield Troops), Overcharged Summons (Hero Skill reduces Spell CDs by 1s), Siege Thorns (Fortress damage grants burst Energy).

---

## 6. Technical Architecture, Art Contract & Tooling

### 6.1 Directory & Repository Layout
- **Git Repository Root (User Confirmed Option A):** Workspace root `c:\Users\Admin\Downloads\Rock's Folder\Random Tower or fortress game` connected to `https://github.com/devRockyyalo/Ironclad-.git` (`user.name = "Rock devRockyyalo"`, `user.email = "rockalojado06@gmail.com"`).
- **`.gitignore` (Gemi Call):** Excludes `demo-prototype/` (throwaway spike), `.agents/` (third-party `GodotPrompter` clone), `Ironclad/.godot/`, build/export artifacts, and OS temp files, keeping `Ironclad/`, `docs/`, and `tools/ironcladGodotMcp/` clean in the public repo.

```text
Random Tower or fortress game/
  .gitignore
  docs/superpowers/specs/      # Design specifications & plans
  tools/ironcladGodotMcp/      # Dedicated GDScript Godot 4.7 MCP server (ports 6852/6853)
  Ironclad/                    # Real Godot 4.7.2 Project (Pure GDScript)
    project.godot
    export_presets.cfg         # Pre-configured Android landscape export preset
    addons/ironcladMcpBridge/  # EditorPlugin + Runtime TCP bridge
    assets/
      sprites/                 # 64x64 sprite sheets (fortress/, heroes/, troops/, turrets/, enemies/, ui/)
      shaders/                 # 2D pixel shaders (hitFlash, freezeTint, burnGlow, blessingAura)
    resources/                 # .tres instances for all templates
    scripts/
      autoload/                # saveManager.gd, gameCatalog.gd, audioManager.gd
      resources/               # Custom Resource classes (camelCase)
      components/              # healthComponent.gd, statusEffectComponent.gd, targetingComponent.gd, combatComponent.gd
      entities/                # fortressCore.gd, turretUnit.gd, heroUnit.gd, troopUnit.gd, enemyUnit.gd, projectileUnit.gd, barricadeUnit.gd
      systems/                 # battleManager.gd, waveSpawner.gd, spellSystem.gd, upgradeSystem.gd, facilitySystem.gd, spriteSheetHelper.gd
      ui/                      # mainMenuUi.gd, fortressHubUi.gd, battleHudUi.gd, dragController.gd, virtualJoystick.gd, tutorialOverlay.gd
    scenes/                    # Modular .tscn scenes mirroring scripts/
    tests/                     # Automated Godot headless test suite (runTests.gd)
```

### 6.2 64x64 Pixel Art & Sprite Sheet Contract (Gemi Call + User Fallback)
- **Standard Unit Sheet Layout:** `256x192` PNG (`4 cols x 3 rows` of `64x64` frames: Row 0 Idle, Row 1 Move, Row 2 Attack) parsed by `spriteSheetHelper.gd` into `AnimatedSprite2D` (`flip_h` for facing). Single-frame `64x64` sprites/placeholders populate Frame `(0,0)` and receive procedural bob/squash/recoil so replacing any placeholder with a full animated sheet is a zero-code file drop-in.
- **Turret Split:** Static `64x64` turret base + separate `64x64` rotating/facing head sprite.
- **Fortress Layered Assembly:** `128x128` Keep + Wall layer + Wall Reinforce overlay + Wall Spikes overlay + 3 courtyard Facility sprite anchors + 8 outer Turret Pad markers.
- **Production Strategy:** Generate priority showcase sprites (Fortress Tiers 1-3, 3 Heroes, Iron Ram Boss, terrain tiles) via `image-generator` + local Node pixel-cleaner script; generate crisp, distinct `64x64` procedural pixel-art PNGs for all remaining units/turrets/icons whenever generation limits apply so Build 1 is never blocked.

### 6.3 Dedicated `ironcladGodotMcp`, `GodotPrompter` & Verification
- **`GodotPrompter`:** Cloned locally into `.agents/skills/godot-prompter` (non-blocking fallback to built-in Godot 4.7 standards if network fails).
- **`ironcladGodotMcp`:** Cloned and adapted from `C:\Users\Admin\Downloads\Rock's Folder\Mystica\tools\sanctariumGodotMcp\` into `tools/ironcladGodotMcp/` + `Ironclad/addons/ironcladMcpBridge/` using ports `6852` (Editor) and `6853` (Runtime) so it never collides with `Sanctarium`.
- **Automated Verification:** Headless GDScript test runner (`Godot_v4.7.2-stable_mono_win64_console.exe --headless --path Ironclad --script res://tests/runTests.gd`) verifying combat math, armor/lifesteal/status effects, upgrade stacking, wave progression, and save/load serialization, plus a 10-frame headless boot check and live visual screenshots via MCP.

---

## 7. Left to the Builder

The builder may decide the following implementation details without coming back to the user:
- Exact internal Godot node hierarchies inside sub-scenes (maintaining modular OOP component composition and `camelCase`).
- Exact Gold cost tuning across Tutorial and Levels 1-1 to 1-3 (target pacing: clearing Tutorial + 1-1 affords 1-2 unlocks or a wall upgrade; clearing through 1-3 affords Tier 2 Stone Bastion plus several new units).
- Exact wave enemy counts and spawn timing curves matching each level's stated theme.
- Lightweight synthesized retro SFX, particles, and hit-stop/screen-shake polish values.
- Save file JSON schema versioning (`user://ironclad_save.json`).
