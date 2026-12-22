#!/usr/bin/env python3
"""Generates the procedural watercolor sprites in art/sprites/: the star, the
upgrade badges (upgrades/) and the question mark for things not found yet (ui/unknown.png). The planet, background and generator icons are
AI-painted instead: see scripts/import_ai_art.py.

The sprites are procedural: each shape is drawn as a mask, wobbled with noise
so the edges look hand-painted, filled with pigment variation, and darkened
where the wash dries. Re-run this script to regenerate everything. It is
seeded, so the output is the same on every run.

Usage:
    python3 scripts/make_sprites.py
Requires: Pillow and numpy.
"""

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "sprites"
SUPERSAMPLE = 4


# --- Helpers ----------------------------------------------------------------

def hex_rgb(value):
    value = value.lstrip("#")
    return np.array([int(value[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


def fractal_noise(size, rng, octaves=4, base=3):
    """Smooth noise in [0, 1], shape (size, size)."""
    total = np.zeros((size, size))
    amplitude = 1.0
    weight = 0.0
    for octave in range(octaves):
        cells = base * (2 ** octave)
        grid = rng.random((cells + 1, cells + 1))
        img = Image.fromarray((grid * 255).astype(np.uint8)).resize((size, size), Image.BICUBIC)
        total += amplitude * np.asarray(img, dtype=float) / 255.0
        weight += amplitude
        amplitude *= 0.5
    total /= weight
    return (total - total.min()) / (total.max() - total.min() + 1e-9)


def blur(mask, radius):
    img = Image.fromarray((np.clip(mask, 0, 1) * 255).astype(np.uint8))
    return np.asarray(img.filter(ImageFilter.GaussianBlur(radius)), dtype=float) / 255.0


def draw_mask(size, draw_fn):
    """Draws shapes at supersampled resolution, then reduces to a float mask."""
    big = Image.new("L", (size * SUPERSAMPLE, size * SUPERSAMPLE), 0)
    draw_fn(ImageDraw.Draw(big), SUPERSAMPLE)
    small = big.resize((size, size), Image.LANCZOS)
    return np.asarray(small, dtype=float) / 255.0


class Canvas:
    def __init__(self, width, height):
        self.rgb = np.zeros((height, width, 3))
        self.alpha = np.zeros((height, width))
        self.height = height
        self.width = width

    def wash(self, mask, color, rng, opacity=1.0, wobble=0.035, edge_dark=0.28, texture=0.22):
        """Paints one watercolor wash. mask is a float (H, W) array in [0, 1]."""
        size = self.width
        grid_y, grid_x = np.mgrid[0:size, 0:size]

        # Wobble the edges by sampling the mask at noisy offsets.
        dx = (fractal_noise(size, rng, base=4) - 0.5) * 2 * wobble * size
        dy = (fractal_noise(size, rng, base=4) - 0.5) * 2 * wobble * size
        sx = np.clip(np.round(grid_x + dx).astype(int), 0, size - 1)
        sy = np.clip(np.round(grid_y + dy).astype(int), 0, size - 1)
        shape = mask[sy, sx]

        # Pigment variation, and a darker rim where the wash pooled at the edge.
        pigment = fractal_noise(size, rng, base=3)
        soft = blur(shape, 1.2)
        gy, gx = np.gradient(soft)
        rim = np.clip(np.hypot(gx, gy) * size * 0.35, 0, 1)

        alpha = shape * opacity * (1 - texture + texture * pigment)
        tint = color[None, None, :] * (1 - texture * 0.6 * (pigment - 0.5))[..., None]
        tint = tint * (1 - edge_dark * rim)[..., None]

        out_alpha = alpha + self.alpha * (1 - alpha)
        safe = np.maximum(out_alpha, 1e-6)
        self.rgb = (tint * alpha[..., None] + self.rgb * (self.alpha * (1 - alpha))[..., None]) / safe[..., None]
        self.alpha = out_alpha

    def image(self):
        rgba = np.dstack([np.clip(self.rgb, 0, 1), np.clip(self.alpha, 0, 1)])
        return Image.fromarray((rgba * 255).astype(np.uint8), "RGBA")


# --- Sprites ----------------------------------------------------------------


def make_star(size=96):
    rng = np.random.default_rng(23)
    canvas = Canvas(size, size)
    c = size / 2

    def star_points(outer, inner):
        pts = []
        for i in range(10):
            angle = -math.pi / 2 + i * math.pi / 5
            rad = outer if i % 2 == 0 else inner
            pts.append((c + rad * math.cos(angle), c + rad * math.sin(angle)))
        return pts

    glow = draw_mask(size, lambda d, s: d.ellipse(
        [(c - size * 0.46) * s, (c - size * 0.46) * s, (c + size * 0.46) * s, (c + size * 0.46) * s], fill=255))
    canvas.wash(glow, hex_rgb("#fff3c4"), rng, opacity=0.35, edge_dark=0.0, texture=0.1, wobble=0.05)

    body = draw_mask(size, lambda d, s: d.polygon(
        [(x * s, y * s) for x, y in star_points(size * 0.36, size * 0.15)], fill=255))
    canvas.wash(body, hex_rgb("#f6d365"), rng, opacity=0.95, edge_dark=0.3)
    return canvas.image()


# --- Generator icons and upgrade badges --------------------------------------
# Shapes are given in unit coordinates (0..1 across the icon), so each icon is a
# short list of washes. Every generator icon sits on a soft round badge in its
# own colour, so the list reads as one set.

ICON_SIZE = 96


def _u(points, size, s):
    return [(x * size * s, y * size * s) for x, y in points]


def m_ellipse(cx, cy, rx, ry, size=ICON_SIZE):
    return draw_mask(size, lambda d, s: d.ellipse(
        [(cx - rx) * size * s, (cy - ry) * size * s, (cx + rx) * size * s, (cy + ry) * size * s], fill=255))


def m_poly(points, size=ICON_SIZE):
    return draw_mask(size, lambda d, s: d.polygon(_u(points, size, s), fill=255))


def m_rect(x0, y0, x1, y1, radius=0.0, size=ICON_SIZE):
    return draw_mask(size, lambda d, s: d.rounded_rectangle(
        [x0 * size * s, y0 * size * s, x1 * size * s, y1 * size * s], radius=radius * size * s, fill=255))


def m_ring(cx, cy, rx, ry, thickness, size=ICON_SIZE):
    outer = m_ellipse(cx, cy, rx, ry, size)
    inner = m_ellipse(cx, cy, max(rx - thickness, 0.001), max(ry - thickness, 0.001), size)
    return np.clip(outer - inner, 0, 1)


def m_beam(x0, y0, x1, y1, width, size=ICON_SIZE):
    """A tapered stroke from (x0, y0) to (x1, y1)."""
    nx, ny = -(y1 - y0), x1 - x0
    length = math.hypot(nx, ny) or 1.0
    nx, ny = nx / length * width, ny / length * width
    return m_poly([(x0 + nx, y0 + ny), (x1 + nx * 0.3, y1 + ny * 0.3), (x1 - nx * 0.3, y1 - ny * 0.3), (x0 - nx, y0 - ny)], size)


def m_star(cx, cy, outer, inner, points=5, size=ICON_SIZE):
    pts = []
    for i in range(points * 2):
        angle = -math.pi / 2 + i * math.pi / points
        rad = outer if i % 2 == 0 else inner
        pts.append((cx + rad * math.cos(angle), cy + rad * math.sin(angle)))
    return m_poly(pts, size)


def paint(seed, badge_color, layers):
    """layers: list of (mask, colour, opacity). Returns the icon image."""
    rng = np.random.default_rng(seed)
    canvas = Canvas(ICON_SIZE, ICON_SIZE)
    canvas.wash(m_ellipse(0.5, 0.5, 0.46, 0.46), hex_rgb(badge_color), rng, opacity=0.55, edge_dark=0.15, texture=0.3)
    for mask, color, opacity in layers:
        canvas.wash(mask, hex_rgb(color), rng, opacity=opacity)
    return canvas.image()


def upgrade_badges():
    return {
        "tier": paint(201, "#d8ecd8", [
            (m_poly([(0.5, 0.18), (0.8, 0.5), (0.62, 0.5), (0.62, 0.8), (0.38, 0.8), (0.38, 0.5), (0.2, 0.5)]), "#5f9e7a", 0.95),
        ]),
        "synergy": paint(202, "#e7d3ec", [
            (m_ring(0.38, 0.5, 0.2, 0.2, 0.07), "#9b7fc4", 0.95),
            (m_ring(0.62, 0.5, 0.2, 0.2, 0.07), "#d98aa8", 0.95),
        ]),
        "finale": paint(204, "#2e2a40", [
            (m_star(0.5, 0.5, 0.42, 0.12, points=12), "#fff3c4", 0.95),
            (m_ellipse(0.5, 0.5, 0.14, 0.14), "#ffffff", 0.95),
        ]),
        "global": paint(203, "#f6e4c0", [
            (m_star(0.5, 0.5, 0.38, 0.18, points=8), "#f6b365", 0.9),
            (m_ellipse(0.5, 0.5, 0.13, 0.13), "#fff3c4", 0.95),
        ]),
    }


def unknown():
    """A big "?" in the game's heading font."""
    def letter(draw, scale):
        font = ImageFont.truetype(str(ROOT / "art/fonts/Fraunces.ttf"), int(ICON_SIZE * 0.72 * scale))
        font.set_variation_by_axes([{"Weight": 800}.get(a["name"].decode() if isinstance(a["name"], bytes) else a["name"], a["default"]) for a in font.get_variation_axes()])
        middle = ICON_SIZE * scale / 2
        draw.text((middle, middle), "?", fill=255, font=font, anchor="mm")
    return paint(205, "#4a3f73", [(draw_mask(ICON_SIZE, letter), "#f3c983", 1.0)])


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    outputs = {
        "star.png": make_star(),
        "ui/unknown.png": unknown(),
    }
    for kind, image in upgrade_badges().items():
        outputs[f"upgrades/{kind}.png"] = image
    for name, image in outputs.items():
        (OUT / name).parent.mkdir(parents=True, exist_ok=True)
        image.save(OUT / name)
        print(f"wrote {OUT / name} {image.size}")


if __name__ == "__main__":
    main()
