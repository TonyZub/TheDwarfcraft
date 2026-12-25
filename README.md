# Dwarfcraft

**Dwarfcraft** is a simultaneous-turn tactical tavern-brawl roguelite built in **Godot 4.8** (strictly typed GDScript, 2D). Two dwarves secretly lock in their move each round (`Strike > Taunt > Guard > Strike`), manage HP, Stamina, and a signature Torso ability, and fight through a punchy roguelite career where every hero's story shapes the next generation.

> **[Play in Browser → https://tonyzub.github.io/TheDwarfcraft/](https://tonyzub.github.io/TheDwarfcraft/)**
> Portrait 9:16 layout for desktop & mobile · Single-threaded WebGL 2 (no downloads) · Live **English / Russian** toggle

---

## Key Features

- **Simultaneous Tactical Tavern Brawls**
  - Hidden-move triangle (`Strike > Taunt > Guard > Strike`) with a fast decision timer, Stamina economy (`SP`), Guard counter-attacks, and **Round 8 Rage** escalation that guarantees decisive finishes.
  - Every rule, validation check, and damage calculation lives in a single deterministic domain resolver (`CombatResolver`).
- **Procedural Dwarves — `5 × 5 × 5 = 125` Builds**
  - Each dwarf is assembled from a modular 4-layer sprite rig (**Head / Torso + Front Arm / Legs**) using a zero-sum (`0 BP`) stat tradeoff system — horizontal variety with no power creep.
  - **5 Active Torso Abilities:** *Throwing Axe*, *Ale Gulp*, *Stone Stance*, *Headbutt*, and *Ancestral Roast*.
  - **10 Head & Legs Passives:** *Thick Skull*, *Crowd Roar*, *Head-On*, *Candle Focus*, *Royal Boast*, *Iron Stance*, *Light Step*, *Steady Peg*, *First Lunge*, and *Stubborn Grit*.
- **Short Roguelite Career & Dynasty Inheritance**
  - Each dwarf fights until **3 Wins** (*Hall of Valor*) or **3 Losses** (*Retirement*).
  - On retirement, pick **1 part** (Head, Torso, or Legs) to pass down horizontally to the next generation while the other two slots reroll fresh.
  - Review retired champions and veterans in the **Hall of Ancestors** with full local persistence (`user://career_save.json` & `user://settings.json`).
- **Asynchronous Ghost Duels (Zero Server Required)**
  - Export any retired dwarf or ancestor as a compact 32-character **`DC1-...`** challenge code (with CRC-16 integrity check) or a direct shareable link (`https://tonyzub.github.io/TheDwarfcraft/?ghost=DC1-...`).
  - Friends can fight an AI ghost modeled on that dwarf's exact build and career combat habits — completely isolated so Ghost Duels never alter your active career save.
- **Arenas, Audio & Localization**
  - **4 hand-crafted arenas:** Tavern, Brewery, Courtyard, and Mountain Bridge.
  - **3 Suno BGM tracks** (`bgm_menu`, `bgm_brawl_tavern`, `bgm_brawl_stone`) with smooth `0.6s` crossfading, automatic arena pairing, Web Autoplay unlock, and independent **Sound / Music** toggles.
  - **12 procedural 16-bit PCM SFX** synthesized at runtime (`0 KB` external SFX assets in `.pck`) with anti-mash round priority.
  - **Live EN / RU localization** (`TranslationServer` + `content/l10n/strings.csv`), auto-detected from OS/browser locale and switchable at any time.

---

## Controls & How to Play

Designed for effortless **one-tap / mouse-click** play on mobile and desktop:

| Input | Action |
|---|---|
| **Tap / Click** | Lock in your combat action immediately, navigate menus, toggle Sound / Music / Language, or open the Rules overlay |
| **`1` / `2` / `3` / `4`** | Quick-select **Strike** (`1`), **Guard** (`2`), **Taunt** (`3`), or **Torso Ability** (`4`) in duels; choose inherited slot (`1`–`3`) on Retirement |
| **`Enter` / `Space`** | Confirm primary action (Continue, Enter Tavern, Next Duel / Rematch, Confirm Inheritance) |
| **`Esc`** | Close modal overlays or return to the Main Menu (Hall of Ancestors, Ghost Duel dialog / rematch) |

**Round flow:** pick your move before the timer expires (timeout resolves as *Pass* and recovers stamina), watch both dwarves reveal and clash simultaneously, and adapt to your opponent's habits and stamina pool.

---

## Tech Stack

- **Engine:** **Godot 4.8 stable** (standard GDScript build, non-.NET; verified on `4.8.stable.official.6b1d9928d`).
- **Language:** Pure **strictly typed GDScript** (`untyped_declaration = Error`, warnings enabled for `unsafe_*` and `return_value_discarded`). **Zero third-party addons, test frameworks, DI, or ECS.**
- **Renderer:** `gl_compatibility` (**WebGL 2.0 / OpenGL ES 3.0**) — unified pipeline for Desktop, Web (HTML5), and mobile, with both `S3TC/BPTC` and `ETC2/ASTC` VRAM texture compression enabled.
- **Display:** Portrait **9:16 (`720×1280`)** base viewport, `stretch/mode = "canvas_items"`, `stretch/aspect = "keep"` (centered vertical playfield with dark side pillars on wide 16:9/21:9 monitors), `450×800` desktop window override.
- **Web Export:** Single-threaded WebGL 2 (`variant/thread_support = false`) — runs on GitHub Pages, itch.io, and any static host **without `COOP`/`COEP` headers**.

---

## Project Structure

```text
TheDwarfcraft/
├── src/
│   ├── domain/             # Pure RefCounted/Resource logic (no Nodes, scenes, I/O, or hidden RNG)
│   │   ├── combat/         # Single-source-of-truth CombatResolver, DuelState, RoundResult, BalanceConfig
│   │   ├── generation/     # Modular 5x5x5 DwarfPartCatalog & deterministic DwarfGenerator
│   │   ├── career/         # CareerService, DynastyState, inheritance, titles, AncestorRecord
│   │   └── ghost/          # GhostChallenge & CRC-16 GhostCodec (DC1-...)
│   ├── ai/                 # Deterministic bot strategies (Random, 3 Profile bots, GhostBotStrategy)
│   ├── persistence/        # Versioned JSON stores under user:// (CareerSaveStore, SettingsStore)
│   ├── network/            # Transport seam (DuelTransport, LocalBotTransport) & WebGhostLink (?ghost=)
│   ├── application/        # DuelController (FSM + pause), AudioSfxManager (BGM + PCM SFX), L10n
│   ├── presentation/       # Control screens (MainMenu, Birth, Duel, Retirement, Hall, Rules) & DwarfView rig
│   └── main.tscn / .gd     # Root scene composer & screen navigator (including isolated Ghost Duel mode)
├── content/                # Read-only .tres balance/parts/abilities/bots configs & strings.csv l10n
├── assets/                 # 4-layer dwarf sprites, 4 arena backgrounds, 3 Suno BGM .ogg tracks
├── tests/                  # Custom headless test runner (run_tests.gd) + unit & integration suites
├── tools/
│   ├── simulate/           # Headless battle simulator for balance verification (5x5x5, 3x3x3, Core Lab)
│   └── art/                # Sprite cleaning, mannequin, assembly preview & validation scripts
├── docs/                   # Design docs, ADRs, and layer contracts (written in Russian for the core team)
├── export_presets.cfg      # Single-threaded Web export preset
└── .github/workflows/      # Automated test + WebGL 2 GitHub Pages deployment workflow
```

### Architectural Invariants (Web & Mobile Ready)
1. **Single combat resolver:** all combat rules and legality checks live exclusively in `src/domain/combat/`; UI, controller, bots, and the balance simulator only call it.
2. **No threads:** no `Thread` or `WorkerThreadPool` usage, keeping WebGL 2 builds single-threaded without `SharedArrayBuffer` / `COOP` / `COEP`.
3. **Explicit asset loading:** all paths under `res://` use lowercase `snake_case`, and runtime content/music is loaded via explicit registries (`.tres` / path maps) rather than `DirAccess` directory scans.
4. **Immediate `user://` saves & Web Autoplay safety:** saves flush and close `FileAccess` immediately after each state transition, and all audio unlocks cleanly on the first user input gesture.

---

## Development Commands

Run all commands from the **repository root** with the console `godot` 4.8 binary in your `PATH`:

```bash
# 1. Verify engine version (expected: 4.8.stable.*)
godot --version

# 2. Import and validate all project resources
godot --headless --path . --import

# 3. Static syntax & strict-type check on an individual script
godot --headless --path . --check-only --script res://src/main.gd

# 4. Headless smoke boot of the main scene
godot --headless --path . --quit

# 5. Run the full automated unit & integration test suite (exit 0 = PASS)
godot --headless --path . --script res://tests/run_tests.gd

# 6. Run the headless balance simulator (auto-detects 5x5x5 expansion; supports --mode=expansion|variation|core_lab|all)
godot --headless --path . --script res://tools/simulate/run_simulation.gd

# 7. Validate 4-layer dwarf sprites, alpha hygiene, joints, and Web size budgets (Python 3 + Pillow + NumPy)
python tools/art/validate_sprites.py

# 8. Open the Godot editor or run the game locally
godot --path . --editor
godot --path .

# 9. Capture a visual screenshot frame of a scene (save outputs inside sandbox/)
godot --path . --write-movie sandbox/shot.png --quit-after 30 res://src/main.tscn
```

---

## Web Export & GitHub Pages Deployment

The **`Web`** preset in [export_presets.cfg](export_presets.cfg) builds a single-threaded WebGL 2 release package with no `COOP`/`COEP` headers and excludes development directories (`sandbox/*`, `docs/*`, `tests/*`, `tools/*`, `reports/*`).

### Local Web Build & Preview

1. Install the **Godot 4.8 stable** export templates once via **`Editor → Manage Export Templates… → Download and Install`**.
2. Export from the repository root:

```bash
# Bash / macOS / Linux
mkdir -p exports/web
godot --headless --path . --export-release "Web" exports/web/index.html
```

```powershell
# Windows PowerShell
New-Item -ItemType Directory -Force exports/web
godot --headless --path . --export-release "Web" exports/web/index.html
```

3. Serve locally (no special headers required):

```bash
python -m http.server 8000 --directory exports/web
```

Open `http://localhost:8000` in your browser. *(The `exports/` directory is gitignored.)*

### Automated GitHub Pages Deployment

[`.github/workflows/deploy-web-pages.yml`](.github/workflows/deploy-web-pages.yml) runs on pushes to `main` (ignoring `docs/**` and `sandbox/**`) and on manual `workflow_dispatch`:
1. Installs Godot 4.8 and Web export templates (cached).
2. Runs `godot --headless --path . --import` and the full test suite (`tests/run_tests.gd`) — **any test failure blocks deployment**.
3. Exports the single-threaded Web build and publishes it via `actions/deploy-pages` to **`https://tonyzub.github.io/TheDwarfcraft/`** (zero custom secrets required).

To enable on a fork: go to **Settings → Pages → Source → GitHub Actions**, then run the **Deploy Web Build to GitHub Pages** workflow.

### Publishing to itch.io
Zip the contents of `exports/web/` (with `index.html` at the archive root), upload as an **HTML** project, and check *This file will be played in the browser*. Leave *SharedArrayBuffer support* **unchecked**.

---

## Documentation

Project design and architecture documents live in `docs/` *(maintained in Russian)*:
- [docs/GDD.md](docs/GDD.md) — Game Design Document & milestone roadmap.
- [docs/DECISIONS.md](docs/DECISIONS.md) — Architecture & design decision log (`DEC-001`–`DEC-007`).
- Architecture contracts: [Core Lab](docs/architecture/core-lab-contract.md) · [Stage 2 Variation](docs/architecture/stage2-variation-contract.md) · [Stage 3 Career](docs/architecture/stage3-career-contract.md) · [Stage 4 PvE MVP](docs/architecture/stage4-pve-mvp-contract.md) · [Localization EN/RU](docs/architecture/l10n-contract.md) · [Stage 5A Ghost Duels](docs/architecture/stage5a-ghost-duels-contract.md) · [Stage 5B 5×5×5 Expansion](docs/architecture/stage5b-expansion-notes.md).
