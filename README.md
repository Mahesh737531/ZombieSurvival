# Zombie Survival (Godot 4.7.2)

Android-only game. All controls are on-screen virtual buttons.

Builds run in GitHub Actions (`Godot Android Build`); each confirmed step
produces a fresh APK that is copied into this phone's Downloads folder.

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
  `export_presets.cfg` (now: 1). Never lower it.
- Package id stays `com.mahesh737531.zombiesurvival`.

Current status: **Step 1 — Android export + CI + APK delivery working**.
Gameplay is still a placeholder; added one confirmed step at a time.
