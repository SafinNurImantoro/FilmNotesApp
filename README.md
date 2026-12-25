<p align="center">
  <img src="assets/images/mascots/2.0x/lumi_clapperboard.png" alt="Lumi, the Scenema mascot" width="164" />
</p>

<h1 align="center">SCENEMA.</h1>

<p align="center">
  <strong>Finish a film tonight. Remember why you loved it next year.</strong>
</p>

<p align="center">
  A private, offline-first Android watch journal for movies and series.<br />
  No forced sign-ups, no social feeds, no cluttered spreadsheets. Just your collection, your ratings, and your own words.
</p>

<p align="center">
  <a href="https://github.com/SafinNurImantoro/FilmNotesApp/releases/latest/download/Scenema-v1.1.1.apk">
    <img alt="Download Scenema v1.1.1 APK" src="https://img.shields.io/badge/Download%20APK-v1.1.1%20(73%20MB)-5B4FE0?style=for-the-badge&logo=android&logoColor=white" />
  </a>
</p>

<p align="center">
  <img alt="Android 8.0+" src="https://img.shields.io/badge/Android-8.0%2B%20(API%2026)-1E8E5A" />
  <img alt="Languages" src="https://img.shields.io/badge/Language-ID%20%7C%20EN-3E3863" />
  <img alt="Storage" src="https://img.shields.io/badge/Offline--First-SQLite-5B4FE0" />
  <a href="https://github.com/SafinNurImantoro/FilmNotesApp/releases">
    <img alt="GitHub Releases" src="https://img.shields.io/badge/Releases-All%20Versions-3E3863" />
  </a>
</p>

---

## Why People Keep a Journal Here

Most movie trackers push public reviews, follower counts, and endless recommendation feeds. If you only want a quiet place to log what you watched and jot down a favorite scene, that noise gets in the way.

Scenema keeps things focused on your own shelf:

- **Works offline from minute one.** Open the app and start logging immediately. Every title, rating, poster, and review lives in local SQLite on your phone, so browsing never depends on a signal or an account.
- **Fast entry, your way.** Search TMDB to pull titles, posters, years, synopses (Indonesian with English fallback), and normalized genre tags in seconds. Future releases are automatically marked `Upcoming`. Want to add something obscure? Enter it manually with just a title.
- **Clean poster browsing.** A frameless grid keeps artwork front and center. Tiny 24dp status icons sit in the top-left corner (`Watched`, `Watching`, `Want to Watch`, `Upcoming`), your personal rating (`0.5` to `10.0`) sits in a yellow pill on the top right, and favorite hearts stay tucked beside the year. Hold any poster to Edit, Favorite, or Delete.
- **A calmer place to write reviews.** Reviews render read-only on the Detail screen so you never hit the keyboard by accident. Tap Edit when you are ready to write with five essentials (`Bold`, `Italic`, `Underline`, bullet lists, numbered lists). While you type, the editor scrolls automatically above the soft keyboard.
- **Colors that fit your mood.** Switch between Light, Dark, and Follow Device modes. Pick from 8 preset palettes (default Lumi Lavender `#5B4FE0`) or dial in your own color with an HSL picker that checks WCAG AA contrast automatically.
- **Mistakes are easy to undo.** Accidentally delete an entry? Tap **Undo** within 4 seconds and Scenema restores the entry, tags, review, and local poster files untouched.
- **Stats without guesswork.** Check your watched split (movies vs. series), average rating, favorites, reviews written, a `6M` / `12M` monthly activity bar chart, a 4-status Donut chart (including `Upcoming`), and your Top 5 genres.
- **Backups you actually control.** Export a single `.zip` file locally whenever you want, or connect optional Google Drive (`appDataFolder`) backup with `latest` + `prev` safety slots, Wi-Fi Only defaults, conflict prompts before overwriting, and integrity checks on restore.
- **Speaks Indonesian and English.** Follows your phone language by default, with a manual switch in Settings.

---

## Meet Lumi

**Lumi** is Scenema's official mascot, a curious white cat wearing a pastel lavender film-reel hairpin. Lumi greets you on launch, walks you through the 4-step first-run spotlight tour, and keeps empty screens warm and approachable.

