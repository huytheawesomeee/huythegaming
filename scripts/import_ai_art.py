"""Turn the AI-painted source images in art/ai/ into game sprites.

Sources are JPGs on a black background (prompts in art/ai/prompts.md). This cuts
each object out by flood-filling the black from the edges, so dark parts inside
an object (a black hole) stay opaque, then crops, softens the edge and resizes.
Writes art/sprites/planet.png, background.png, title.jpg, generators/<id>.png
ui/<name>.png (small menu icons from art/ai/ui/), capsule.png and
companions/<id>.png (robot friend portraits from art/ai/companions/; old_pip.png is
the Asteroid Miner painting faded to sepia).
Story clips (art/ai/story/<id>.mp4) become art/story/<id>.ogv, the video format
Godot plays, plus art/story/<id>.jpg, the clip's first frame as a gallery
thumbnail; this step needs ffmpeg with libtheora.
Run: python3 scripts/import_ai_art.py
"""
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "art" / "ai"
OUT = ROOT / "art" / "sprites"
GENERATORS = ["asteroid_miner", "orbital_probe", "solar_collector", "comet_harvester",
              "nebula_siphon", "star_forge", "dyson_fragment", "pulsar_lathe",
              "galactic_engine", "quasar_well"]
GLOW = 90  # dimmer than this and reachable from the edge: background or soft glow


def cut_out(image, size):
    rgb = image.convert("RGB")
    w, h = rgb.size
    pixels = list(rgb.getdata())
    # Mark dim pixels 128, bright 255, then flood the dim area touching the edges
    # with 0. Dim pixels the flood can't reach (inside an object) stay opaque.
    region = Image.new("L", (w, h))
    region.putdata([128 if max(p) < GLOW else 255 for p in pixels])
    for corner in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]:
        if region.getpixel(corner) == 128:
            ImageDraw.floodfill(region, corner, 0)
    # Outside: alpha follows brightness, so glows fade out instead of leaving a dark rim.
    # Colour is divided by alpha there so a faint glow keeps its hue.
    out_alpha, out_rgb = [], []
    for p, r in zip(pixels, region.getdata()):
        if r:
            out_alpha.append(255)
            out_rgb.append(p)
        else:
            a = max(0, min(255, (max(p) - 16) * 255 // (GLOW - 16)))
            out_alpha.append(a)
            out_rgb.append(tuple(min(255, c * 255 // a) for c in p) if a else (0, 0, 0))
    rgb.putdata(out_rgb)
    alpha = Image.new("L", (w, h))
    alpha.putdata(out_alpha)
    alpha = alpha.filter(ImageFilter.GaussianBlur(1))
    rgba = rgb.copy()
    rgba.putalpha(alpha)
    box = alpha.point(lambda v: 255 if v > 40 else 0).getbbox()
    rgba = rgba.crop(box)
    # Pad to a square so the object stays centred and is not stretched.
    side = max(rgba.size)
    square = Image.new("RGBA", (side, side))
    square.paste(rgba, ((side - rgba.size[0]) // 2, (side - rgba.size[1]) // 2))
    return square.resize((size, size), Image.LANCZOS)


def old_pip(rgba):
    """Pip from the universe before: faded to sepia, a little see-through."""
    sepia = ImageOps.colorize(ImageOps.grayscale(rgba), black="#2a2340", white="#eadcbc").convert("RGBA")
    faded = Image.blend(rgba, sepia, 0.75)
    faded.putalpha(rgba.getchannel("A").point(lambda a: a * 9 // 10))
    return faded


def app_icon(title):
    """Pip's face and spark from the title painting, on a rounded square."""
    w = title.size[0] / 1920
    icon = title.convert("RGB").crop([round(v * w) for v in (150, 300, 640, 790)]).resize((512, 512), Image.LANCZOS)
    corners = Image.new("L", (2048, 2048))
    ImageDraw.Draw(corners).rounded_rectangle((0, 0, 2047, 2047), 440, fill=255)
    icon.putalpha(corners.resize((512, 512), Image.LANCZOS))
    return icon


def main():
    (OUT / "generators").mkdir(parents=True, exist_ok=True)
    (OUT / "ui").mkdir(exist_ok=True)
    (OUT / "companions").mkdir(exist_ok=True)
    outputs = {
        "planet.png": cut_out(Image.open(SRC / "planet.jpg"), 256),
        "background.png": Image.open(SRC / "background.jpg").convert("RGB").resize((1120, 480), Image.LANCZOS),
        "title.jpg": Image.open(SRC / "title.jpg").convert("RGB").resize((1920, 1080), Image.LANCZOS),
    }
    outputs["icon.png"] = app_icon(Image.open(SRC / "title.jpg"))
    for gen_id in GENERATORS:
        outputs[f"generators/{gen_id}.png"] = cut_out(Image.open(SRC / f"{gen_id}.jpg"), 128)
    if (SRC / "capsule.jpg").exists():
        outputs["capsule.png"] = cut_out(Image.open(SRC / "capsule.jpg"), 256)
    for portrait in sorted((SRC / "companions").glob("*.jpg")):
        outputs[f"companions/{portrait.stem}.png"] = cut_out(Image.open(portrait), 256)
    outputs["companions/old_pip.png"] = old_pip(cut_out(Image.open(SRC / "asteroid_miner.jpg"), 256))
    for icon in sorted((SRC / "ui").glob("*.jpg")):
        outputs[f"ui/{icon.stem}.png"] = cut_out(Image.open(icon), 96)
    for name, image in outputs.items():
        image.save(OUT / name, **({"quality": 90} if name.endswith(".jpg") else {}))
        print(f"wrote {OUT / name} {image.size}")
    (ROOT / "art" / "story").mkdir(exist_ok=True)
    for clip in sorted((SRC / "story").glob("*.mp4")):
        thumb = ROOT / "art" / "story" / (clip.stem + ".jpg")
        if not thumb.exists():
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(clip), "-frames:v", "1",
                            "-vf", "scale=384:216", "-q:v", "3", str(thumb)], check=True)
            print(f"wrote {thumb}")
        target = ROOT / "art" / "story" / (clip.stem + ".ogv")
        # Ogg files differ on every encode, so only convert new or changed clips.
        if target.exists() and target.stat().st_mtime >= clip.stat().st_mtime:
            continue
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(clip), "-an",
                        "-c:v", "libtheora", "-q:v", "6", str(target)], check=True)
        print(f"wrote {target}")


if __name__ == "__main__":
    main()
