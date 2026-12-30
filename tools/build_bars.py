"""Tekstury paskow do wyboru w opcjach. Sa szare, bo pasek barwi je kolorem klasy.

    pip install pillow numpy
    python tools/build_bars.py            zapisuje BystanderRec/media/bar_*.tga
"""
from pathlib import Path

import numpy as np
from PIL import Image

MEDIA = Path(__file__).resolve().parent.parent / "BystanderRec" / "media"
W, H = 256, 32
RNG = np.random.default_rng(80)
X, Y = np.meshgrid(np.arange(W) + 0.5, (np.arange(H) + 0.5) / H)


def bell(at, width): return np.exp(-((Y - at) / width) ** 2)


def brushed(n, power):
    a = RNG.normal(size=(H, W + 2 * n))
    a = np.cumsum(a, 1)
    a = (a[:, 2 * n:] - a[:, :-2 * n]) / (2 * n) ** 0.5
    return a * power


BARS = {
    "stal": lambda: 0.74 - 0.34 * Y + 0.22 * bell(0.1, 0.09) + brushed(18, 0.045),
    "szklo": lambda: np.where(Y < 0.47, 0.95 - 0.35 * Y, 0.52 + 0.28 * (Y - 0.47)),
    "gladki": lambda: 0.92 - 0.30 * Y,
    "plaski": lambda: np.full((H, W), 0.82),
    "walec": lambda: 0.30 + 0.70 * np.sin(np.pi * (0.06 + 0.88 * Y)) ** 0.8 * (1 - 0.25 * Y),
    "pasy": lambda: (0.80 - 0.25 * Y) * np.where((X + Y * H) % 16 < 8, 1, 0.80) + 0.12 * bell(0.07, 0.06),
    "segmenty": lambda: (0.90 - 0.34 * Y) * np.where(X % 16 < 1.6, 0.30, 1) * np.where(X % 16 > 14.5, 1.12, 1),
    "luski": lambda: 0.38 + 0.50 * np.minimum(np.hypot((X + 8 * (np.floor(Y * 4) % 2)) % 16 - 8, (Y * H) % 8 - 1) / 8.6, 1) ** 2.2 + 0.14 * bell(0.08, 0.10),
    "zar": lambda: 0.34 + 0.66 * bell(0.5, 0.20) + brushed(6, 0.05) * (0.4 + Y),
    "krawedz": lambda: 0.46 + 0.10 * (1 - Y) + 0.45 * bell(0.04, 0.05) + 0.34 * bell(0.96, 0.05),
}

if __name__ == "__main__":
    for name, f in BARS.items():
        g = np.repeat(f().clip(0, 1)[..., None], 4, 2)
        g[..., 3] = 1
        Image.fromarray((g * 255 + 0.5).astype("uint8"), "RGBA").save(MEDIA / f"bar_{name}.tga")
