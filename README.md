<p align="center">
  <img src="assets/images/mascots/2.0x/lumi_clapperboard.png" alt="Lumi, the Scenema mascot" width="160" />
</p>

<h1 align="center">SCENEMA.</h1>

<p align="center">
  <strong>Your Personal Cinema Journal — Watch. Write. Remember.</strong>
</p>

<p align="center">
  An offline-first Android watch journal for movies and series built with Flutter.<br />
  Log what you watch, write formatted reviews, inspect your viewing habits, and back up safely to Google Drive or local <code>.zip</code>.
</p>

<p align="center">
  <img alt="Version" src="https://img.shields.io/badge/version-1.1.1%2B4003-5B4FE0" />
  <img alt="Platform" src="https://img.shields.io/badge/Android-8.0%2B%20(API%2026)-1E8E5A" />
  <img alt="Localization" src="https://img.shields.io/badge/l10n-ID%20%7C%20EN-3E3863" />
  <img alt="Offline First" src="https://img.shields.io/badge/storage-Offline--First%20SQLite-5B4FE0" />
</p>

---

## Meet Lumi

**Lumi** is Scenema's official mascot — a calm, curious white cat wearing a pastel lavender film-reel hairpin. Lumi greets new users, guides the first-run spotlight tour, and fills empty states across the app so the journal never feels like a blank database.

| Pose | Asset | Name | Where Lumi Appears |
| :---: | :--- | :--- | :--- |
| <img src="assets/images/mascots/2.0x/lumi_clapperboard.png" alt="Lumi holding a clapperboard" width="76" /> | `lumi_clapperboard.png` | **Director Lumi** | Welcome screen, Home header avatar, empty collection state, Google Drive card, and Tutorial Step 1 (`+` add entry) |
| <img src="assets/images/mascots/2.0x/lumi_search.png" alt="Lumi looking through a magnifying glass" width="76" /> | `lumi_search.png` | **Scout Lumi** | Tutorial Step 2 (filters, `Upcoming`, and Filter & Sort legend) |
| <img src="assets/images/mascots/2.0x/lumi_tips.png" alt="Lumi winking and pointing upward" width="76" /> | `lumi_tips.png` | **Tips Lumi** | Tutorial Step 3 (4 status icon badges and poster long-press actions) |
| <img src="assets/images/mascots/2.0x/lumi_notes.png" alt="Lumi writing notes in a journal" width="76" /> | `lumi_notes.png` | **Journal Lumi** | Empty `Review` card on Detail screen and Tutorial Step 4 (bottom navigation tabs) |
| <img src="assets/images/mascots/2.0x/lumi_star.png" alt="Lumi hugging a golden star" width="76" /> | `lumi_star.png` | **Star Lumi** | Empty Stats dashboard state |

All mascot assets are shipped in Flutter density variants (`1.0x`, `2.0x`, `3.0x`) under [`assets/images/mascots/`](assets/images/mascots/) and decoded with bounded `cacheWidth` values to keep memory usage low.

---

## Features

- **Offline-first catalog:** Browse, search, filter, sort, rate, review, and compute stats with zero account requirement. Stored in local SQLite (`scenema.db`, schema v1) with compressed relative-path JPEG posters (`<= 600px`) and backdrops (`<= 1000px`).
- **Hybrid entry flow:** Search movies and series via TMDB (`/search/multi`) with canonical English genre mapping, `id-ID` to `en-US` synopsis fallback, future-release `Upcoming` auto-detection, and duplicate collection badges — or add entries manually (only **Title** required).
- **4-tab navigation & frameless poster grid:** `Home`, `Stats`, `Tags`, and `Settings` with a center 45° diamond `+` action button. Poster cards use a 24dp tonal icon-only status badge (`Watched`, `Watching`, `Want to Watch`, `Upcoming`), a yellow rating pill (`0.5–10.0` in `0.5` steps), a favorite micro-heart, and a **long-press** action menu (Edit, Favorite, Delete).
- **Safe deletion with Undo:** Deleting an entry holds its local poster/backdrop files until the 4-second Undo snackbar closes, allowing instant restoration of the entry, review, rating, and tags.
- **Read-only Review card & keyboard-safe editor:** Reviews render cleanly as read-only rich text on the Detail screen (with fallback to plain text if stored Delta JSON is corrupted). Editing lives in the Entry Form with a focused 1-row toolbar (`Bold`, `Italic`, `Underline`, `Bullet List`, `Numbered List`) that auto-scrolls above the soft keyboard.
- **Dynamic theme engine:** `Light`, `Dark`, and `Follow Device` modes, 8 curated presets (default **Lumi Lavender `#5B4FE0`**), and a custom HSL Color Picker with automated WCAG AA contrast checks for text and accent tokens.
- **4-step spotlight tutorial:** A lightweight native Flutter `Overlay` coach mark walks new users through `+` add, filters/`Upcoming`, status icons + long-press actions, and bottom tabs. Includes Skip and a **Replay Tutorial** option in Settings.
- **Stats dashboard (`fl_chart`):** `6M` / `12M` segmented toggle, 2×2 summary metrics, Monthly Activity bar chart with soft background tracks, 4-status Donut chart (including `Upcoming`), and Top 5 Genres (falling back to all entries when none are marked watched yet).
- **Resilient backup & restore:** Unified `scenema_backup.zip` format shared between local Export/Import and Google Drive (`appDataFolder` with `latest` + `prev` rotation, Wi-Fi Only default, 30s debounce, 5m throttle, conflict resolution dialog, `PRAGMA integrity_check`, and atomic rollback).
- **Bilingual UI:** Bahasa Indonesia (`id`) and English (`en`) following device locale with manual override in Settings.
- **Tuned for 4 GB RAM devices:** Global `imageCache` cap (`64 MB / 120` entries), `didHaveMemoryPressure` cache clearing, isolate-offloaded JPEG/ZIP processing, SQLite WAL mode, lightweight `queryHomeSummaries` projection, lazy tab mounting, and R8 shrinking.

