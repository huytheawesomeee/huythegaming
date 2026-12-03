# Plan: Steam incremental game with animated 2D graphics

## Context

The user wants to build a 2D incremental (idle/clicker) game to publish on Steam. The repo `huytheawesomeee/huythegaming` (checked out at `/home/user/huythegaming`, branch `master`) is empty: no files and no commits. This is a greenfield project, so the plan covers engine choice, project layout, the core game loop, animation pipeline, Steam integration, and a path to release.

## Recommended approach

**Engine: Godot 4 (GDScript), 2D renderer.**
- Free, open source, no royalties, and first-class 2D tooling (AnimatedSprite2D, AnimationPlayer, Tweens, particles, shaders).
- Exports to Windows, Linux and macOS. Steam integration via the GodotSteam addon (GDExtension) for achievements, cloud saves, and the overlay.
- Lightweight for an incremental game, which is mostly UI and numbers. Alternative: Unity 2D (larger ecosystem, Steamworks.NET) if the user already knows C#.

**Game architecture (engine-agnostic principles):**
- **Data-driven content.** Resources, generators, upgrades, and achievements are defined in data files (JSON or Godot `.tres` Resources), not hardcoded. Balancing becomes an edit to data, not code.
- **Pure game-state core.** Currency, production rates, and upgrade logic live in plain classes with no UI references. This makes them unit-testable.
- **Tick-based simulation.** A fixed-step tick (e.g. 10 Hz) drives production, decoupled from rendering frame rate. Offline progress is computed from elapsed wall-clock time on load.
- **Big-number handling.** Incremental games exceed float precision quickly. Use a big-number type (mantissa plus exponent) from the start.
- **Save system.** Versioned JSON save with a migration hook, written atomically (temp file, then rename). Autosave on an interval and on quit.

**Proposed project layout (Godot):**
```
huythegaming/
  project.godot
  core/            # pure logic: big-number, state, tick, save/load (unit-tested)
  data/            # generators, upgrades, achievements (data files)
  scenes/          # main, generator row, upgrade panel, HUD
  art/             # source sprites, sprite sheets, animation frames
  audio/
  steam/           # GodotSteam wrapper: achievements, cloud save, init
  tests/           # GUT unit tests for core/
  docs/            # design notes, balance sheet
```

**Animated 2D graphics pipeline:**
- Use sprite sheets or frame-based `AnimatedSprite2D` for character and object animation (idle, production, pop-up on purchase).
- Use Tweens for UI juice: number count-up, button squash, floating "+X" text, screen shake on milestones.
- Use GPU particles for production feedback. Keep particle counts capped for low-end hardware.
- Pick one consistent art style and resolution (e.g. 64 or 128 px base) so assets stay coherent and cheap to produce.

**Steam release path:**
- Steamworks partner account, app ID, and a store page (capsule art, trailer, screenshots). Store page should be live well before release, because wishlists drive launch visibility.
- Integrate the Steam SDK via GodotSteam; add achievements and cloud saves early, since they are hard to retrofit.
- Export builds per platform, then upload with SteamCMD via depot build scripts (a `steam/` build config checked into the repo, without credentials).
- Playtest with a Steam Playtest or a Next Fest demo.

## Milestones

1. **Foundation.** Create the Godot project, folder layout, git ignore for Godot, a CI check that runs the unit tests, and a README. Done when the empty project opens and the tests run.
2. **Core loop (vertical slice, no art).** Currency, one generator, buy-with-cost scaling, tick loop, big-number formatting, and save/load with offline progress. Done when the loop works from a fresh save and survives a restart.
3. **Content and progression.** 8–12 generators, upgrades and multipliers, prestige or reset layer, milestones. Balance sheet in `docs/`.
4. **Animated 2D presentation.** Placeholder art replaced with first sprite set, idle and production animations, Tween-based juice, particles, sound hooks.
5. **Steam integration.** GodotSteam init, achievements, cloud save, overlay check, Steam Deck controller and resolution pass.
6. **Polish and playtest.** Settings (volume, number format), tutorial hints, balance pass from playtest data, performance on low-end hardware.
7. **Release.** Store page, export and depot upload, Steam review submission (allow time), launch.

## Verification

- **Unit tests** (GUT) for `core/`: cost scaling, production per tick, big-number arithmetic, offline progress math, save migration.
- **Save round-trip test**: write, reload, and compare state; corrupt-file fallback test.
- **Manual run**: launch the project in the Godot editor, play a session, confirm the loop and the autosave.
- **Export smoke test**: build for Windows and Linux, run the executable headless or on the device.
- **Steam test**: run with a `steam_appid.txt` for the test app, confirm achievements unlock and cloud save syncs across two machines.
- **Performance check**: frame time with the maximum number of on-screen particles and buildings on a low-end machine.

## Decisions made

- **Engine:** Godot 4 (GDScript), 2D renderer.
- **Team:** solo, part-time. First release scoped to about 8–12 generators, one prestige layer, and a focused art set.
- **Art:** made by the user in pixel-art tools, one consistent low-res style (proposed 64 px base, to confirm at milestone 4).
- **Theme:** cosmic / space. Progression runs planet → star system → galaxy → universe, which suits the big-number scaling and gives natural prestige layers. Content ideas: asteroid miners, orbital probes, solar collectors, and black-hole "reset" as prestige. Animations: rotating planets, twinkling stars, thruster flames, and a warp effect on prestige.

## Open decisions (not blocking the foundation milestone)

- Price point and whether a demo or Next Fest entry is planned. Needed before the store page (milestone 7).
- Target resolution and whether to support Steam Deck from the start (affects UI layout in milestone 1).
