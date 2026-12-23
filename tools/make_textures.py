"""Generate the street scene's PBR source textures (all original, CC0).

Albedo + roughness maps for asphalt, concrete, brick and metal. They are written as PNGs so
Godot's importer can compress them to VRAM (ETC2/ASTC) for the mobile renderer.
"""
import os

import numpy as np
from PIL import Image

SIZE = 256
OUT = "/scratch/work/proj/textures"
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(11)


def fbm(scale=4.0, octaves=4):
    """Cheap fractal noise by upsampling random grids."""
    total = np.zeros((SIZE, SIZE))
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        cells = max(2, int(scale * (2 ** o)))
        grid = rng.random((cells, cells))
        img = Image.fromarray((grid * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.BICUBIC)
        total += np.asarray(img, dtype=np.float64) / 255.0 * amp
        norm += amp
        amp *= 0.5
    return total / norm


def save(name, arr, mode="RGB"):
    data = np.clip(arr, 0.0, 1.0)
    if mode == "RGB":
        assert data.shape[:2] == (SIZE, SIZE), "%s has shape %s" % (name, data.shape)
    else:
        assert data.shape[:2] == (SIZE, SIZE), "%s has shape %s" % (name, data.shape)
    if mode == "RGB":
        img = Image.fromarray((data * 255).astype(np.uint8), "RGB")
    else:
        img = Image.fromarray((data[:, :, 0] * 255).astype(np.uint8), "L")
    img.save(os.path.join(OUT, name))


# ---------------------------------------------------------------- asphalt
grain = fbm(scale=24.0, octaves=3)
speckle = (rng.random((SIZE, SIZE)) > 0.93).astype(np.float64)
base = 0.16 + 0.10 * grain + 0.06 * speckle
asphalt = np.dstack([base * 0.95, base, base * 1.05])
save("asphalt_albedo.png", asphalt)
save("asphalt_rough.png", (0.85 + 0.12 * grain)[:, :, None], "L")

# ---------------------------------------------------------------- concrete
mottle = fbm(scale=6.0, octaves=4)
seams = np.ones((SIZE, SIZE))
seams[:, 0:3] = 0.72
seams[0:3, :] = 0.72
conc = 0.52 + 0.16 * mottle
conc = conc * seams
concrete = np.dstack([conc * 1.0, conc * 0.99, conc * 0.95])
save("concrete_albedo.png", concrete)
save("concrete_rough.png", (0.78 + 0.18 * mottle)[:, :, None], "L")

# ---------------------------------------------------------------- brick
brick_h, brick_w, mortar = 32, 64, 4
yy, xx = np.mgrid[0:SIZE, 0:SIZE]
row = yy // brick_h
offset = (row % 2) * (brick_w // 2)
in_mortar = ((yy % brick_h) < mortar) | (((xx + offset) % brick_w) < mortar)
shade = 0.55 + 0.30 * fbm(scale=10.0, octaves=3)
brick_rgb = np.dstack([0.62 * shade + 0.12, 0.26 * shade + 0.05, 0.20 * shade + 0.04])
brick_rgb[in_mortar] = np.array([0.66, 0.64, 0.60])
save("brick_albedo.png", brick_rgb)
rough = np.where(in_mortar, 0.95, 0.7 + 0.2 * fbm(scale=10.0, octaves=2))
save("brick_rough.png", rough[:, :, None], "L")

# ---------------------------------------------------------------- metal
streak = rng.random((SIZE, 1)).repeat(SIZE, axis=1)
brushed = 0.45 + 0.12 * fbm(scale=3.0, octaves=2) + 0.10 * streak
metal = np.dstack([brushed * 0.95, brushed * 0.97, brushed * 1.02])
save("metal_albedo.png", metal)
save("metal_rough.png", (0.35 + 0.25 * streak)[:, :, None], "L")

# ---------------------------------------------------------------- grass (village ground)
blades = fbm(scale=18.0, octaves=4)
patches = fbm(scale=4.0, octaves=3)
green = 0.22 + 0.26 * blades + 0.10 * patches
grass = np.dstack([green * 0.62, green * 1.0, green * 0.42])
save("grass_albedo.png", grass)
save("grass_rough.png", (0.9 + 0.1 * blades)[:, :, None], "L")

# ---------------------------------------------------------------- dirt path
dirt_n = fbm(scale=12.0, octaves=4)
dirt = 0.34 + 0.18 * dirt_n
dirt_rgb = np.dstack([dirt * 1.05, dirt * 0.86, dirt * 0.66])
save("dirt_albedo.png", dirt_rgb)
save("dirt_rough.png", (0.95 + 0.05 * dirt_n)[:, :, None], "L")

print("wrote", sorted(os.listdir(OUT)))
