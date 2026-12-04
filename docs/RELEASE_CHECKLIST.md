# Android Release Readiness Checklist — Block Plasma: Neon Grid

## 1. Pre-Release Verification Gates (CI & Local SDK Required)
- [ ] Rehydrate & verify branch `feat/p0-flutter-game-core-20261018` in GitHub Actions (`android-debug.yml`, Flutter `3.47.7`, Java `17`).
- [ ] Verify lockfile & Android platform integrity:
  - `flutter pub get`
  - `git diff --exit-code -- pubspec.lock android` *(update expected check only when intentional release signing or icon assets are committed on release branch)*
- [ ] Run static analysis & full test suite:
  - `flutter analyze`
  - `flutter test --reporter expanded`
- [ ] Run Flutter renderer golden screenshot verification (`4` PNG frames):
  - `flutter test --update-goldens --reporter expanded tool/capture_gameplay_test.dart`
- [ ] Run Android API 35 emulator smoke test (`9` PNG frames + cold-restart restore):
  - `bash scripts/android_emulator_smoke.sh` (verifies cold launch, `PLAY`, tile placement `SCORE 73 -> 78`, kill & cold-restart restore).

## 2. Brand, Privacy & Store Assets Before Play Console Upload
- [ ] Replace starter Flutter launcher icons (`android/app/src/main/res/mipmap-*`) with approved Embasic Games *Block Plasma: Neon Grid* adaptive icon assets.
- [ ] Decide whether to explicitly set `android:allowBackup="false"` in `AndroidManifest.xml` on the release branch to match strict zero-cloud-backup expectations, or retain OS backup disclosure in `PRIVACY_POLICY.md`.
- [ ] Confirm final production `applicationId` (`com.embasicgames.block_plasma_neon_grid`) and bump `version:` in `pubspec.yaml` (`<semver>+<buildNumber>`).
- [ ] Capture Play Store phone screenshots (EN & TR) and feature graphic.

## 3. Clean-Room Release Signing (Never Commit Secrets)
1. Generate or locate the upload keystore **strictly outside** the repository (`~/.android/embasic-upload.jks`).
2. Create an untracked, gitignored `android/key.properties` file locally during release builds (`.gitignore` already ignores `android/key.properties`, `*.keystore`, `*.jks`, `*.p12`, `*.pem`, `*.key`).
3. Build & verify signed Android App Bundle:
   ```sh
   flutter build appbundle --release
   sha256sum build/app/outputs/bundle/release/app-release.aab
   ```
4. Test the `.aab` locally with `bundletool build-apks` + `bundletool install-apks` on a physical Android device (60 FPS frame pacing check + sound/haptics + cold restart state recovery).
5. Publish `PRIVACY_POLICY.md` URL and complete Play Console Data Safety using `docs/play_store/DATA_SAFETY.md`.
