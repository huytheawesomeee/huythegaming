# Notes for Claude

- **Keep `README.md` accurate and short.** Update it in the same commit as any change to code, data, scripts, tests, scenes or folder layout. Do not put counts or other numbers in it that go stale.
- Run `./scripts/run_tests.sh` before committing. Set `GODOT` to the Godot 4.4.1 binary if it is not on `PATH`.
- Art and sound are generated. Change the script in `scripts/` and re-run it, rather than editing the PNG or WAV by hand. AI-painted art keeps its source JPG and prompt in `art/ai/`; `scripts/import_ai_art.py` makes the PNGs.
- Commit Godot's `.import` and `.uid` files with the change that creates them.
- This repo uses SHA-256 object IDs. CI does not use `actions/checkout` (it cannot fetch such a repo); it uses a manual fetch in `.github/workflows/tests.yml`. Keep it that way.
- Work on branch `claude/intelligent-rubin-6m8vlc`.
