"""Process the three sound archives into the game's audio folder (OGG Vorbis).

- trims leading/trailing silence
- normalises loudness (EBU R128, -16 LUFS)
- mono, 44.1 kHz, OGG q4
- gunshots also get a low bass layer (low-passed copy) and a short tail (short echo)

Run: python tools/build_sfx.py
"""
import os
import subprocess

SRC = "/scratch/work/sfx_src"
OUT = "/scratch/work/proj/audio"
os.makedirs(OUT, exist_ok=True)

TRIM = ("silenceremove=start_periods=1:start_duration=0:start_threshold=-50dB:"
        "stop_periods=1:stop_duration=0.02:stop_threshold=-50dB")
NORM = "loudnorm=I=-16:TP=-1.5:LRA=11"
TAIL = "aecho=0.8:0.45:55|115:0.30|0.14"


def run(src, dst, gun=False, gain=0.0):
    chain = [TRIM, NORM]
    if gun:
        # original + a low-passed copy of itself = punch; then a short tail
        chain = [TRIM, NORM]
        filt = ("[0:a]" + ",".join(chain) + "[a];"
                "[a]asplit=2[main][b];"
                "[b]lowpass=f=130,volume=1.6[bass];"
                "[main][bass]amix=inputs=2:duration=longest:normalize=0,"
                + TAIL + ",alimiter=limit=0.95[out]")
    else:
        filt = "[0:a]" + ",".join(chain) + ",volume=%sdB,alimiter=limit=0.95[out]" % gain
    cmd = ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", src,
           "-filter_complex", filt, "-map", "[out]",
           "-ac", "1", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "4", dst]
    subprocess.run(cmd, check=True)
    dur = subprocess.run(["ffmpeg", "-hide_banner", "-i", dst], capture_output=True,
                         text=True).stderr
    for line in dur.splitlines():
        if "Duration" in line:
            d = line.split("Duration:")[1].split(",")[0].strip()
            break
    else:
        d = "?"
    print("%-34s -> %-26s %s  %5.1f KB" % (
        os.path.relpath(src, SRC), os.path.basename(dst), d, os.path.getsize(dst) / 1024))


# ---------------------------------------------------------------- footsteps (CC0)
for surface in ["Stone", "Sand"]:
    tag = "stone" if surface == "Stone" else "sand"
    idx = 1
    for side in ["L", "R"]:
        for n in (1, 2, 3):
            src = "%s/foot/Fantozzi-footsteps/ogg/Fantozzi-%s%s%d.ogg" % (SRC, surface, side, n)
            run(src, "%s/foot_%s_%d.ogg" % (OUT, tag, idx))
            idx += 1

# ---------------------------------------------------------------- zombie (CC0)
run("%s/zomb/zombienoise1.ogg" % SRC, "%s/zomb_growl.ogg" % OUT)
run("%s/zomb/zombienoise2.ogg" % SRC, "%s/zomb_attack.ogg" % OUT)
run("%s/zomb/zombienoise3.ogg" % SRC, "%s/zomb_damage.ogg" % OUT)
run("%s/zomb/fastzombie1.ogg" % SRC, "%s/zomb_death.ogg" % OUT)

# ---------------------------------------------------------------- guns (CC-BY 3.0)
run("%s/shots/shots/pistol.wav" % SRC, "%s/gun_pistol.ogg" % OUT, gun=True)
run("%s/shots/shots/shotgun.wav" % SRC, "%s/gun_shotgun.ogg" % OUT, gun=True)
run("%s/shots/shots/cg1.wav" % SRC, "%s/gun_machinegun.ogg" % OUT, gun=True)

# reload: the archive has no reload take, so it is cut from the pistol's own action tail
subprocess.run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
                "-i", "%s/shots/shots/pistol.wav" % SRC,
                "-filter_complex",
                "[0:a]" + TRIM + "," + NORM + ",atrim=start=0.16,asetpts=N/SR/TB,"
                "highpass=f=300,lowpass=f=6000,volume=-4dB,alimiter=limit=0.9[out]",
                "-map", "[out]", "-ac", "1", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "4",
                "%s/gun_reload.ogg" % OUT], check=True)
print("%-34s -> %-26s %5.1f KB" % ("pistol.wav (action tail)", "gun_reload.ogg",
                                  os.path.getsize("%s/gun_reload.ogg" % OUT) / 1024))

print("\ntotal OGG: %d files, %.1f KB" % (
    len([f for f in os.listdir(OUT) if f.endswith(".ogg")]),
    sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT) if f.endswith(".ogg")) / 1024))
