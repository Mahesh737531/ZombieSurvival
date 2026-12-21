# Zombie Survival — step by step

Rule: no next step until confirmation is given. Every step ends with a fresh
APK assembled into the phone's Downloads folder, installed and tested.

- [x] **Step 0** — Project structure + GitHub/Actions checks
- [x] **Step 1** — Export preset, committed keystore, GitHub Actions build, APK -> Downloads
- [x] **Step 2** — Player movement + whole-left-half joystick + right-half camera orbit + virtual buttons on a 3D ground
- [ ] **Step 3** — Zombies: spawn, chase, damage
- [ ] **Step 4** — Combat + HUD (health/ammo) + game over / restart
- [ ] **Step 5** — Waves, pickups, audio, polish

Rebuild safety: same `debug.keystore` every time and monotonic `version/code`
in `export_presets.cfg` (now 12). Camera distance is user-configurable in Settings (range 4–24, default 5) and persisted, focused on upper body. Main character is Maria.fbx at 3.2 m. Idle/walk/run horizontal root motion is stripped so loops stay in place; the supplied `Jumping.fbx` is played unchanged as-is with no physics jump added. Facing is corrected.
