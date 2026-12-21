# Zombie Survival — step by step

Rule: no next step until confirmation is given. Every step ends with a fresh
APK assembled into the phone's Downloads folder, installed and tested.

- [x] **Step 0** — Project structure + GitHub/Actions checks
- [x] **Step 1** — Export preset, committed keystore, GitHub Actions build, APK -> Downloads
- [x] **Step 2** — Player movement + whole-left-half joystick + right-half camera orbit + virtual buttons on a 3D ground
- [x] **Step 3** — Zombies: spawn, chase, damage
- [x] **Step 4** — Combat + HUD (health/ammo) + game over / restart
- [ ] **Step 5** — Waves, pickups, audio, polish

Rebuild safety: same `debug.keystore` every time and monotonic `version/code`
in `export_presets.cfg` (now 17). Camera distance is user-configurable in Settings (range 4–24, default 5) and persisted, focused on upper body. Main character is Maria.fbx at 3.2 m. Idle/walk/run horizontal root motion is stripped so loops stay in place; the supplied `Jumping.fbx` is played unchanged as-is with no physics jump added. Facing is corrected. Zombies: 4 at start, +1 every 7s up to 10, chase and deal 12 damage per second on contact; top-left HP bar and red hit flash show damage. Knockback is small/capped with a 0.6 s hit cooldown; player and zombies are on separate physics layers so they do not shove each other. Step 4: right-shoulder camera offset keeps the character left of the screen-center crosshair; FIRE raycasts from the camera through the crosshair and draws the tracer from a visible pistol muzzle with a muzzle flash (12-round mag, 1.2 s auto-reload, 10 damage per hit, 30 HP zombies), full HUD shows HP/ammo/zombies/kills, game-over overlay with RESTART button.
