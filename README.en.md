# Ashen Lantern (Пепельный Фонарь)

[![CI](https://github.com/A160LKN/ashen-lantern/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/A160LKN/ashen-lantern/actions/workflows/ci.yml) [![License: MIT](https://img.shields.io/badge/license-MIT-3d5f8a)](LICENSE)
[![Demo](https://img.shields.io/badge/play-GitHub_Pages-f2c443)](https://a160lkn.github.io/ashen-lantern/)

[RU](README.md)

A 2D pixel art action-RPG for the browser: dark fantasy, top-down view, atmospheric lighting. The game itself is in Russian.
Stack: **TypeScript + Phaser 3.90 + Vite**. Graphics and sound are generated in code — there are no external assets.

**[▶ Play in the browser](https://a160lkn.github.io/ashen-lantern/)** · [Test documentation](docs/qa/README.md) · [Bug reports](docs/qa/bug-reports/README.md) · [Audit](docs/qa/audit.md) (documentation in Russian)

## Contents

- [About](#about)
- [Testing and quality](#testing-and-quality)
- [Quick start](#quick-start)
- [Controls](#controls)
- [1. Game design document (short)](#1-game-design-document-short)
- [2. Architecture](#2-architecture)
- [3. Implemented mechanics](#3-implemented-mechanics)
- [4. Check results](#4-check-results)
- [5. Limitations](#5-limitations)

## About

- **Purpose:** A browser action-RPG with a full QA cycle.
- **Problem it solves:** Show game testing end to end: from the design document and test plan to E2E tests of a canvas game through a test API.
- **Who it is for:** Players — it runs in the browser; QA engineers in game development.
- **Status:** A playable build is published on GitHub Pages.

## Testing and quality

| What | How much | Where |
| --- | --- | --- |
| Unit and contract tests of game logic (Vitest) | 90 tests, 96.9 % line coverage, 89.1 % branch coverage | [tests/](tests) |
| Playwright E2E scenarios, Chromium and Firefox | 48 scenarios: from the menu to defeating the boss, combat (roll, parry, riposte), gamepad, saves, leaks | [e2e/](e2e) |
| Save file contract | JSON Schema + fuzzing with 500 random inputs | [schemas/](schemas), [tests/saveContract.test.ts](tests/saveContract.test.ts) |
| Static level check | every goal is reachable, with keys and doors simulated | [tests/levels.test.ts](tests/levels.test.ts) |
| Test cases and checklists | 71 cases, 7 checklists | [docs/qa](docs/qa/README.md) |
| Defects found and fixed | 14, each with a bug report and a regression check | [docs/qa/bug-reports](docs/qa/bug-reports/README.md) |
| CI | lint, types, unit tests with coverage thresholds, build, E2E in two browsers; the demo is published only after green CI | [.github/workflows](.github/workflows) |

**A test API for automation.** The game is drawn on a canvas and runs in real time — it cannot be tested through the DOM.
So the dev build and the `?test` parameter expose `window.__ashen`: a state snapshot (health, inventory, enemies and
their AI states), running exactly N frames, teleport, god mode, jumping to a level. Time-dependent checks run frames
synchronously and do not depend on machine speed. The `?profile=name` parameter gives separate storage so tests never
touch the player's saves. More in [docs/qa](docs/qa/README.md#тестовый-api-аналог-чит-консоли).

## Quick start

```bash
npm install
```

```bash
npm run dev          # http://localhost:5173
```

```bash
npm run test:all     # lint, types, unit tests with coverage, E2E
```

Separately: `npm test` (unit), `npm run test:coverage`, `npm run test:e2e` (serves the production build on port 4173),
`npm run build` (build to `dist/`). Before the first E2E run: `npx playwright install chromium firefox`.

**Desktop version (Windows/Linux, Electron):** after `npm run build`, run `cd desktop && npm install && npm start`.
Saves are stored as files, F11 toggles fullscreen, Steam integration is optional. See [desktop/README.md](desktop/README.md) (in Russian).

**Languages:** Russian and English, switch in Settings → Язык / Language (defaults to the system language).

## Controls

| Keyboard / mouse | Gamepad | Action |
|---|---|---|
| WASD / arrows | left stick / d-pad | move |
| Shift: hold / tap | B: hold / tap | run / dodge roll (invulnerable mid-roll) |
| Space / LMB | RB | strike; repeat for a three-hit combo (LMB aims at the cursor) |
| R / MMB | RT / Y | heavy strike — breaks posture faster |
| F / RMB | LB / LT | guard; raised right as a blow lands — parry |
| E | A | interact (NPC, chest, door, shrine, beacon) |
| Q | X | drink from the Ember Flask |
| I / Tab | Back | inventory, stats, quest log |
| Esc | Start | pause |
| Mouse / arrows + Enter | stick + A, B — back | menu navigation |

The soulslike mechanics (roll, parry, posture and riposte, echo, shrine rest) are described in the
[design document](docs/design/GDD.md) (Russian). Current state and roadmap: [PROJECT_STATUS.md](PROJECT_STATUS.md).

---

## 1. Game design document (short)

**Why this choice.** The genre is an *action-RPG with survival elements*: a top-down view reads best in 16×16 pixel art
and leaves room for exploration, combat and enemy AI. The setting is *dark fantasy*: it makes lighting a core mechanic
rather than decoration.

**Story.** The Ashen King has put out the beacons, and darkness is swallowing the world. The Lantern Bearer crosses three
lands, gathers Ember Shards and lights the beacons that open the way forward.

**Game loop.** Explore a level in the dark → fight enemies → collect coins, potions, oil, keys and shards →
upgrade at a shrine → light the beacon → portal to the next level.

**Core mechanic — light.** The lantern burns oil constantly; the light radius depends on how much is left (45–100 %).
Oil is found in the world, in chests and drops from enemies. The "Lantern flame" upgrade widens the radius and slows consumption.

**Levels.**

1. *Smouldering Forest* — dusk, a stream with bridges, ruins with a locked door. Enemies: slimes, skeletons.
2. *Flooded Crypt* — almost total darkness, halls and corridors, two locked doors. Skeletons, ash spirits (ranged).
3. *Citadel of Ash* — lava, two wings, a throne room with the boss. The third shard drops from the Ashen King.

**Progression.** Experience → character levels (+health, +damage, full heal). Coins → 5 upgrades with 5 levels each.
Difficulty rises from level to level (enemy health/damage multipliers) and is chosen in the settings (easy/normal/hard).
Quests: main (shards, beacon, boss) and side quests from NPCs with rewards. 12 achievements.

**Visual style.** 16×16 tiles, ×3 camera (320×180 game pixels on screen), a single palette (`src/graphics/palette.ts`),
silhouette outlines, shadows, a layered world (ground → obstacles → characters sorted by depth → tree crowns →
darkness with stepped "pixel" light pools → additive glow → particles).

---

## 2. Architecture

```
src/
  main.ts                 Phaser configuration, font loading, scene list
  config.ts               constants (sizes, depth layers, save version)
  core/                   no engine dependencies
    StateMachine.ts       generic finite state machine (enemy and boss AI)
    EventBus.ts           game ↔ UI event bus
    rng.ts                deterministic RNG and hashes
  data/                   data — extended without code changes
    levels.ts             ASCII level maps, NPCs, darkness and music parameters
    enemies.ts            enemy stats
    upgrades.ts quests.ts achievements.ts
  world/
    grid.ts               walkability grid, line of sight, A*, flood fill (pure logic)
    levelParser.ts        ASCII map parsing (pure logic)
    LevelBuilder.ts       building the Phaser tilemap, water/lava animation
    Lighting.ts           darkness layer + light sources
  entities/
    Player.ts             controls, running, attack, damage
    Enemy.ts              FSM AI: idle/patrol/chase/attack/return/hurt
    Boss.ts               boss: dormant/chase/slam/ring/summon/dash, 2 phases
  graphics/               procedural pixel art (Canvas)
    tiles.ts characters.ts objects.ts ui.ts palette.ts canvas.ts
    TextureFactory.ts     registering textures and animations in Phaser
  systems/
    GameState.ts          serialisable state and progression rules (pure logic)
    SaveSystem.ts         saves: version, checksum, migration, sanitising
    Quests.ts Achievements.ts Settings.ts Storage.ts
    Audio.ts              WebAudio synthesis: effects, sequencer music, ambience
    Session.ts            current session and scene transitions
  scenes/
    BootScene MenuScene GameScene UIScene overlays.ts (pause, settings, save/load,
    inventory, shrine, achievements, help, defeat, victory)
  ui/widgets.ts           panels, buttons, keyboard navigation
  testing/testHooks.ts    test API (dev or ?test only)
tests/                    Vitest: levels, A*/FSM, progression, loot, saves, schema contract
e2e/                      Playwright: end-to-end scenarios in the browser
schemas/save.schema.json  save file contract
docs/qa/                  test plan, cases, checklists, bug reports, report, audit
```

**Dependencies between systems.** `data` and `core` depend on nothing. `systems/*` (except Audio/Session) and `world/grid`,
`world/levelParser` are pure logic without Phaser, which is why they are covered by tests. `GameScene` ties the world, entities
and systems together by implementing the `EnemyWorld` interface (enemies do not know about the scene). `UIScene` reads `Session`
and listens to `EventBus`.

**How to extend.**
- *A new level* — add an object to `LEVELS` (ASCII map + NPCs). `levels.test.ts` automatically checks that every shard, key,
  door and the beacon are reachable.
- *A new enemy* — an entry in `ENEMIES`, a character in `ENEMY_CHARS`, a sprite in `characters.ts`; behaviour through `attack`
  (`leap` / `melee` / `ranged`) or an `Enemy` subclass.
- *Replacing the graphics with PNG* — load the PNG in `BootScene.preload` with the same key and frame layout
  (characters: 30 frames of 16×16 — 3 directions × 10 frames; boss: 12 frames of 32×32); `TextureFactory` skips keys
  that already exist.

---

## 3. Implemented mechanics

- **Controls:** 8-direction movement, running with stamina, strikes towards the facing direction or the cursor, interaction, potions.
- **Character:** health, stamina, oil, damage/crit, speed, light radius; idle, walk, attack and hurt animations
  (frame + flash + knockback + invulnerability).
- **Combat:** strike arc, critical hits, damage numbers, sparks, camera shake, breakable pots.
- **AI (FSM):** patrolling around a "home", detection by distance and line of sight ("!" marker), chasing directly
  or along an A* path, obstacle avoidance and a stuck detector, attacks with a warning wind-up, losing the target
  after 3 s or when pulled past the "leash" → return home.
  The slime leaps, the skeleton strikes with a sword, the spirit keeps its distance and shoots orbs.
- **Boss:** wakes up on sight, ground slam with an area indicator, fire rings; in phase 2 —
  summoning skeletons, a dash, stronger rings; a health bar and battle music.
- **World:** 3 levels, animated water/lava, bridges, tree crowns drawn over the character, chests, locked doors and keys,
  braziers, shrines, beacon portals, NPCs with dialogue.
- **Progression:** experience and levels, 5 upgrades, main and side quests with rewards, 12 achievements.
- **Interface:** main menu, HUD (bars, counters, quest tracker, hints, notifications, dialogue, boss bar),
  pause, inventory/log, shrine, settings, save/load (autosave slot + 3 manual slots, deletion),
  achievements, "How to play", defeat and victory screens. Everything works with mouse and keyboard.
- **Sound:** procedural music for the menu, each level, the boss and victory; footsteps, strikes, damage, pickups, buttons and more;
  background ambience (wind and crickets / drips / rumble and crackle). Separate music and effects volume.
- **Saves:** level, stats, upgrades, inventory, quests, statistics, state of level objects,
  checkpoint. Autosave on entering a level, at a shrine, after a beacon and after the boss.
  Corrupted saves (broken JSON, wrong checksum, future version) are detected and marked;
  the old v1 format is migrated; out-of-range values are clamped.
  Achievements and death/victory statistics live in a profile shared by all saves.

---

## 4. Check results

Current results are in the [test report](docs/qa/test-report.md) and in the
[CI](https://github.com/A160LKN/ashen-lantern/actions/workflows/ci.yml) runs.

## 5. Limitations

- The hero's position is saved as the last checkpoint (a shrine or the start of the level), not exact coordinates;
  enemies respawn on load, picked-up items and opened objects do not.
- Sound is synthesised on the fly: it is there, but as simple chiptune timbres rather than recorded tracks.
  Sound does not start before the first key press or click (browser policy).
- Real FPS on a typical PC and playthroughs by players were not measured; balance (damage, boss health, prices) was set
  by calculation, not playtests. Sound was not checked by ear. What exactly is not covered is in the [traceability matrix](docs/qa/traceability.md).
- Touch controls are not supported. The gamepad is covered by tests with a virtual controller; not yet checked on real controllers.

## Authorship and license

© 2026 Aibol Kazbayev. The source code is available under the MIT License ([LICENSE](LICENSE)): you may use, modify and distribute it provided the copyright notice is kept. The project name and visual identity are not licensed.

Questions and suggestions — [aibolkazbayev@gmail.com](mailto:aibolkazbayev@gmail.com) · [LinkedIn](https://www.linkedin.com/in/aibolkazbayev/). Vulnerabilities — see the [security policy](https://github.com/A160LKN/.github/blob/main/SECURITY.md).
