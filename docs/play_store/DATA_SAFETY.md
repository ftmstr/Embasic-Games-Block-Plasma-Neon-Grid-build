# Google Play Console — Data Safety Declaration Reference

- **App:** Block Plasma: Neon Grid
- **Publisher:** Embasic Games
**Package:** `com.embasicgames.block_plasma_neon_grid`

## 1. Summary Answers for Play Console
- **Does your app collect or share any of the required user data types?**
  **No**
- **Data collected: None**
- **Data shared: None**
- **Is all user data encrypted in transit?**
  Not applicable (zero network transmission; `android.permission.INTERNET` is absent from `AndroidManifest.xml`).
- **Do you provide a way for users to request that their data is deleted?**
  Yes — in-app local wipe control (**Settings → Clear All Local Data** / `SettingsScreen`) deletes `game-state.*`, `app-settings.*`, and `player-stats.*` atomically from internal app storage (`Context.filesDir`).

## 2. Permissions & Backup Audit
| Check | Value in Current Build |
| --- | --- |
| `INTERNET` / `ACCESS_NETWORK_STATE` | None (offline-only) |
| `AD_ID` / AdMob / Firebase / Analytics | None (`pubspec.yaml` depends solely on `flutter` SDK) |
| Storage permissions (`READ/WRITE_EXTERNAL_STORAGE`) | None (uses private `filesDir` via `MainActivity.kt` `MethodChannel`) |
| Audio generation | Procedural Android `AudioTrack` PCM synth inside `MainActivity.kt` (no microphone / `RECORD_AUDIO`) |
| Android `allowBackup` | Not explicitly disabled (`allowBackup` omitted in `AndroidManifest.xml`); release checklist tracks deciding `android:allowBackup="false"` before Play Console submission |
