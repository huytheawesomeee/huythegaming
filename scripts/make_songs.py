#!/usr/bin/env python3
"""Sings the dance party songs in data/songs.json with ACE-Step 1.5, a free
song model that runs on this computer (MIT licence, output may be sold).

For each song it makes a few takes, transcribes them with Whisper, keeps the one
whose words match the lyrics best, trims it to audio/songs/<id>.mp3 and writes
the measured "seconds" and line times back to data/songs.json.

Usage (inside ACE-Step's own Python environment, plus ffmpeg on PATH):
    python scripts/make_songs.py <ACE-Step folder> [--takes N] [--draft FOLDER] [song id ...]
Without ids it makes every song that has no MP3 yet. Takes stay in the draft
folder, so an interrupted run carries on where it stopped.
"""

import argparse
import difflib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SONGS = ROOT / "data" / "songs.json"
OUT = ROOT / "audio" / "songs"
# Seconds kept after the last sung word, before the fade ends.
TAIL = 1.5
WHISPER = "openai/whisper-small.en"


def words(text):
    return re.sub(r"[^a-z ]", "", text.lower().replace("-", " ")).split()


def sing(ace, handler, song, seed, path):
    from acestep.inference import GenerationConfig, GenerationParams, generate_music
    # Eight lines of four beats each, and room for a short intro and ending.
    seconds = round(8 * 8 * 60 / song["bpm"] + 8)
    params = GenerationParams(
        caption=song["style"] + ", clear lead vocals, short comedy song",
        lyrics="[Verse]\n" + "\n".join(line[1] for line in song["lines"][:4])
        + "\n\n[Chorus]\n" + "\n".join(line[1] for line in song["lines"][4:]),
        vocal_language="en", bpm=song["bpm"], duration=max(30, min(50, seconds)),
        thinking=False, use_cot_metas=False, use_cot_caption=False, use_cot_language=False, shift=3.0, seed=seed)
    config = GenerationConfig(batch_size=1, use_random_seed=False, seeds=[seed], audio_format="wav")
    result = generate_music(handler, None, params, config, save_dir=str(path.parent / "raw"))
    if not result.success:
        sys.exit(f"{song['id']}: {result.error}")
    Path(result.audios[0]["path"]).replace(path)


def line_times(lines, heard):
    """Start time of each lyric line, from the (word, start, end) list heard.
    A line counts as heard when at least half its words were; the others are
    spaced between their neighbours.
    Returns (times, share of words recognised, end of the last word)."""
    wanted = [(word, i) for i, line in enumerate(lines) for word in words(line)]
    matcher = difflib.SequenceMatcher(None, [w for w, _ in wanted], [w for w, _, _ in heard], autojunk=False)
    hits, end = {}, 0.0
    for a, b, size in matcher.get_matching_blocks():
        for k in range(size):
            hits.setdefault(wanted[a + k][1], []).append(heard[b + k][1])
            end = heard[b + k][2]
    for starts in hits.values():
        # A lone word long before the rest of its line was heard in the intro by mistake.
        while len(starts) > 1 and starts[1] - starts[0] > 3.0:
            starts.pop(0)
    known = [(i, starts[0]) for i, starts in sorted(hits.items()) if len(starts) * 2 >= len(words(lines[i]))]
    if not known:
        return [0.0] * len(lines), 0.0, end
    gap = (end - known[0][1]) / (len(lines) - known[0][0])
    known = [(-1, known[0][1] - gap * (known[0][0] + 1))] + known + [(len(lines), max(end, known[-1][1] + 1.0))]
    times = []
    for i in range(len(lines)):
        before = [k for k in known if k[0] <= i][-1]
        after = [k for k in known if k[0] > i][0]
        times.append(max(0.0, round(before[1] + (after[1] - before[1]) * (i - before[0]) / (after[0] - before[0]), 2)))
    return times, sum(map(len, hits.values())) / len(wanted), end


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("ace", type=Path)
    parser.add_argument("ids", nargs="*")
    parser.add_argument("--takes", type=int, default=2)
    parser.add_argument("--draft", type=Path, default=Path("/tmp/song_takes"))
    args = parser.parse_intermixed_args()
    songs = json.loads(SONGS.read_text())
    todo = [s for s in songs if (s["id"] in args.ids if args.ids else not (OUT / f"{s['id']}.mp3").exists())]
    args.draft.mkdir(parents=True, exist_ok=True)
    takes = {s["id"]: [args.draft / f"{s['id']}_{n}.wav" for n in range(args.takes)] for s in todo}

    if any(not path.exists() for paths in takes.values() for path in paths):
        # Without this the last step needs more than 16 GB of memory on a computer with no graphics card.
        os.environ.setdefault("ACESTEP_VAE_DECODE_CHUNK_SIZE", "384")
        sys.path.insert(0, str(args.ace))
        from acestep.handler import AceStepHandler
        handler = AceStepHandler()
        status, ok = handler.initialize_service(str(args.ace), "acestep-v15-turbo", device="auto")
        if not ok:
            sys.exit(status)
        import torch
        if handler.device == "cpu" and torch.backends.mkldnn.is_available():
            # Half the memory, and much faster on processors with bfloat16 support.
            handler.dtype = torch.bfloat16
            handler.model.to(torch.bfloat16)
            handler.text_encoder.to(torch.bfloat16)
            handler.silence_latent = handler.silence_latent.to(torch.bfloat16)
            handler.vae.to(torch.bfloat16)
            handler._get_vae_dtype = lambda device=None: torch.bfloat16
        for song in todo:
            for n, path in enumerate(takes[song["id"]]):
                if not path.exists():
                    sing(args.ace, handler, song, 100 + n, path)
                    print("sang", path.name, flush=True)
        del handler

    from transformers import pipeline
    listen = pipeline("automatic-speech-recognition", WHISPER, chunk_length_s=30, return_timestamps="word")
    OUT.mkdir(exist_ok=True)
    for song in todo:
        lines = [line[1] for line in song["lines"]]
        best = None
        for path in takes[song["id"]]:
            heard = []
            for chunk in listen(str(path))["chunks"]:
                start, end = chunk["timestamp"]
                heard += [(word, start, end or start + 0.5) for word in words(chunk["text"])]
            times, share, end = line_times(lines, heard)
            print(f"{path.name}: {share:.0%} of the words understood", flush=True)
            if best is None or share > best[1]:
                best = (times, share, end, path)
        times, share, end, path = best
        length = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)]))
        seconds = round(min(length, end + TAIL), 1)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(path), "-t", str(seconds),
                        "-af", f"afade=t=out:st={seconds - 1.2}:d=1.2,loudnorm=I=-16:TP=-1.5", "-ar", "44100", "-b:a", "128k",
                        str(OUT / f"{song['id']}.mp3")], check=True)
        song["seconds"] = seconds
        song["lines"] = [[time, line] for time, line in zip(times, lines)]
        write(songs)


def write(songs):
    text = lambda value: json.dumps(value, ensure_ascii=False)
    SONGS.write_text("[\n" + ",\n".join(
        '\t{"id": %s, "title": %s, "bpm": %d, "seconds": %s,\n\t"style": %s,\n\t"lines": [\n%s\n\t]}' % (
            text(s["id"]), text(s["title"]), s["bpm"], s["seconds"], text(s["style"]),
            ",\n".join("\t\t" + text(line) for line in s["lines"])) for s in songs) + "\n]\n")


if __name__ == "__main__":
    main()
