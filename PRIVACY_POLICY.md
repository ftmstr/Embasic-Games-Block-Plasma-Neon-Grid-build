# Privacy Policy — Block Plasma: Neon Grid

- **Developer / Publisher:** Embasic Games
- **Package ID (provisional):** `com.embasicgames.block_plasma_neon_grid`
- **Effective Date:** 2026-11-29
**Supported Languages:** English (`en`), Türkçe (`tr`)

---

## English

**Block Plasma: Neon Grid** is designed to run **100% offline** on your Android device.

### 1. Data We Collect or Transmit
**None.** Embasic Games does **not** collect, transmit, sell, or share any personal data, usage analytics, crash telemetry, advertising identifiers (`AD_ID`), location data, or device fingerprints.

- The Android manifest declares **zero network permissions** (no `INTERNET` permission).
- The app contains **no third-party analytics, tracking, cloud sync, or ad SDKs**.

### 2. Local On-Device Storage
To save your active puzzle session, user preferences, and lifetime score/achievement progress across launches, the app writes private files strictly inside Android's sandboxed app-internal files directory (`Context.filesDir`):

- `game-state.json` (plus atomic `.backup.json` / `.pending.json` rotation): active 8×8 grid cells, 3-piece tray, score, best score, combo count, turn ID, and deterministic RNG state.
- `app-settings.json` (plus atomic `.backup.json` / `.pending.json` rotation): sound toggle, haptics toggle, Calm Effects reduced-motion preference, and language (`en` / `tr`).
- `player-stats.json` (plus atomic `.backup.json` / `.pending.json` rotation): offline games played, lines cleared, blocks placed, highest combo, best score, and unlocked achievement badge IDs.

These files are never transmitted by Embasic Games and stay strictly on your device unless you explicitly enable OS-level backup tools on Android.

### 3. Your Control & Data Deletion
You can permanently delete all locally stored game state, lifetime stats, unlocked badges, and preferences at any time inside the app via:

**Settings → Local Data & Privacy → Clear All Local Data → Erase Data**

Uninstalling the app from Android also removes its internal sandbox directory.

---

## Türkçe

**Block Plasma: Neon Grid**, Android cihazınızda **%100 çevrimdışı** çalışacak şekilde tasarlanmıştır.

### 1. Toplanan veya İletilen Veriler
**Hiçbiri.** Embasic Games hiçbir kişisel veri, kullanım analitiği, çökme telemetrisi, reklam kimliği (`AD_ID`), konum verisi veya cihaz parmak izi **toplamaz, iletmez, satmaz ve paylaşmaz**.

- Android manifest dosyası **sıfır ağ izni** içerir (`INTERNET` izni yoktur).
- Uygulama içinde **üçüncü taraf analitik, izleme, bulut eşitleme veya reklam SDK'sı bulunmaz**.

### 2. Cihaz İçi Yerel Depolama
Devam eden oyununuzu, tercihlerinizi ve başarı rozeti istatistiklerinizi oturumlar arasında saklamak için yalnızca Android'in uygulamaya özel korumalı dosya dizinine (`Context.filesDir`) yerel JSON dosyaları yazılır:

- `game-state.json` (atomik `.backup.json` / `.pending.json` yedekleriyle): 8×8 tahta durumu, tepsideki 3 parça, skor, en iyi skor, kombo sayacı ve deterministik RNG durumu.
- `app-settings.json` (atomik `.backup.json` / `.pending.json` yedekleriyle): ses, titreşim, Sakin Efektler (azaltılmış hareket) ve dil (`en` / `tr`) tercihleri.
- `player-stats.json` (atomik `.backup.json` / `.pending.json` yedekleriyle): çevrimdışı oynanan oyun, temizlenen satır, yerleştirilen blok, en yüksek kombo, en iyi skor ve kazanılan rozet kimlikleri.

Bu dosyalar Embasic Games tarafından hiçbir sunucuya gönderilmez; kullanıcı Android üzerinde işletim sistemi düzeyinde cihaz yedeklemesini açıkça etkinleştirmediği sürece yalnızca cihazınızda kalır.

### 3. Veri Kontrolü ve Silme
Cihazınızdaki tüm kayıtlı oyun tahtasını, istatistikleri, rozetleri ve tercihleri istediğiniz zaman uygulama içinden kalıcı olarak silebilirsiniz:

**Ayarlar → Yerel Veri ve Gizlilik → Tüm Yerel Verileri Sil → Verileri Sil**

Uygulamayı Android cihazınızdan kaldırmak da uygulamaya özel korumalı dizini kalıcı olarak temizler.
