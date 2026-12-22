"""Turn the AI-painted source images in art/ai/ into game sprites.

Sources are JPGs on a black background (prompts in art/ai/prompts.md). This cuts
each object out by flood-filling the black from the edges, so dark parts inside
an object (a black hole) stay opaque, then crops, softens the edge and resizes.
Writes art/sprites/planet.png, background.png, title.jpg, generators/<id>.png
ui/<name>.png (small menu icons from art/ai/ui/), capsule.png and
companions/<id>.png (robot friend portraits from art/ai/companions/; old_pip.png is
the Asteroid Miner painting faded to sepia).
Sheets (art/ai/sheets/) hold several paintings each: newer friends, the space
visitors (events/<name>.png) and the planet's outfits (outfits/<id>.png).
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

# Where each painting is on its sheet: left, top, right, bottom.
FRIENDS_SHEET = {
    "companions/crumb": (40, 40, 365, 390), "companions/tock": (365, 40, 680, 390),
    "companions/bubbles": (690, 60, 995, 390), "companions/gloop": (995, 110, 1330, 308),
    "companions/captain_quack": (50, 395, 330, 710), "companions/mochi": (365, 395, 650, 710),
    "events/whale": (670, 450, 1000, 700), "events/trader": (1000, 420, 1330, 700),
}
# The same, then where it sits: centre x, centre y and width, on a square 1.6 times the
# planet's width with the planet in the middle. scenes/cosmos_panel.gd lays it over the planet.
OUTFITS_SHEET = {
    "red_nose": ((140, 90, 380, 330), (0.5, 0.53, 0.13)),
    "googly_eyes": ((565, 110, 960, 325), (0.5, 0.42, 0.36)),
    "party_hat": ((1110, 20, 1370, 370), (0.5, 0.125, 0.16)),
    "moustache": ((1495, 130, 2020, 315), (0.5, 0.61, 0.38)),
    "bow_tie": ((60, 425, 470, 660), (0.5, 0.81, 0.27)),
    "sunglasses": ((535, 450, 1015, 650), (0.5, 0.42, 0.44)),
    "propeller_cap": ((1085, 395, 1450, 700), (0.5, 0.14, 0.30)),
    "wise_beard": ((1600, 372, 1945, 792), (0.5, 0.765, 0.34)),
    "monocle": ((100, 745, 350, 1085), (0.64, 0.50, 0.17)),
    "wizard_hat": ((510, 700, 990, 1095), (0.5, 0.16, 0.38)),
    "rings": ((1035, 805, 1515, 1050), (0.5, 0.5, 0.98)),
    "crown": ((1575, 792, 2020, 1070), (0.5, 0.13, 0.32)),
}
# See-through gaps closed in by the object, as fractions of its crop.
HOLES = {"rings": [(0.5, 0.5)], "companions/tock": [(0.5, 0.17)], "companions/gloop": [(0.19, 0.62), (0.75, 0.62)]}
# A black body that would be cut away with the background: centre x, centre y, radius, in pixels.
SOLID = {"companions/gloop": (157, 117, 77)}
OUTFIT_SIZE = 320


def cut_out(image, size, holes=(), solid=None):
    rgb = image.convert("RGB")
    w, h = rgb.size
    pixels = list(rgb.getdata())
    # Mark dim pixels 128, bright 255, then flood the dim area touching the edges
    # with 0. Dim pixels the flood can't reach (inside an object) stay opaque.
    region = Image.new("L", (w, h))
    region.putdata([128 if max(p) < GLOW else 255 for p in pixels])
    seeds = [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]
    seeds += [(int(w * x), int(h * y)) for x, y in holes]
    if solid:
        x, y, r = solid
        ImageDraw.Draw(region).ellipse((x - r, y - r, x + r, y + r), fill=255)
    for corner in seeds:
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


def on_planet(painting, x, y, width):
    """Places a cut-out where the planet wears it (see OUTFITS_SHEET)."""
    painting = painting.crop(painting.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox())
    w = round(width * OUTFIT_SIZE)
    h = round(w * painting.size[1] / painting.size[0])
    canvas = Image.new("RGBA", (OUTFIT_SIZE, OUTFIT_SIZE))
    canvas.paste(painting.resize((w, h), Image.LANCZOS), (round(x * OUTFIT_SIZE - w / 2), round(y * OUTFIT_SIZE - h / 2)))
    return canvas


def split_ring(ring):
    """The near half, drawn over the planet, and the far half, drawn behind it."""
    half = Image.new("L", ring.size)
    side = ring.size[0]
    # The painted ring rises to the right by about 19 degrees.
    rise = side * 0.5 * 0.344
    ImageDraw.Draw(half).polygon([(0, side / 2 + rise), (side, side / 2 - rise), (side, side), (0, side)], fill=255)
    empty = Image.new("RGBA", ring.size)
    return Image.composite(ring, empty, half), Image.composite(empty, ring, half)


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
    (OUT / "events").mkdir(exist_ok=True)
    (OUT / "outfits").mkdir(exist_ok=True)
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
    sheet = Image.open(SRC / "sheets" / "friends.jpg")
    for name, box in FRIENDS_SHEET.items():
        outputs[f"{name}.png"] = cut_out(sheet.crop(box), 256, HOLES.get(name, ()), SOLID.get(name))
    sheet = Image.open(SRC / "sheets" / "outfits.jpg")
    for name, (box, place) in OUTFITS_SHEET.items():
        outputs[f"outfits/{name}.png"] = on_planet(cut_out(sheet.crop(box), 512, HOLES.get(name, ())), *place)
    outputs["outfits/rings.png"], outputs["outfits/rings_back.png"] = split_ring(outputs["outfits/rings.png"])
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
