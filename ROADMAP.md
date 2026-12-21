# Zombie Survival — step by step

Rule: no next step until confirmation is given. Every step ends with a fresh
APK assembled into the phone's Downloads folder, installed and tested.

- [x] **Step 0** — Project structure + GitHub/Actions checks (no gameplay yet)
- [ ] **Step 1** — Android export preset, signing keystore, GitHub Actions workflow, APK -> Downloads
- [ ] **Step 2** — Player movement + virtual joystick/buttons on a 3D ground
- [ ] **Step 3** — Zombies: spawn, chase, damage
- [ ] **Step 4** — Combat + HUD (health/ammo) + game over / restart
- [ ] **Step 5** — Waves, pickups, audio, polish

Note: the same signing keystore and a monotonic `versionCode` will be kept
across builds so a reinstall/update never fails with a signature or downgrade error.
