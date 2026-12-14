#!/usr/bin/env python3
"""Generates the watercolor storybook sprites in art/sprites/: cosmos pieces,
one icon per generator (generators/<id>.png) and upgrade badges (upgrades/).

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


def generator_icons():
    rock = [(0.18, 0.62), (0.3, 0.45), (0.5, 0.42), (0.7, 0.5), (0.8, 0.7), (0.6, 0.82), (0.3, 0.8)]
    return {
        "asteroid_miner": paint(101, "#d9d4c7", [
            (m_poly(rock), "#a7b8a0", 0.95),
            (m_poly([(0.42, 0.44), (0.62, 0.44), (0.52, 0.16)]), "#e8a87c", 0.95),
            (m_rect(0.4, 0.4, 0.64, 0.48, 0.02), "#4a5f7f", 0.9),
        ]),
        "orbital_probe": paint(102, "#c9d6f0", [
            (np.clip(m_ellipse(0.42, 0.42, 0.28, 0.28) - m_ellipse(0.52, 0.32, 0.24, 0.24), 0, 1), "#7f8fa6", 0.95),
            (m_rect(0.45, 0.5, 0.7, 0.72, 0.04), "#9bb7d4", 0.95),
            (m_beam(0.4, 0.42, 0.66, 0.2, 0.012), "#4a5f7f", 0.9),
            (m_ellipse(0.68, 0.18, 0.04, 0.04), "#f6d365", 0.95),
        ]),
        "solar_collector": paint(103, "#f6e4c0", [
            (m_rect(0.1, 0.38, 0.4, 0.62, 0.02), "#6d8fc7", 0.95),
            (m_rect(0.6, 0.38, 0.9, 0.62, 0.02), "#6d8fc7", 0.95),
            (m_rect(0.4, 0.48, 0.6, 0.52), "#4a5f7f", 0.9),
            (m_ellipse(0.5, 0.5, 0.09, 0.09), "#f6d365", 0.95),
        ]),
        "comet_harvester": paint(104, "#cfe6ee", [
            (m_poly([(0.56, 0.3), (0.76, 0.5), (0.12, 0.86)]), "#9fcadb", 0.75),
            (m_ellipse(0.66, 0.4, 0.13, 0.13), "#7fb3c9", 0.95),
            (m_ring(0.68, 0.38, 0.22, 0.22, 0.04), "#4a5f7f", 0.6),
        ]),
        "nebula_siphon": paint(105, "#e7d3ec", [
            (m_ellipse(0.38, 0.32, 0.22, 0.14), "#d9a7c7", 0.7),
            (m_ellipse(0.62, 0.3, 0.2, 0.13), "#b69bd4", 0.7),
            (m_poly([(0.28, 0.42), (0.72, 0.42), (0.55, 0.62), (0.55, 0.84), (0.45, 0.84), (0.45, 0.62)]), "#7d6aa8", 0.95),
        ]),
        "star_forge": paint(106, "#f3d0b0", [
            (m_poly([(0.18, 0.56), (0.82, 0.56), (0.7, 0.66), (0.6, 0.66), (0.62, 0.8), (0.38, 0.8), (0.4, 0.66), (0.3, 0.66)]), "#5c5470", 0.95),
            (m_star(0.5, 0.32, 0.2, 0.09), "#f6d365", 0.95),
        ]),
        "dyson_fragment": paint(107, "#f6e4c0", [
            (m_ellipse(0.5, 0.5, 0.15, 0.15), "#f6b365", 0.95),
            (np.clip(m_ring(0.5, 0.5, 0.33, 0.33, 0.07) - m_rect(0.0, 0.44, 1.0, 0.56) - m_rect(0.44, 0.0, 0.56, 1.0), 0, 1), "#7f8fa6", 0.95),
        ]),
        "pulsar_lathe": paint(108, "#d6e0f0", [
            (m_beam(0.5, 0.5, 0.12, 0.12, 0.06), "#8fa8d8", 0.85),
            (m_beam(0.5, 0.5, 0.88, 0.88, 0.06), "#8fa8d8", 0.85),
            (m_ring(0.5, 0.5, 0.24, 0.24, 0.04), "#4a5f7f", 0.85),
            (m_ellipse(0.5, 0.5, 0.1, 0.1), "#fbf3e4", 0.95),
        ]),
        "galactic_engine": paint(109, "#dcd3ee", [
            (m_ring(0.5, 0.5, 0.36, 0.18, 0.06), "#b69bd4", 0.9),
            (m_ring(0.5, 0.5, 0.2, 0.34, 0.06), "#8fa8d8", 0.8),
            (m_ellipse(0.5, 0.5, 0.1, 0.1), "#fff3c4", 0.95),
        ]),
        "quasar_well": paint(110, "#c7c3dc", [
            (m_beam(0.5, 0.5, 0.5, 0.06, 0.04), "#c9e4f0", 0.9),
            (m_beam(0.5, 0.5, 0.5, 0.94, 0.04), "#c9e4f0", 0.9),
            (m_ring(0.5, 0.5, 0.36, 0.14, 0.07), "#f6b365", 0.95),
            (m_ellipse(0.5, 0.5, 0.12, 0.1), "#2e2a40", 0.95),
        ]),
    }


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


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    outputs = {
        "planet.png": make_planet(),
        "star.png": make_star(),
        "asteroid.png": make_asteroid(),
        "miner.png": make_miner(),
        "background.png": make_background(),
    }
    for gen_id, image in generator_icons().items():
        outputs[f"generators/{gen_id}.png"] = image
    for kind, image in upgrade_badges().items():
        outputs[f"upgrades/{kind}.png"] = image
    for name, image in outputs.items():
        (OUT / name).parent.mkdir(parents=True, exist_ok=True)
        image.save(OUT / name)
        print(f"wrote {OUT / name} {image.size}")


if __name__ == "__main__":
    main()
