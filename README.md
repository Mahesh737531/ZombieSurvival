# Zombie Survival (Godot 4.7.2)

Android-only game. All controls are on-screen virtual buttons.

Builds run in GitHub Actions (`Godot Android Build`); each confirmed step
produces a fresh APK that is copied into this phone's Downloads folder.

## Controls (Step 2b)

- **Left half of screen**: touch anywhere — dynamic virtual joystick (movement is camera-relative)
- **Right half of screen**: drag — orbit the camera (yaw + pitch)
- `JUMP` / `SPRINT` small buttons (bottom-right): jump / hold to sprint. `FIRE` button above them: hold to shoot. A touch starting on a button does not move the camera.
- Main character: `assets/models/Maria.fbx` (auto-scaled to 3.2 m, feet on ground, collision synced)
- Animations: `Standing_Idle` / `Walking` / `Running` / `Jumping` FBX files, merged into one clip set (idle, walk, run loop; jump one-shot). Idle/walk/run horizontal root motion is stripped so loops stay in place; the supplied `Jumping.fbx` plays unchanged as-is (no physics jump is added).
- `SET` button (top-right): settings — drag/slider or `+`/`-` to set camera distance (range 4–24, **default 5**). Saved on device. Camera focuses on upper body for closer framing.
- Keyboard fallback for desktop: WASD move, Space jump, Shift sprint, F fire

## Step 3 — Zombies

- 4 zombies spawn around the player at start; 1 more every 7 seconds (max 10)
- Zombies chase the player and deal 12 damage once per second on contact
- Player health: 100; top-left HP bar drops on hit and the screen flashes red
- Getting hit gives a small, capped knockback with a 0.6 s cooldown; zombies do not physically shove the player
- Full HUD shows HP, ammo, zombie count and kills

## Step 4 — Combat + HUD + Restart

- Shoulder offset keeps the character left of the crosshair. Aim by dragging the right half (camera/crosshair moves together); hold `FIRE` to shoot through the crosshair (12 rounds, auto-reload in 1.2 s)
- Visible pistol is held at the character's right; tracer and muzzle flash start from its muzzle
- Each hit deals 10 damage; 3 hits kill a zombie (30 HP)
- HUD: HP bar + ammo + zombie count + kill count
- At 0 HP a **GAME OVER** overlay appears; tap **RESTART** to restart the run
- All gameplay controls remain on-screen; no keyboard is required

## Download latest APK

```bash
cd /storage/emulated/0/Download/ZombieSurvival
bash download-apk.sh
# -> /storage/emulated/0/Download/ZombieSurvival.apk
```

## Reinstall safety

- `debug.keystore` is committed and reused by every build. Never delete or
  regenerate it unless the app is uninstalled first; otherwise Android will
  reject the update with a signature conflict.
- Before shipping a **new gameplay step**, increment `version/code` in
  `export_presets.cfg` (now: 17). Never lower it.
- Package id stays `com.mahesh737531.zombiesurvival`.

Current status: **Step 4 — combat + full HUD + game over/restart**.
Waves, pickups and audio are not added yet.
