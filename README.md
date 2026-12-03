# huythegaming

A gaming Repo i create for me.

**Cosmic Incremental**: a 2D cosmic incremental game for Steam, built in Godot 4.

The game progresses from planets to star systems, galaxies, and the universe, with a black-hole reset as the prestige layer. The full plan lives in [`docs/PLAN.md`](docs/PLAN.md).

## Requirements

- Godot 4.4.1 (standard build, not .NET)

## Project layout

```
project.godot     Godot project settings
core/             Pure game logic: big numbers, state, tick, save/load
data/             Content definitions: generators, upgrades, achievements
scenes/           Scenes (main, generator row, upgrade panel, HUD)
art/              Source sprites, sprite sheets, animation frames
audio/            Music and sound effects
steam/            Steamworks wrapper (achievements, cloud save)
tests/            Unit tests (test_*.gd) and the test runner
scripts/          Helper scripts such as run_tests.sh
docs/             Design notes and the project plan
```

## Running the game

Open the folder in the Godot 4.4.1 editor and press F5.

The current build is the core loop without final art:

- Stardust accumulates from owned Asteroid Miners, ticking in fixed 0.1 s steps.
- Each purchase costs more (cost grows 15% per miner owned).
- Progress autosaves every 30 seconds and on quit to `user://save.json`.
- On the next launch, production for the time you were away is added, capped at 8 hours.
- "Reset progress" deletes the save and starts over.

Generator definitions live in `data/generators.json`. Save format and migrations are in `core/save_system.gd`.

## Running the tests

From the project folder:

```bash
./scripts/run_tests.sh
```

Set `GODOT` to the path of the Godot binary if it is not on your `PATH`:

```bash
GODOT=/path/to/Godot_v4.4.1-stable_linux.x86_64 ./scripts/run_tests.sh
```

The script exits with `0` when every test passes. CI runs the same script on every push and pull request (see `.github/workflows/tests.yml`).

## Writing a test

Create `tests/test_<name>.gd` extending `res://tests/test_case.gd`, then add methods whose names start with `test_`:

```gdscript
extends "res://tests/test_case.gd"

func test_example() -> void:
	assert_eq(1 + 1, 2, "math still works")
```

## License

MIT. See [LICENSE](LICENSE).
