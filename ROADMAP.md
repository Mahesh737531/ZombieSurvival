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
in `export_presets.cfg` (now 9). Camera distance is user-configurable in Settings (default 6) and persisted. Main character is Maria.fbx at 3.2 m with idle/walk/run/jump FBX clips, root motion stripped and facing corrected.