---

## Visual System (Default Light — Soft Lavender)

| Token | Hex | Role |
| :--- | :---: | :--- |
| Background | `#ECEBFF` | Main app canvas |
| Surface | `#FFFFFF` | Cards, inputs, sheets, bottom bar |
| Highlight Container | `#CFCBFF` | Filter bar region, Drive highlight card, active tab pill |
| Primary | `#5B4FE0` | Actions, active filters, diamond `+` button |
| Text Primary / Secondary | `#1E1B3A` / `#3E3863` | High-contrast body and muted text |
| Rating Pill | `#FFD166` | Star rating badge background (ink `#1E1B3A`) |

---

## Tech Stack

| Layer | Packages / Tools |
| :--- | :--- |
| Framework | Flutter (`Android`, `minSdk 26`, `targetSdk 36`, `com.safin.scenema`) |
| State & DI | `flutter_riverpod` (zero `build_runner` codegen) |
| Local Storage | `sqflite`, `shared_preferences`, `path_provider`, `image`, `image_picker` |
| Rich Text & Charts | `flutter_quill`, `fl_chart`, `intl` |
| Backup & Cloud | `archive`, `share_plus`, `file_picker`, `google_sign_in`, `googleapis`, `connectivity_plus` |
| Network & L10n | `http` (TMDB API), `flutter_localizations` (`id` / `en`) |
| Typography | Bundled `Plus Jakarta Sans` (`assets/fonts/`) |
| Testing | `flutter_test`, `sqflite_common_ffi` |

---

## Project Structure

```text
lib/
├── core/         # Config, image cache bounds, providers, dynamic theme, shared widgets & utils
├── data/         # SQLite db/models/repositories, poster storage, TMDB client, zip & Drive backup
├── features/     # onboarding, shell (+ tutorial overlay), home, detail, entry_form, stats, settings
├── l10n/         # app_en.arb, app_id.arb, generated AppLocalizations
└── main.dart
assets/
├── fonts/        # Bundled Plus Jakarta Sans TTFs
└── images/mascots/  # Lumi mascot poses (1.0x, 2.0x, 3.0x)
docs/
├── setup-keys-guide.md
└── superpowers/specs/2026-12-21-scenema-design.md
```

---

## Getting Started

1. **Install dependencies and generate localizations:**
   ```bash
   flutter pub get
   flutter gen-l10n
   ```

2. **Configure API keys & signing (optional for offline use):**
   Copy [`secrets.example.json`](secrets.example.json) to `secrets.json` (gitignored) and add your `TMDB_API_KEY`. Full instructions for TMDB, Google Drive (`drive.appdata`), SHA-1 fingerprints, and signing live in [`docs/setup-keys-guide.md`](docs/setup-keys-guide.md).

3. **Run checks and tests:**
   ```bash
   flutter analyze
   flutter test
   ```

4. **Build universal Android APK (Android 8.0+):**
   ```bash
   flutter build apk --release --dart-define-from-file=secrets.json
   ```
   Or build smaller per-ABI APKs with `--split-per-abi`.

---

## Attribution

This product uses the TMDB API but is not endorsed or certified by TMDB.
