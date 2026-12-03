#!/usr/bin/env python3
"""Generates the watercolor storybook sprites in art/sprites/.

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
from PIL import Image, ImageDraw, ImageFilter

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

def make_planet(size=160):
    rng = np.random.default_rng(11)
    canvas = Canvas(size, size)
    c = size / 2
    r = size * 0.36
    body = draw_mask(size, lambda d, s: d.ellipse(
        [(c - r) * s, (c - r) * s, (c + r) * s, (c + r) * s], fill=255))
    canvas.wash(body, hex_rgb("#e8a87c"), rng, opacity=0.95)

    # Shadow crescent on the lower right, made by subtracting an offset circle.
    shadow = draw_mask(size, lambda d, s: (
        d.ellipse([(c - r) * s, (c - r) * s, (c + r) * s, (c + r) * s], fill=255),
        d.ellipse([(c - r * 0.6) * s, (c - r * 1.1) * s, (c + r * 1.4) * s, (c + r * 0.9) * s], fill=0)))
    canvas.wash(shadow, hex_rgb("#c38d9e"), rng, opacity=0.7, edge_dark=0.1)

    # Bands across the planet.
    bands = draw_mask(size, lambda d, s: (
        d.rectangle([0, (c - r * 0.25) * s, size * s, (c - r * 0.05) * s], fill=255)))
    band_mask = bands * body
    canvas.wash(band_mask, hex_rgb("#f7c59f"), rng, opacity=0.5, edge_dark=0.05, texture=0.35)

    # Highlight on the upper left.
    hl = draw_mask(size, lambda d, s: d.ellipse(
        [(c - r * 0.7) * s, (c - r * 0.75) * s, (c - r * 0.15) * s, (c - r * 0.35) * s], fill=255))
    canvas.wash(hl, hex_rgb("#fbf3e4"), rng, opacity=0.45, edge_dark=0.0, texture=0.1)

    # Ring, drawn as a tilted ellipse band in front of the planet.
    ring = draw_mask(size, lambda d, s: (
        d.ellipse([(c - r * 1.55) * s, (c - r * 0.42) * s, (c + r * 1.55) * s, (c + r * 0.42) * s], fill=255),
        d.ellipse([(c - r * 1.25) * s, (c - r * 0.25) * s, (c + r * 1.25) * s, (c + r * 0.25) * s], fill=0)))
    canvas.wash(ring, hex_rgb("#f6d365"), rng, opacity=0.8, edge_dark=0.2, texture=0.3)
    return canvas.image()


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


def make_asteroid(size=96):
    rng = np.random.default_rng(37)
    canvas = Canvas(size, size)
    c = size / 2
    radii = 0.3 + 0.06 * rng.random(9)
    angles = np.linspace(0, 2 * math.pi, 10)[:-1]
    points = [(c + size * radii[i] * math.cos(a), c + size * radii[i] * math.sin(a)) for i, a in enumerate(angles)]
    body = draw_mask(size, lambda d, s: d.polygon([(x * s, y * s) for x, y in points], fill=255))
    canvas.wash(body, hex_rgb("#a7b8a0"), rng, opacity=0.95, edge_dark=0.35)

    crater = draw_mask(size, lambda d, s: d.ellipse(
        [(c - 0.1 * size) * s, (c - 0.02 * size) * s, (c + 0.04 * size) * s, (c + 0.12 * size) * s], fill=255))
    canvas.wash(crater, hex_rgb("#7f8f78"), rng, opacity=0.6, edge_dark=0.2, texture=0.3)
    return canvas.image()


def make_miner(size=96):
    rng = np.random.default_rng(53)
    canvas = Canvas(size, size)
    c = size / 2
    box = draw_mask(size, lambda d, s: d.rounded_rectangle(
        [(c - 0.36 * size) * s, (c - 0.34 * size) * s, (c + 0.36 * size) * s, (c + 0.34 * size) * s],
        radius=0.14 * size * s, fill=255))
    canvas.wash(box, hex_rgb("#9bb7d4"), rng, opacity=0.95, edge_dark=0.3)

    gear_r = 0.2 * size
    gear = draw_mask(size, lambda d, s: d.ellipse(
        [(c - gear_r) * s, (c - gear_r) * s, (c + gear_r) * s, (c + gear_r) * s], fill=255))
    canvas.wash(gear, hex_rgb("#fbf3e4"), rng, opacity=0.9, edge_dark=0.15, texture=0.12)

    hub = draw_mask(size, lambda d, s: d.ellipse(
        [(c - 0.07 * size) * s, (c - 0.07 * size) * s, (c + 0.07 * size) * s, (c + 0.07 * size) * s], fill=255))
    canvas.wash(hub, hex_rgb("#4a5f7f"), rng, opacity=0.9, edge_dark=0.1, texture=0.15)
    return canvas.image()


def make_background(size=512):
    """Cream paper with faint cosmic washes. Used as a tiled panel background."""
    rng = np.random.default_rng(71)
    canvas = Canvas(size, size)
    paper = np.ones((size, size), dtype=float)
    canvas.wash(paper, hex_rgb("#fbf3e4"), rng, opacity=1.0, wobble=0.0, edge_dark=0.0, texture=0.12)
    for center, radius, color in (
        ((0.25, 0.3), 0.28, "#c9d6f0"),
        ((0.78, 0.7), 0.34, "#e7d3ec"),
        ((0.6, 0.2), 0.18, "#f6e4c0"),
    ):
        mask = draw_mask(size, lambda d, s, cx=center[0], cy=center[1], rr=radius: d.ellipse(
            [(cx - rr) * size * s, (cy - rr) * size * s, (cx + rr) * size * s, (cy + rr) * size * s], fill=255))
        canvas.wash(mask, hex_rgb(color), rng, opacity=0.35, wobble=0.05, edge_dark=0.0, texture=0.3)
    # Fully opaque: the paper is a backdrop, so it should not show the theme behind it.
    return canvas.image().convert("RGB").convert("RGBA")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    outputs = {
        "planet.png": make_planet(),
        "star.png": make_star(),
        "asteroid.png": make_asteroid(),
        "miner.png": make_miner(),
        "background.png": make_background(),
    }
    for name, image in outputs.items():
        image.save(OUT / name)
        print(f"wrote {OUT / name} {image.size}")


if __name__ == "__main__":
    main()
