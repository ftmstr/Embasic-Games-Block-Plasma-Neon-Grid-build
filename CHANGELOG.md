# Changelog

All notable clean-room offline changes to **Block Plasma: Neon Grid** (*Embasic Games*) are documented in this file.

## [0.1.0+1] - Unreleased (Patched Offline Build, Pending CI Sign-Off)

### Added
- **I003 — Neon Board Rendering & Grid Semantics**:
  - `lib/design/neon_board_painter.dart` and `lib/design/tokens.dart`: multi-layer neon grid painting, active placement highlight, row/column clear preview feedback, and per-cell screen-reader semantics.
- **I004 — Frame-Paced Animations & Reduce Motion**:
  - `lib/features/game/animation_director.dart`: staggered row/column line-clear waves, board shake intensity curve, placement pulse, and full `Reduce Motion` / OS `disableAnimations` bypass.
- **I005 — Procedural Offline Sound & Haptic Feedback**:
  - `android/app/src/main/kotlin/com/embasicgames/block_plasma_neon_grid/MainActivity.kt`: zero-asset procedural Android `AudioTrack` PCM synth (`MethodChannel` `embasic_games/synth_audio`) with no network calls or external audio libraries.
  - `lib/features/game/feedback_service.dart`: synchronized sound/haptic triggers guarded by user toggles and lifecycle rules.
- **I006 — Persistent Settings & Bilingual Localization (EN / TR)**:
  - `lib/data/app_settings.dart` and `lib/features/settings/settings_screen.dart`: atomic `app-settings.json` persistence for Sound, Haptics, Reduce Motion, and Language (`English` / `Türkçe`).
  - `lib/l10n/app_strings.dart`: 100% offline compile-time English & Turkish string catalog.
- **I007 — Offline Lifetime Stats, Achievement Badges & Full Data Reset**:
  - `PlayerStats` (`lib/data/player_stats.dart`), `lib/domain/achievement_catalog.dart`, `lib/features/stats/stats_dialog.dart`: atomic `player-stats.json` persistence, 5 neon achievement badges (`first_clear`, `combo_streak_3`, `lines_25`, `century_100`, `neon_500`), startup delta-merge race protection, and confirmed "Clear All Local Data" wipe across all three local JSON stores.
- **I008 — Store Privacy, Data Safety & Release Checklist**:
  - `PRIVACY_POLICY.md` (EN/TR) with explicit zero-collection and OS-level backup parity disclosures.
  - `docs/play_store/DATA_SAFETY.md`, `docs/play_store/LISTING_EN_TR.md`, `docs/RELEASE_CHECKLIST.md`, and `test/release/release_readiness_test.dart`.
- **I009 — Developer Verification Automation & Release Docs**:
  - `CHANGELOG.md` and `scripts/verify_local_ci.sh` mirroring `.github/workflows/android-debug.yml` offline gates (`flutter pub get`, `flutter analyze`, `flutter test --reporter expanded`, `tool/capture_gameplay_test.dart`, `flutter build apk --debug`).

### Changed
- `GameEngine` (`lib/domain/game_engine.dart`), `lib/data/game_storage.dart`, `lib/main.dart`: Atomic 3-file JSON persistence (`.pending.json` / `.backup.json` / `.json`), corrupt/incompatible save recovery, reactive settings/stats propagation, and expanded UI accessibility at `320x640 @ 2.0x`.

### Verification Note
- Patched workspace defines **127** automated unit, widget, rendering, localization, and release-readiness tests (`NOT_RUN` in container without Flutter SDK; final release gate requires GitHub Actions CI + Android API 35 emulator smoke sign-off).