| Lumi | Name | Role in the App |
| :---: | :--- | :--- |
| <img src="assets/images/mascots/2.0x/lumi_clapperboard.png" alt="Lumi holding a clapperboard" width="76" /> | **Director Lumi** | Welcome screen, Home header avatar, empty collection state, Google Drive card, and Tutorial Step 1 (add entry button) |
| <img src="assets/images/mascots/2.0x/lumi_search.png" alt="Lumi looking through a magnifying glass" width="76" /> | **Scout Lumi** | Tutorial Step 2 (quick filters, `Upcoming`, and Filter & Sort status legend) |
| <img src="assets/images/mascots/2.0x/lumi_tips.png" alt="Lumi winking and pointing upward" width="76" /> | **Tips Lumi** | Tutorial Step 3 (4 status icon badges and poster long-press shortcuts) |
| <img src="assets/images/mascots/2.0x/lumi_notes.png" alt="Lumi writing notes in a journal" width="76" /> | **Journal Lumi** | Empty `Review` card on Detail screen and Tutorial Step 4 (bottom navigation tabs) |
| <img src="assets/images/mascots/2.0x/lumi_star.png" alt="Lumi hugging a golden star" width="76" /> | **Star Lumi** | Empty Stats dashboard state |

All five poses ship in `1.0x`, `2.0x`, and `3.0x` density assets under [`assets/images/mascots/`](assets/images/mascots/).

---

## Download & Install

**[Download Scenema v1.1.1 (`Scenema-v1.1.1.apk`)](https://github.com/SafinNurImantoro/FilmNotesApp/releases/latest/download/Scenema-v1.1.1.apk)** (73.21 MB, universal APK)

1. Tap the download link above from your Android phone.
2. Open `Scenema-v1.1.1.apk` and allow installs from your browser or file manager if Android asks.
3. Choose **Install** (or **Update** if you already have an older Scenema release installed; your local entries, reviews, and posters stay intact).
4. On your first launch, Lumi runs a quick 4-step spotlight tour (you can skip it anytime or replay it later from `Settings -> Replay Tutorial`).

**Compatibility:** Android **8.0 (API 26)** or newer, covering `arm64-v8a`, `armeabi-v7a`, and `x86_64` in one file. You can verify the release notes and SHA-256 checksum on the [Releases page](https://github.com/SafinNurImantoro/FilmNotesApp/releases/tag/v1.1.1).

---

## Built Light for Everyday Phones

Scenema is tuned so it stays responsive even on older phones with 4 GB of RAM:

- Local posters resize to `<= 600px` wide (backdrops `<= 1000px`), JPEG quality `80`, and decode with bounded `cacheWidth` buckets.
- Global `imageCache` caps at `64 MB / 120` entries and clears immediately when Android signals memory pressure (`didHaveMemoryPressure`).
- Image resizing and `.zip` backup packing run inside background isolates (`Isolate.run`), keeping scrolling smooth.
- SQLite runs in `WAL` mode with a lightweight `queryHomeSummaries` projection for the Home poster grid.
- Tabs mount lazily on first visit, and release builds enable R8 minification and resource shrinking.

---

## For Developers

### Default Soft Lavender Palette

| Token | Hex | Role |
| :--- | :---: | :--- |
| Background | `#ECEBFF` | Main app canvas |
| Surface | `#FFFFFF` | Cards, inputs, sheets, bottom navigation |
| Highlight Container | `#CFCBFF` | Filter bar region, Drive card, active tab pill |
| Primary | `#5B4FE0` | Primary actions, active chips, diamond `+` button |
| Text Primary / Secondary | `#1E1B3A` / `#3E3863` | High-contrast body and secondary copy |
| Rating Pill | `#FFD166` | Star rating badge background (ink `#1E1B3A`) |

### Tech Stack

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

### Project Structure

```text
lib/
├── core/            # Config, image cache bounds, providers, dynamic theme, shared widgets & utils
├── data/            # SQLite db/models/repositories, poster storage, TMDB client, zip & Drive backup
├── features/        # onboarding, shell (+ tutorial overlay), home, detail, entry_form, stats, settings
├── l10n/            # app_en.arb, app_id.arb, generated AppLocalizations
└── main.dart
assets/
├── fonts/           # Bundled Plus Jakarta Sans TTFs
└── images/mascots/  # Lumi mascot poses (1.0x, 2.0x, 3.0x)
docs/
├── setup-keys-guide.md
└── superpowers/specs/2026-12-21-scenema-design.md
```

### Build from Source

```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
flutter build apk --release --dart-define-from-file=secrets.json
```

Copy [`secrets.example.json`](secrets.example.json) to `secrets.json` (gitignored) to enable TMDB search. Setup instructions for TMDB keys, Google Drive (`drive.appdata`), SHA-1 fingerprints, and release signing are documented in [`docs/setup-keys-guide.md`](docs/setup-keys-guide.md).

---

## Attribution

This product uses the TMDB API but is not endorsed or certified by TMDB.
