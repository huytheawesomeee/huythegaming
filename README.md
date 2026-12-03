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
data/             Content: generators, upgrades, milestones, tuning config
scenes/           Scenes (main, generator row, upgrade panel, HUD)
art/              Source sprites, sprite sheets, animation frames
audio/            Music and sound effects
steam/            Steamworks wrapper (achievements, cloud save)
tests/            Unit tests (test_*.gd) and the test runner
scripts/          run_tests.sh and balance_sim.py (balance simulator)
docs/             Project plan and the generated balance report
```

## Running the game

Open the folder in the Godot 4.4.1 editor and press F5.

The current build is the core progression loop, without final art:

- **Generators:** ten cosmic generators, from Asteroid Miner to Quasar Well. Each costs 15% more than the last one you bought.
- **Upgrades:** each one doubles a generator's output. Some need a number of a previous generator first. Cosmic Alignment gives every generator +50%.
- **Milestones:** owning 25 of a generator doubles its output permanently.
- **Collapse (prestige):** once a run has earned enough stardust, collapse into a black hole. You gain Dark Matter (+25% production each), and the generators and upgrades reset. Milestones are kept. Each collapse doubles the stardust needed for the next one.
- Stardust accumulates in fixed 0.1 s steps. Progress autosaves every 30 seconds and on quit to `user://save.json`.
- On the next launch, production for the time you were away is added, capped at 8 hours.
- "Reset progress" deletes the save and starts over.

### Art, sound and feedback

The art is the **watercolor storybook** style. Sprites are generated, so they can be re-made from the script:

```bash
python3 scripts/make_sprites.py   # art/sprites/*.png (needs Pillow and numpy)
python3 scripts/make_sounds.py    # audio/*.wav placeholder sound effects
```

The game gives feedback through `scenes/main.gd` and `scenes/cosmos_panel.gd`:

- the stardust total counts up smoothly towards its real value
- each owned generator's icon pulses once a second, and the planet sparkles with each production pulse
- buying and upgrading squash the button and show floating text
- milestones and collapsing shake the screen and play a sound

Placeholder sounds are plain synthesized tones. Replace the WAV files in `audio/` with final sound (same file names) and the game picks them up.

Balance lives in `data/*.json`, and the save format and migrations are in `core/save_system.gd`. To see how the numbers play out, run the simulator and read `docs/balance.md`:

```bash
python3 scripts/balance_sim.py --runs 8 > docs/balance.md
```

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
