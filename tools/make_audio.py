"""Generate the game's sound effects from scratch (all self-made, CC0 by the author)."""
import os
import wave

import numpy as np

SR = 22050
OUT = "/scratch/work/proj/audio"
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def env(n, attack=0.005, decay=4.0):
    t = np.linspace(0, 1, n, endpoint=False)
    a = np.clip(t / max(attack, 1e-6), 0, 1)
    return a * np.exp(-decay * t)


def tone(freq, dur, decay=4.0, kind="sine"):
    n = int(SR * dur)
    t = np.arange(n) / SR
    if kind == "sine":
        w = np.sin(2 * np.pi * freq * t)
    elif kind == "square":
        w = np.sign(np.sin(2 * np.pi * freq * t))
    else:
        w = 2 * ((freq * t) % 1.0) - 1.0
    return w * env(n, 0.01, decay)


def noise(dur, decay=12.0, lowpass=0.5):
    n = int(SR * dur)
    w = rng.normal(0, 1, n)
    if lowpass < 1.0:
        k = max(1, int(lowpass * 40))
        w = np.convolve(w, np.ones(k) / k, mode="same")
    return w * env(n, 0.002, decay)


def save(name, data, gain=0.9):
    data = np.asarray(data, dtype=np.float64)
    peak = np.max(np.abs(data)) or 1.0
    data = data / peak * gain
    pcm = (data * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(pcm.tobytes())


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


# Gunshot: bright crack + body.
save("shoot.wav", mix(noise(0.16, 22.0, 0.6) * 1.0,
                      tone(140, 0.16, 18.0, "sine") * 0.8,
                      tone(60, 0.2, 14.0, "sine") * 0.6))

# Bullet impact on a zombie.
save("hit.wav", mix(noise(0.09, 30.0, 0.3) * 0.9, tone(180, 0.09, 26.0) * 0.5), 0.7)

# Zombie bite.
save("bite.wav", mix(noise(0.22, 14.0, 0.15) * 0.8,
                     tone(90, 0.22, 12.0, "saw") * 0.6), 0.75)

# Zombie death: falling growl.
n = int(SR * 0.55)
t = np.arange(n) / SR
sweep = np.sin(2 * np.pi * np.cumsum(np.linspace(320, 70, n)) / SR)
save("zombie_die.wav", mix(sweep * env(n, 0.01, 4.0), noise(0.55, 8.0, 0.1) * 0.35), 0.75)

# Pickup: two rising blips.
a = tone(880, 0.09, 8.0)
b = tone(1320, 0.12, 7.0)
save("pickup.wav", mix(np.concatenate([a, b]), np.concatenate([a * 0.4, b * 0.4])), 0.6)

# Player hurt: low buzz.
save("hurt.wav", mix(tone(150, 0.28, 9.0, "square") * 0.7, noise(0.28, 10.0, 0.2) * 0.4), 0.7)

# Wave start: two-note chime.
a = tone(523, 0.18, 6.0)
b = tone(784, 0.3, 5.0)
save("wave.wav", np.concatenate([a, b]), 0.65)

# Game over: descending minor third.
parts = [tone(392, 0.3, 5.0), tone(311, 0.3, 5.0), tone(233, 0.6, 4.0)]
save("gameover.wav", np.concatenate(parts), 0.7)

# Empty magazine click.
save("empty.wav", mix(noise(0.05, 45.0, 0.9) * 0.9, tone(1400, 0.05, 40.0) * 0.4), 0.5)

print("wrote", sorted(os.listdir(OUT)))
