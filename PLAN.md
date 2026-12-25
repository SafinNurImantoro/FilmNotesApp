# Scenema Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Grouped into **6 Milestones** so each milestone can be executed in its own focused session (**1 Milestone = 1 Chat**).

**Goal:** Build **Scenema**, an offline-first Android Flutter watch journal for movies and series with hybrid TMDB + manual entry, basic rich-text notes, statistics, and resilient Google Drive (`appDataFolder`) + local `.zip` backup/restore.

**Architecture:** Local SQLite via `sqflite` (`scenema.db` v1) paired with relative-path local poster/backdrop storage (`<appDocDir>/posters/`), plain `flutter_riverpod` providers (zero `build_runner` codegen), and a single `scenema_backup.zip` archive pipeline shared between Google Drive (`latest` + `prev` slots) and local Export/Import.

**Tech Stack:** Flutter (Android, `minSdk 24` / `flutter.minSdkVersion`, `com.safin.scenema`), `sqflite`, `path`, `path_provider`, `uuid`, `flutter_riverpod`, `flutter_quill`, `http`, `image_picker`, `image`, `archive`, `share_plus`, `file_picker`, `google_sign_in`, `googleapis`, `connectivity_plus`, `fl_chart`, `shared_preferences`, `intl`, `package_info_plus`, `flutter_localizations` (`id`/`en`), `sqflite_common_ffi` (dev).

**Spec:** `docs/superpowers/specs/2026-12-21-scenema-design.md`

---

## Global Constraints

- Platform: Android only for v1 (`minSdk 24` via `flutter.minSdkVersion` — bumped from 23 because `image_picker_android` requires API 24+; `targetSdk` default of installed Flutter SDK), `applicationId: com.safin.scenema`.
- Zero `build_runner` / codegen dependencies (`sqflite` + manual `flutter_riverpod` providers + built-in Flutter `l10n`).
- Offline-first: all browsing, search, filter, manual CRUD, ratings, notes, and stats must work 100% offline with no forced login.
- Poster & backdrop columns (`poster_path`, `backdrop_path`) store **relative filenames only** inside `<appDocDir>/posters/` (never absolute paths); images resized/compressed to max width `600px` (poster) and `1000px` (backdrop), JPEG quality `80`.
- `PRAGMA foreign_keys = ON;` must be executed on every SQLite connection open so `ON DELETE CASCADE` works.
- Secrets hygiene: `secrets.json`, `key.properties`, `*.jks`, and `*.keystore` must be in `.gitignore`; only `secrets.example.json` is committed. TMDB key injected via `--dart-define-from-file=secrets.json`.
- Typography: `Plus Jakarta Sans` bundled locally in `assets/fonts/` (no runtime font download).
- Localization: `id` and `en` following device locale with fallback `en`, plus manual override in Settings (`system` / `id` / `en`).
- Mandatory TMDB attribution verbatim in About: `"This product uses the TMDB API but is not endorsed or certified by TMDB."`
- Rating scale: `0.5`–`10.0` in `0.5` steps, nullable if unrated.
- Notes formatting toolbar (v1): strictly 1 row with `Bold`, `Italic`, `Underline`, `Bullet List`, `Numbered List` (no inline images or hyperlinks).
- Backup safety: Google Drive uses `appDataFolder` with `scenema_backup_latest.zip` + `scenema_backup_prev.zip`; Wi-Fi Only auto-backup ON by default, 30s debounce, 5m minimum throttle; atomic restore with `PRAGMA integrity_check` and automatic rollback.

---

## Review Focus

1. **Drive conflict on reconnect after reset** — When a user skips Drive during onboarding, adds 1–2 local entries, and later connects a Google account that already has `scenema_backup_latest.zip`, auto-backup must **never** silently overwrite Drive; it must surface the explicit conflict decision and rotate old `latest` → `prev` before any overwrite *(pinned in Task 11)*.
2. **Corrupted, truncated, or future-schema `.zip` on Restore** — Staging validation must reject bad manifests, `schema_version > 1`, missing DBs, or DBs failing `PRAGMA integrity_check` before touching `<appDocDir>`, and roll back cleanly if swapping fails *(pinned in Task 10)*.
3. **Expired Google OAuth Testing-mode token (~7 days)** — Silent sign-in failure or 401/expired auth must never block offline CRUD or crash; it keeps `pendingBackup = true` and exposes a non-intrusive 1-tap reconnect banner in Settings *(pinned in Task 11)*.
4. **Malformed `notes_delta_json` or dropped TMDB image download** — Detail screen must degrade cleanly to `notes_plain_text` if stored Delta JSON is unparseable, and TMDB import must still save metadata even if poster/backdrop download fails *(pinned in Tasks 6 & 8)*.
5. **Deleted default tags & TMDB `id-ID` genre duplication** — Default tags must seed strictly once in `onCreate` (never reappearing after deletion), TMDB genres must map by numeric `genre_id` to canonical English tags (preventing `Action` + `Aksi`), and Home search must match both `title` and `notes_plain_text` *(pinned in Tasks 2 & 7)*.

---

## File Structure Map

```text
e:\Ngulik\FilmNotesApp\
├── PLAN.md
├── docs/
│   ├── setup-keys-guide.md
│   └── superpowers/specs/2026-12-21-scenema-design.md
├── secrets.example.json
├── l10n.yaml
├── pubspec.yaml
├── assets/fonts/                         # Bundled Plus Jakarta Sans TTFs
├── lib/
│   ├── main.dart                         # App entry, ProviderScope, Locale & Theme
│   ├── core/
│   │   ├── config/app_config.dart        # Reads TMDB_API_KEY via String.fromEnvironment
│   │   ├── providers/app_providers.dart  # Shared DI providers (DB, repos, services, prefs)
│   │   └── theme/app_theme.dart          # Colors, typography, dark obsidian-purple ThemeData
│   ├── l10n/
│   │   ├── app_en.arb
│   │   └── app_id.arb
│   ├── data/
│   │   ├── db/
│   │   │   ├── database_helper.dart      # scenema.db v1, schema, seed, VACUUM INTO, close/reopen
│   │   │   ├── models/
│   │   │   │   ├── media_entry.dart      # MediaEntry, MediaType, WatchStatus, EntryFilter, SortOrder
│   │   │   │   └── tag.dart              # Tag
│   │   │   └── repositories/
│   │   │       ├── media_repository.dart # CRUD, duplicate check, search/filter/sort, notes update
│   │   │       ├── tag_repository.dart   # List, create, rename, delete tags & entry bindings
│   │   │       └── stats_repository.dart # Watched counts, avg rating, status dist, top 5, monthly
│   │   ├── storage/
│   │   │   └── poster_storage_service.dart # Resize/compress JPEG, relative paths, orphan pruning
│   │   ├── tmdb/
│   │   │   ├── tmdb_genre_map.dart       # Numeric genre_id -> canonical English tag + K-Drama/Anime
│   │   │   ├── tmdb_models.dart          # TmdbSearchItem, TmdbDetails
│   │   │   └── tmdb_service.dart         # /search/multi, /movie|tv/{id}, overview fallback, image bytes
│   │   └── backup/
│   │       ├── backup_models.dart        # BackupManifest, BackupInfo, RestoreResult, ConflictState
│   │       ├── backup_archive_service.dart # Build .zip, staging validate, atomic restore + rollback
│   │       ├── cloud_backup_client.dart  # Abstract interface for Drive (enables unit test fakes)
│   │       ├── google_drive_backup_service.dart # google_sign_in + googleapis drive.appdata
│   │       ├── local_backup_controller.dart # share_plus export & file_picker import
│   │       └── backup_coordinator.dart   # Conflict rules, Wi-Fi gate, 30s debounce, 5m throttle, pending flag
│   └── features/
│       ├── onboarding/welcome_screen.dart
│       ├── shell/main_shell.dart         # 3-tab Bottom Navigation (Home, Stats, Settings)
│       ├── home/
│       │   ├── home_providers.dart       # Filter/sort/search state + filtered entries provider
│       │   ├── home_screen.dart
│       │   └── widgets/poster_card.dart
│       ├── detail/
│       │   ├── detail_screen.dart
│       │   └── widgets/
│       │       ├── rating_picker_sheet.dart
│       │       └── my_notes_card.dart    # flutter_quill 1-row toolbar + 2s auto-save
│       ├── entry_form/
│       │   ├── tmdb_search_screen.dart
│       │   └── entry_form_screen.dart
│       ├── stats/stats_screen.dart
│       └── settings/
│           ├── settings_screen.dart      # Drive card, local .zip, language, tags, About
│           ├── manage_tags_screen.dart
│           └── widgets/drive_conflict_dialog.dart
└── test/
    ├── core/theme_and_l10n_test.dart
    ├── data/
    │   ├── database_and_repositories_test.dart
    │   ├── poster_storage_service_test.dart
    │   ├── stats_repository_test.dart
    │   ├── tmdb/tmdb_service_test.dart
    │   ├── backup_archive_service_test.dart
    │   └── backup_coordinator_test.dart
    └── features/
        ├── onboarding/welcome_screen_test.dart
        ├── home/home_screen_test.dart
        ├── detail/detail_and_notes_test.dart
        ├── entry_form/entry_form_test.dart
        └── stats/stats_screen_test.dart
```

---

## Milestone Roadmap (1 Milestone = 1 Chat)

| Milestone | Tasks | Deliverable |
| :--- | :--- | :--- |
| **Milestone 1** | Task 1 | Flutter SDK ready, Android project (`com.safin.scenema`), signing keystore + SHA-1 + guide, theme & ID/EN l10n |
| **Milestone 2** | Tasks 2–3 | SQLite v1 (`scenema.db`), repositories, 13-tag one-time seed, local poster compression & orphan cleanup |
| **Milestone 3** | Tasks 4–6 | Welcome onboarding, 3-tab shell, Home grid/filter/search, Detail view, rating picker & My Notes (`flutter_quill`) |
| **Milestone 4** | Tasks 7–8 | Hybrid TMDB search (`genre_id` canonical mapping, `id`/`en` fallback, duplicate check) + Manual form |
| **Milestone 5** | Task 9 | Stats dashboard (`fl_chart`), Settings (language, backup UI shell, About + TMDB attribution), Manage Tags |
| **Milestone 6** | Tasks 10–11 | Unified `.zip` archive, atomic restore + rollback, Google Drive (`latest`+`prev`) anti-overwrite sync & E2E verification |

---

## Milestone 1 — Setup, Signing, Theme & Localization

### Task 1: Flutter Environment, Project Scaffold, Signing, Theme & L10n

**Files:**
- Create: `pubspec.yaml`, `l10n.yaml`, `secrets.example.json`, `docs/setup-keys-guide.md`, `lib/core/config/app_config.dart`, `lib/core/theme/app_theme.dart`, `lib/l10n/app_en.arb`, `lib/l10n/app_id.arb`, `assets/fonts/PlusJakartaSans-*.ttf`
- Modify: `.gitignore`, `android/app/build.gradle.kts` (or `.gradle`), `android/app/src/main/AndroidManifest.xml`, `lib/main.dart`
- Test: `test/core/theme_and_l10n_test.dart`

**Interfaces:**
- Consumes: local Android SDK (`C:\Users\Acer\AppData\Local\Android\Sdk`) and JDK 17.
- Produces:
  - `class AppConfig { static const String tmdbApiKey; static bool get hasTmdbKey; }`
  - `class AppColors { static const Color background, surface, elevatedSurface, border, primary, ratingStar, textPrimary, textSecondary; }`
  - `class AppTheme { static ThemeData dark(); }`
  - Generated `AppLocalizations` supporting `Locale('en')` and `Locale('id')` with key `tmdbAttribution` returning verbatim `"This product uses the TMDB API but is not endorsed or certified by TMDB."`
  - Android release signing configured via gitignored `android/key.properties` + `android/app/upload-keystore.jks`.

- [x] **Step 1: Verify/install Flutter SDK and scaffold Android project**
  - Ensure `flutter` and `dart` are installed and on `PATH`; run `flutter doctor` (confirm Android SDK + JDK 17 recognized).
  - Run `flutter create --org com.safin --project-name scenema --platforms android .` in `e:\Ngulik\FilmNotesApp` (without overwriting `docs/`, `PLAN.md`, or `.git/`).
  - Set `applicationId = "com.safin.scenema"` and `minSdk = 23` in `android/app/build.gradle(.kts)`.
- [x] **Step 2: Configure local signing, secrets, `.gitignore`, and key setup guide**
  - Generate local release keystore via JDK 17 `keytool` at `android/app/upload-keystore.jks`, create `android/key.properties`, wire signing config in Gradle (falling back cleanly to debug signing if `key.properties` is absent).
  - Extract both debug and release **SHA-1** fingerprints and record them in `docs/setup-keys-guide.md` (without passwords/secrets) with concise step-by-step instructions for TMDB API key + Google Cloud Console Drive API + *Test Users*.
  - Create `secrets.example.json` (`{ "TMDB_API_KEY": "" }`), ensure `.gitignore` excludes `secrets.json`, `android/key.properties`, `*.jks`, `*.keystore`.
- [x] **Step 3: Add dependencies, bundled `Plus Jakarta Sans` font, and `l10n.yaml`**
  - Add dependencies from Tech Stack to `pubspec.yaml` (compatible versions with installed Flutter SDK; zero `build_runner`).
  - Place `Plus Jakarta Sans` Regular/Medium/SemiBold/Bold `.ttf` files under `assets/fonts/` and register in `pubspec.yaml`.
  - Add `l10n.yaml` pointing to `lib/l10n`, template `app_en.arb`, output class `AppLocalizations`.
- [x] **Step 4: Write failing test `test/core/theme_and_l10n_test.dart`**
  - Assert `AppTheme.dark().scaffoldBackgroundColor == const Color(0xFF0D0B14)` and `colorScheme.primary == const Color(0xFF6C5CE7)`.
  - Assert `AppLocalizations` resolves `en` and `id` strings (`navHome`, `navStats`, `navSettings`, `tmdbAttribution`).
  - Assert `tmdbAttribution` equals `"This product uses the TMDB API but is not endorsed or certified by TMDB."` in both `en` and `id`.
- [x] **Step 5: Run test to verify it fails**
  - Run: `flutter test test/core/theme_and_l10n_test.dart`
  - Expected: FAIL (`app_theme.dart` / `AppLocalizations` missing).
- [x] **Step 6: Implement `AppConfig`, `AppTheme`, `app_en.arb`, `app_id.arb`, and minimal `lib/main.dart`**
  - Implement exact hex tokens from Spec Section 8 (`#0D0B14`, `#161322`, `#1E1A2E`, `#2C2640`, `#6C5CE7`, `#F5C518`, `#F4F3F8`, `#9E99B5`) with `fontFamily: 'PlusJakartaSans'`.
  - Populate initial `app_en.arb` and `app_id.arb` keys for Welcome, Bottom Nav, Home, Detail, My Notes, Entry Form, Stats, Settings, Backup, and About.
  - Run `flutter gen-l10n`.
- [x] **Step 7: Run tests and analyzer**
  - Run: `flutter test test/core/theme_and_l10n_test.dart && flutter analyze`
  - Expected: PASS, zero errors.
- [x] **Step 8: Commit**
  - `git add .gitignore pubspec.yaml pubspec.lock l10n.yaml secrets.example.json docs/setup-keys-guide.md assets/ lib/ android/ test/core/theme_and_l10n_test.dart`
  - `git commit -m "chore: scaffold Scenema Android app with theme, signing, and id/en l10n"`

---

## Milestone 2 — Offline Database & Local Poster Storage

### Task 2: Domain Models, SQLite DatabaseHelper & Repositories

**Files:**
- Create: `lib/data/db/models/media_entry.dart`, `lib/data/db/models/tag.dart`, `lib/data/db/database_helper.dart`, `lib/data/db/repositories/media_repository.dart`, `lib/data/db/repositories/tag_repository.dart`
- Test: `test/data/database_and_repositories_test.dart`

**Interfaces:**
- Consumes: `sqflite`, `uuid`.
- Produces:
  - `enum MediaType { movie, series }` (DB values `'movie'`, `'series'`)
  - `enum WatchStatus { wantToWatch, watching, watched }` (DB values `'want_to_watch'`, `'watching'`, `'watched'`)
  - `enum SortOrder { newest, highestRating, titleAsc, yearDesc }`
  - `class Tag { final int id; final String name; final bool isDefault; }`
  - `class MediaEntry { final String id; final int? tmdbId; final MediaType mediaType; final String title; final String? originalTitle; final int? releaseYear; final int? runtimeMinutes; final String? synopsis; final String? posterPath; final String? backdropPath; final double? tmdbRating; final double? userRating; final WatchStatus watchStatus; final bool isFavorite; final String? watchedDate; final String? notesDeltaJson; final String? notesPlainText; final int? notesUpdatedAt; final int createdAt; final int updatedAt; final List<Tag> tags; }`
  - `class EntryFilter { final String query; final MediaType? mediaType; final bool favoriteOnly; final WatchStatus? status; final int? tagId; final SortOrder sortOrder; }`
  - `class DatabaseHelper { static const int schemaVersion = 1; Future<Database> get database; Future<void> close(); Future<void> reopen(); Future<void> createSnapshotTo(String destinationPath); String get dbPath; }`
  - `class TagRepository { Future<List<Tag>> getAllTags(); Future<Tag> getOrCreateTag(String name); Future<void> renameTag(int id, String newName); Future<void> deleteTag(int id); }`
  - `class MediaRepository { Future<MediaEntry> upsertEntry(MediaEntry entry, {List<int>? tagIds}); Future<MediaEntry?> getById(String id); Future<MediaEntry?> findByTmdb(int tmdbId, MediaType type); Future<List<MediaEntry>> queryEntries(EntryFilter filter); Future<void> deleteEntry(String id); Future<void> toggleFavorite(String id, bool isFavorite); Future<void> updateRating(String id, double? rating); Future<void> updateStatus(String id, WatchStatus status, {String? watchedDate}); Future<void> updateNotes(String id, {required String? deltaJson, required String? plainText, required int updatedAtMs}); Future<int> countEntries(); Future<Set<String>> getReferencedImageFilenames(); }`

- [x] **Step 1: Write failing tests in `test/data/database_and_repositories_test.dart`** (using `sqflite_common_ffi` in temp dir)
  - `seeds_13_default_tags_once_and_does_not_reseed_deleted_default`: open DB, assert 13 tags (`Action`..`K-Pop`), delete `K-Pop`, close & reopen DB, assert `K-Pop` stays deleted (**Review Focus #5**).
  - `enforces_case_insensitive_unique_tag_and_cascade_delete`: `getOrCreateTag('action')` returns existing `Action`; deleting an entry removes its `entry_tags` rows via `PRAGMA foreign_keys = ON`.
  - `enforces_unique_tmdb_id_per_media_type_only`: allows same `tmdbId` for `movie` and `series`, rejects duplicate `(tmdbId, movie)`; allows multiple manual entries with `tmdbId == null`.
  - `query_filters_combine_mediaType_favorite_status_tag_sort_and_notes_search`: verifies `query` matches both `title` and `notes_plain_text` (**Review Focus #5**), `favoriteOnly` combines with `mediaType`, and all 4 `SortOrder` values sort properly.
  - `createSnapshotTo_produces_integrity_ok_sqlite_file`: writes snapshot via `VACUUM INTO`, opens snapshot and asserts `PRAGMA integrity_check == 'ok'` and entry count matches.
- [x] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/data/database_and_repositories_test.dart`
  - Expected: FAIL (files not defined).
- [x] **Step 3: Implement models, `DatabaseHelper`, `TagRepository`, and `MediaRepository`**
  - Implement exact schema & 5 indexes from Spec Section 5 (incl. partial unique index `idx_entries_tmdb_unique`).
  - Run `PRAGMA foreign_keys = ON;` in `onConfigure`.
  - Seed the 13 default tags strictly inside `onCreate`.
  - Auto-populate `watchedDate` (`YYYY-MM-DD` today) in `upsertEntry`/`updateStatus` only when transitioning to `WatchStatus.watched` and `watchedDate == null` (never overwrite an explicit user-supplied or cleared date on edit).
- [x] **Step 4: Run tests and analyzer**
  - Run: `flutter test test/data/database_and_repositories_test.dart && flutter analyze`
  - Expected: PASS.
- [x] **Step 5: Commit**
  - `git add lib/data/db/ test/data/database_and_repositories_test.dart`
  - `git commit -m "feat: add SQLite schema, models, and media/tag repositories"`

---

### Task 3: Local Poster & Backdrop Storage Service

**Files:**
- Create: `lib/data/storage/poster_storage_service.dart`
- Test: `test/data/poster_storage_service_test.dart`

**Interfaces:**
- Consumes: `image` package, `path`.
- Produces:
  - `class PosterProcessingException implements Exception { final String message; }`
  - `class PosterStorageService { PosterStorageService({required String postersDirPath}); String get postersDirPath; Future<String> savePosterBytes(String entryId, Uint8List bytes); Future<String> saveBackdropBytes(String entryId, Uint8List bytes); File? resolveFile(String? relativeFilename); Future<void> deleteFile(String? relativeFilename); Future<int> pruneOrphans(Set<String> activeFilenames); }`

- [x] **Step 1: Write failing tests in `test/data/poster_storage_service_test.dart`**
  - `savePosterBytes_resizes_to_max_600_and_returns_relative_filename`: input 1200×1800 PNG → returns `<entryId>_poster.jpg`, saved JPEG has width `<= 600` and no directory separators.
  - `saveBackdropBytes_resizes_to_max_1000_and_returns_relative_filename`: input 1920×1080 PNG → returns `<entryId>_backdrop.jpg`, saved JPEG has width `<= 1000`.
  - `savePosterBytes_throws_typed_exception_on_invalid_bytes`: random garbage bytes throw `PosterProcessingException`.
  - `pruneOrphans_deletes_only_unreferenced_files`: keeps active filenames, deletes orphan files, returns deleted count.
- [x] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/data/poster_storage_service_test.dart`
  - Expected: FAIL.
- [x] **Step 3: Implement `PosterStorageService`**
  - Decode bytes with `image` package, resize only when width exceeds max (`600` / `1000`), encode JPEG quality `80`, write atomically via temp file rename, return basename only.
  - Resolve null/empty filenames safely to `null` and guard against path traversal (`path.basename`).
- [x] **Step 4: Run tests and analyzer**
  - Run: `flutter test test/data/poster_storage_service_test.dart && flutter analyze`
  - Expected: PASS.
- [x] **Step 5: Commit**
  - `git add lib/data/storage/poster_storage_service.dart test/data/poster_storage_service_test.dart`
  - `git commit -m "feat: add local poster compression and orphan cleanup service"`

---

## Milestone 3 — Core UI: Onboarding, Home, Detail & My Notes

### Task 4: Core Riverpod Providers, Welcome Screen & Main Shell

**Files:**
- Create: `lib/core/providers/app_providers.dart`, `lib/features/onboarding/welcome_screen.dart`, `lib/features/shell/main_shell.dart`
- Modify: `lib/main.dart`
- Test: `test/features/onboarding/welcome_screen_test.dart`

**Interfaces:**
- Consumes: `DatabaseHelper`, `MediaRepository`, `TagRepository`, `PosterStorageService`, `SharedPreferences`, `AppTheme`, `AppLocalizations`.
- Produces:
  - Providers in `app_providers.dart`: `sharedPreferencesProvider`, `databaseHelperProvider`, `mediaRepositoryProvider`, `tagRepositoryProvider`, `posterStorageServiceProvider`, `localeOverrideProvider` (`StateNotifierProvider<LocaleOverrideNotifier, Locale?>`), `onboardingCompleteProvider` (`StateNotifierProvider<OnboardingNotifier, bool>`), `dataVersionProvider` (`StateProvider<int>` — bumped on every DB mutation so Home/Stats/Backup react immediately).
  - `WelcomeScreen({VoidCallback? onConnectDrive})` — renders `SCENEMA.`, tagline, **"Mulai Sekarang (Tanpa Akun)"** (marks onboarding complete → enters `MainShell`), and **"Hubungkan Google Drive"** (invokes Drive connect hook, wired in Task 11).
  - `MainShell` — 3-tab Bottom Navigation (`Home`, `Stats`, `Settings`), preserving tab state via `IndexedStack`.

- [x] **Step 1: Write failing widget test `test/features/onboarding/welcome_screen_test.dart`**
  - `renders_scenema_branding_and_two_action_buttons`: verifies `SCENEMA.` text and both primary/secondary buttons visible in both `en` and `id` locales.
  - `tapping_start_without_account_marks_onboarding_done_and_opens_main_shell`: verifies `onboardingCompleteProvider` becomes `true` and 3 bottom-nav tabs appear.
- [x] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/features/onboarding/welcome_screen_test.dart`
  - Expected: FAIL.
- [x] **Step 3: Implement `app_providers.dart`, `WelcomeScreen`, `MainShell`, and update `lib/main.dart`**
  - Wire `ProviderScope` overrides in `main.dart` after initializing `SharedPreferences` and `PosterStorageService` directory.
  - Bind `MaterialApp.locale` to `localeOverrideProvider` (falling back to device locale via `supportedLocales: [Locale('en'), Locale('id')]` and `localeResolutionCallback` defaulting non-ID to `Locale('en')`).
  - Place lightweight placeholder bodies for `Stats` and `Settings` until Tasks 5 and 9.
- [x] **Step 4: Run tests and analyzer**
  - Run: `flutter test test/features/onboarding/welcome_screen_test.dart && flutter analyze`
  - Expected: PASS.
- [x] **Step 5: Commit**
  - `git add lib/core/providers/ lib/features/onboarding/ lib/features/shell/ lib/main.dart test/features/onboarding/welcome_screen_test.dart`
  - `git commit -m "feat: add core providers, Scenema welcome screen, and 3-tab shell"`

---

### Task 5: Home Catalog Screen (Search, Filters, Sort & Poster Grid)

**Files:**
- Create: `lib/features/home/home_providers.dart`, `lib/features/home/widgets/poster_card.dart`, `lib/features/home/home_screen.dart`
- Modify: `lib/features/shell/main_shell.dart`
- Test: `test/features/home/home_screen_test.dart`

**Interfaces:**
- Consumes: `mediaRepositoryProvider`, `tagRepositoryProvider`, `posterStorageServiceProvider`, `dataVersionProvider`, `EntryFilter`, `SortOrder`.
- Produces:
  - `entryFilterProvider` (`StateNotifierProvider<EntryFilterNotifier, EntryFilter>`)
  - `filteredEntriesProvider` (`FutureProvider<List<MediaEntry>>`)
  - `allTagsProvider` (`FutureProvider<List<Tag>>`)
  - `HomeScreen` — wired to `MainShell` tab 0.
  - `PosterCard({required MediaEntry entry, required VoidCallback onTap, required VoidCallback onEdit, required VoidCallback onToggleFavorite, required VoidCallback onDelete})`

- [x] **Step 1: Write failing widget test `test/features/home/home_screen_test.dart`**
  - `shows_empty_state_with_add_button_when_no_entries`.
  - `filters_independently_by_media_type_and_favorite_and_single_select_tag`: selecting `Film` + `Favorit` returns only favorite movies; tapping a second tag replaces the first (single-select); tapping `×` clears active tag.
  - `uses_2_columns_below_360dp_and_3_columns_at_400dp`: checks `GridView` `crossAxisCount` adapts at width `340` vs `400`.
- [x] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/features/home/home_screen_test.dart`
  - Expected: FAIL.
- [x] **Step 3: Implement `home_providers.dart`, `PosterCard`, and `HomeScreen`**
  - Search bar (300ms debounce, clears cleanly) + `+` button (navigates to `TmdbSearchScreen` once Task 8 exists, or callback).
  - Quick row: `Semua` / `Film` / `Series` + separate `Favorit` toggle chip + Status filter chip/sheet + Sort menu.
  - Horizontal single-select tag pills with glowing `#6C5CE7` active state and `×` reset chip.
  - Active header label + item count; trailing `+ Tambah Tontonan` dashed card at end of grid.
  - Poster placeholder icon when `posterPath == null` or file missing on disk.
- [x] **Step 4: Run tests and analyzer**
  - Run: `flutter test test/features/home/home_screen_test.dart && flutter analyze`
  - Expected: PASS.
- [x] **Step 5: Commit**
  - `git add lib/features/home/ lib/features/shell/main_shell.dart test/features/home/home_screen_test.dart`
  - `git commit -m "feat: implement Home catalog with filters, sort, and responsive poster grid"`

---

### Task 6: Detail Screen, Rating Picker & My Notes (`flutter_quill`)

**Files:**
- Create: `lib/features/detail/widgets/rating_picker_sheet.dart`, `lib/features/detail/widgets/my_notes_card.dart`, `lib/features/detail/detail_screen.dart`
- Modify: `lib/features/home/home_screen.dart` (navigate card tap to `DetailScreen`)
- Test: `test/features/detail/detail_and_notes_test.dart`

**Interfaces:**
- Consumes: `mediaRepositoryProvider`, `posterStorageServiceProvider`, `dataVersionProvider`, `MediaEntry`, `WatchStatus`.
- Produces:
  - `DetailScreen({required String entryId})`
  - `class RatingPickerResult { final double? value; const RatingPickerResult(this.value); }`
  - `RatingPickerSheet.show(BuildContext context, {double? initialRating}) -> Future<RatingPickerResult?>` (`null` = dismissed without change, `RatingPickerResult(null)` = cleared, `RatingPickerResult(8.5)` = selected)
  - `MyNotesCard({required String? initialDeltaJson, required String? initialPlainText, required int? lastEditedMs, required Future<void> Function(String deltaJson, String plainText) onSave})`

- [x] **Step 1: Write failing widget test `test/features/detail/detail_and_notes_test.dart`**
  - `rating_picker_supports_half_step_0_5_to_10_0_and_clear`: verifies selecting `8.5` returns `RatingPickerResult(8.5)`, clearing returns `RatingPickerResult(null)`, and dismissing returns `null`.
  - `my_notes_card_degrades_gracefully_on_malformed_delta_json`: passes `"{invalid json"` and `initialPlainText: "Fallback note"` → renders `"Fallback note"` without throwing (**Review Focus #4**).
  - `my_notes_card_toolbar_contains_only_5_basic_formatting_controls`: asserts Bold, Italic, Underline, Bullet List, Numbered List exist and no image/link buttons exist.
  - `my_notes_card_triggers_save_on_explicit_button_and_2s_debounce`: edits text, verifies Save button calls `onSave` with valid Delta JSON and plain text, and debounce triggers after 2 seconds.
- [x] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/features/detail/detail_and_notes_test.dart`
  - Expected: FAIL.
- [x] **Step 3: Implement `RatingPickerSheet`, `MyNotesCard`, and `DetailScreen`**
  - Blurred backdrop header + crisp poster, back button, bookmark favorite toggle, `⋮` menu (Edit Info, Hapus with confirmation dialog).
  - Metadata row (`Year • Type • Runtime`), tappable personal rating (`★ 8.5 / 10`), small optional TMDB rating badge, interactive status pill (`Selesai ▾`), expandable synopsis (>3 lines), tag chips.
  - `MyNotesCard` using `flutter_quill` with stripped 1-row toolbar (`Bold`, `Italic`, `Underline`, `Bullet List`, `Numbered List`), `Last edited` timestamp, 2s debounced auto-save, explicit **Simpan Catatan** button, and flush-on-dispose if dirty.
  - On malformed `notes_delta_json`, catch decode error and initialize `Document()..insert(0, initialPlainText ?? '')`.
- [x] **Step 4: Run tests and analyzer**
  - Run: `flutter test test/features/detail/detail_and_notes_test.dart && flutter analyze`
  - Expected: PASS.
- [x] **Step 5: Commit**
  - `git add lib/features/detail/ lib/features/home/home_screen.dart test/features/detail/detail_and_notes_test.dart`
  - `git commit -m "feat: add Detail screen, 0.5-step rating picker, and My Notes editor"`

---

## Milestone 4 — Hybrid Entry Flow: TMDB Search + Manual Form

### Task 7: TMDB Genre Map & API Service

**Files:**
- Create: `lib/data/tmdb/tmdb_genre_map.dart`, `lib/data/tmdb/tmdb_models.dart`, `lib/data/tmdb/tmdb_service.dart`
- Test: `test/data/tmdb/tmdb_service_test.dart`

**Interfaces:**
- Consumes: `http.Client`, `AppConfig.tmdbApiKey`, `MediaType`.
- Produces:
  - `class TmdbGenreMap { static List<String> mapGenres({required MediaType mediaType, required List<int> genreIds, required List<String> originCountries}); }`
  - `class TmdbSearchItem { final int tmdbId; final MediaType mediaType; final String title; final String? originalTitle; final int? releaseYear; final String? posterUrl; final double? tmdbRating; }`
  - `class TmdbDetails { final int tmdbId; final MediaType mediaType; final String title; final String? originalTitle; final int? releaseYear; final int? runtimeMinutes; final String? synopsis; final double? tmdbRating; final String? posterUrl; final String? backdropUrl; final List<String> canonicalTags; }`
  - `class TmdbService { TmdbService({required String apiKey, http.Client? client}); Future<List<TmdbSearchItem>> searchMulti(String query, {required String localeCode}); Future<TmdbDetails> fetchDetails(int tmdbId, MediaType type, {required String localeCode}); Future<Uint8List?> downloadImage(String url); }`

- [x] **Step 1: Write failing unit tests in `test/data/tmdb/tmdb_service_test.dart`** (mock `http.Client`)
  - `genre_map_converts_numeric_ids_to_canonical_english_and_auto_tags_kdrama_anime`: verifies `28 → Action`, `878 → Sci-Fi`, `10765 → Sci-Fi`, `tv` + `originCountries: ['KR']` adds `K-Drama`, `Animation (16)` + `['JP']` adds `Anime`, and deduplicates (**Review Focus #5**).
  - `searchMulti_filters_out_person_and_keeps_movie_and_tv`: returns only `MediaType.movie` and `MediaType.series`.
  - `fetchDetails_requests_id_ID_and_falls_back_to_en_US_when_overview_empty`: verifies second request fetches `language=en-US` and populates `synopsis` while keeping numeric `genre_id` canonical tags.
  - `downloadImage_returns_null_on_network_error_without_throwing`.
- [x] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/data/tmdb/tmdb_service_test.dart`
  - Expected: FAIL.
- [x] **Step 3: Implement `tmdb_genre_map.dart`, `tmdb_models.dart`, and `tmdb_service.dart`**
  - Map all standard TMDB movie & TV numeric genre IDs (`28`, `12`, `16`, `35`, `80`, `99`, `18`, `10751`, `14`, `36`, `27`, `10402`, `9648`, `10749`, `878`, `10770`, `53`, `10752`, `37`, `10759`, `10762`, `10763`, `10764`, `10765`, `10766`, `10767`, `10768`).
  - Use `w500` for poster URL and `w780` for backdrop URL (`https://image.tmdb.org/t/p/...`).
  - Map app locale `'id'` → `'id-ID'`, else `'en-US'`.
- [x] **Step 4: Run tests and analyzer**
  - Run: `flutter test test/data/tmdb/tmdb_service_test.dart && flutter analyze`
  - Expected: PASS.
- [x] **Step 5: Commit**
  - `git add lib/data/tmdb/ test/data/tmdb/tmdb_service_test.dart`
  - `git commit -m "feat: add TMDB service with numeric genre mapping and overview fallback"`

---

### Task 8: Hybrid TMDB Search & Manual Entry / Edit Form Screens

**Files:**
- Create: `lib/features/entry_form/tmdb_search_screen.dart`, `lib/features/entry_form/entry_form_screen.dart`
- Modify: `lib/core/providers/app_providers.dart` (add `tmdbServiceProvider`), `lib/features/home/home_screen.dart` (`+` & empty state open `TmdbSearchScreen`), `lib/features/detail/detail_screen.dart` (Edit Info opens `EntryFormScreen`)
- Test: `test/features/entry_form/entry_form_test.dart`

**Interfaces:**
- Consumes: `tmdbServiceProvider`, `mediaRepositoryProvider`, `tagRepositoryProvider`, `posterStorageServiceProvider`, `dataVersionProvider`, `image_picker`, `connectivity_plus`.
- Produces:
  - `TmdbSearchScreen` — 400ms debounced TMDB search, duplicate badge (`"Sudah ada di koleksi"`) with direct jump to `DetailScreen`, graceful offline / missing API key banner, always-visible **"Tambah Manual"** action.
  - `EntryFormScreen({MediaEntry? existingEntry, TmdbDetails? prefillTmdb})` — Create/Edit form with only **Title** required, gallery poster picker, status, rating (`0.5–10.0`), watched date, year, runtime, multi-select tags + inline create new tag, synopsis.

- [x] **Step 1: Write failing widget tests in `test/features/entry_form/entry_form_test.dart`**
  - `manual_form_saves_with_title_only_and_rejects_empty_title`.
  - `prefill_from_tmdb_saves_entry_even_when_image_download_fails`: fake `TmdbService.downloadImage` returns `null` → entry is still saved with metadata and `posterPath == null` (**Review Focus #4**).
  - `tmdb_search_shows_duplicate_badge_for_existing_tmdb_id_and_offers_manual_button`.
- [x] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/features/entry_form/entry_form_test.dart`
  - Expected: FAIL.
- [x] **Step 3: Implement `TmdbSearchScreen`, `EntryFormScreen`, and wire navigation from Home/Detail**
  - Map `TmdbDetails.canonicalTags` via `tagRepository.getOrCreateTag` inside the save flow.
  - Download poster/backdrop bytes asynchronously when saving from TMDB; swallow download/processing errors silently with a non-blocking snackbar so metadata is never lost.
  - Bump `dataVersionProvider` after every create/edit so Home & Stats refresh immediately.
- [x] **Step 4: Run tests and analyzer**
  - Run: `flutter test test/features/entry_form/entry_form_test.dart && flutter analyze`
  - Expected: PASS.
- [x] **Step 5: Commit**
  - `git add lib/features/entry_form/ lib/core/providers/app_providers.dart lib/features/home/home_screen.dart lib/features/detail/detail_screen.dart test/features/entry_form/entry_form_test.dart`
  - `git commit -m "feat: add hybrid TMDB search and manual entry/edit form"`

---

## Milestone 5 — Stats Dashboard & Settings / Tags / About

### Task 9: Stats Repository, Stats Screen, Settings Shell & Tag Manager

**Files:**
- Create: `lib/data/db/repositories/stats_repository.dart`, `lib/features/stats/stats_screen.dart`, `lib/features/settings/manage_tags_screen.dart`, `lib/features/settings/settings_screen.dart`
- Modify: `lib/core/providers/app_providers.dart` (add `statsRepositoryProvider`), `lib/features/shell/main_shell.dart` (wire tabs 1 & 2)
- Test: `test/data/stats_repository_test.dart`, `test/features/stats/stats_screen_test.dart`

**Interfaces:**
- Consumes: `DatabaseHelper`, `tagRepositoryProvider`, `localeOverrideProvider`, `dataVersionProvider`, `fl_chart`, `package_info_plus`.
- Produces:
  - `class TagStat { final String name; final int count; }`
  - `class MonthlyWatchCount { final String yearMonth; final int count; }` (`YYYY-MM`)
  - `class StatsSummary { final int watchedMovies; final int watchedSeries; final int totalWatched; final double? avgUserRating; final int totalFavorites; final int totalWithNotes; final int countWatched; final int countWatching; final int countWantToWatch; final List<TagStat> topTags; final bool topTagsFallbackToAll; final List<MonthlyWatchCount> monthlyCounts; }`
  - `class StatsRepository { Future<StatsSummary> computeStats({int months = 6}); }`
  - `StatsScreen`, `SettingsScreen`, `ManageTagsScreen`.

- [x] **Step 1: Write failing tests in `test/data/stats_repository_test.dart` and `test/features/stats/stats_screen_test.dart`**
  - `stats_scopes_totals_and_monthly_chart_to_watched_only`: seeds `watched`, `watching`, and `want_to_watch` entries; asserts `totalWatched` & `monthlyCounts` exclude non-watched entries, `avgUserRating` averages all rated entries, `totalFavorites`/`totalWithNotes` span all entries.
  - `stats_top_tags_falls_back_to_all_when_zero_watched`: asserts `topTagsFallbackToAll == true` and tags appear.
  - `stats_screen_renders_empty_state_and_chart_with_data`.
- [x] **Step 2: Run tests to verify failure**
  - Run: `flutter test test/data/stats_repository_test.dart test/features/stats/stats_screen_test.dart`
  - Expected: FAIL.
- [x] **Step 3: Implement `StatsRepository`, `StatsScreen`, `ManageTagsScreen`, and `SettingsScreen`**
  - `StatsScreen`: summary cards (Total Watched w/ Film vs Series split, Avg Rating, Favorites, Notes), horizontal status distribution bar, Top 5 Tags list (with subtle note when using fallback), `fl_chart` monthly bar chart (toggle 6 / 12 months).
  - `SettingsScreen`: Backup section slots (Google Drive card & local `.zip` buttons wired in Tasks 10–11), Language selector (`system` / `id` / `en`), `Manage Tags` navigation, About section displaying app version and verbatim `tmdbAttribution`.
  - `ManageTagsScreen`: list, add, rename, and delete any tag (including seeded defaults).
- [x] **Step 4: Run tests and analyzer**
  - Run: `flutter test test/data/stats_repository_test.dart test/features/stats/stats_screen_test.dart && flutter analyze`
  - Expected: PASS.
- [x] **Step 5: Commit**
  - `git add lib/data/db/repositories/stats_repository.dart lib/features/stats/ lib/features/settings/ lib/core/providers/app_providers.dart lib/features/shell/main_shell.dart test/data/stats_repository_test.dart test/features/stats/stats_screen_test.dart`
  - `git commit -m "feat: add Stats dashboard, Manage Tags, and Settings with TMDB attribution"`

---

## Milestone 6 — Unified `.zip` Backup, Atomic Restore & Google Drive Sync

### Task 10: Backup Archive Service (`.zip` Build, Validate, Atomic Restore + Rollback) & Local Backup

**Files:**
- Create: `lib/data/backup/backup_models.dart`, `lib/data/backup/backup_archive_service.dart`, `lib/data/backup/local_backup_controller.dart`
- Test: `test/data/backup_archive_service_test.dart`

**Interfaces:**
- Consumes: `DatabaseHelper`, `PosterStorageService`, `MediaRepository`, `archive`, `share_plus`, `file_picker`.
- Produces:
  - `class BackupManifest { final int schemaVersion; final String appVersion; final int createdAtMs; final int entryCount; }`
  - `class BackupInfo { final String? fileId; final int createdAtMs; final int entryCount; final bool hasPrevBackup; }`
  - `class StagedBackup { final String stagingDir; final BackupManifest manifest; final String dbFilePath; final String postersDirPath; }`
  - `enum RestoreFailureReason { invalidArchive, futureSchema, integrityCheckFailed, ioFailure }`
  - `class RestoreException implements Exception { final RestoreFailureReason reason; final String message; }`
  - `class BackupArchiveService { Future<File> buildBackupZip({required String outputPath, required String appVersion}); Future<StagedBackup> stageAndValidateZip(String zipPath); Future<void> commitStagedRestore(StagedBackup staged); Future<void> cleanupStaging(StagedBackup staged); }`
  - `class LocalBackupController { Future<void> exportAndShare(String appVersion); Future<StagedBackup?> pickAndStageZip(); }`

- [x] **Step 1: Write failing tests in `test/data/backup_archive_service_test.dart`**
  - `buildBackupZip_bundles_manifest_consistent_db_and_only_referenced_posters`: adds orphan file in `posters/`, builds `.zip`, verifies orphan is NOT in archive while referenced poster and `manifest.json` ARE present.
  - `stageAndValidateZip_rejects_corrupted_truncated_zip_without_touching_live_db` (**Review Focus #2**).
  - `stageAndValidateZip_rejects_future_schema_version` (`schema_version: 99` throws `RestoreException(futureSchema)`) (**Review Focus #2**).
  - `stageAndValidateZip_rejects_corrupt_sqlite_integrity` (non-SQLite bytes inside `scenema.db` throws `RestoreException(integrityCheckFailed)`) (**Review Focus #2**).
  - `commitStagedRestore_swaps_db_and_posters_and_rolls_back_on_failure`: verifies successful full restore AND verifies simulated copy failure restores original DB + posters intact (**Review Focus #2**).
- [x] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/data/backup_archive_service_test.dart`
  - Expected: FAIL.
- [x] **Step 3: Implement `backup_models.dart`, `backup_archive_service.dart`, and `local_backup_controller.dart`**
  - Build snapshot via `databaseHelper.createSnapshotTo(...)` (`VACUUM INTO`), prune unreferenced poster files only *after* building or skip them during zipping.
  - Validate archive safely (guard zip-slip paths using `path.basename`/normalized prefix), parse `manifest.json`, verify `schemaVersion <= DatabaseHelper.schemaVersion`, open staged DB read-only and run `PRAGMA integrity_check`.
  - Commit algorithm per Spec Section 6: close DB → move old `scenema.db` & `posters/` to `<tempDir>/rollback_backup/` → move staged files to `<appDocDir>/` → reopen DB → on any error restore from rollback dir & reopen DB → always clean temp dirs on finish.
- [x] **Step 4: Run tests and analyzer**
  - Run: `flutter test test/data/backup_archive_service_test.dart && flutter analyze`
  - Expected: PASS.
- [x] **Step 5: Commit**
  - `git add lib/data/backup/backup_models.dart lib/data/backup/backup_archive_service.dart lib/data/backup/local_backup_controller.dart test/data/backup_archive_service_test.dart`
  - `git commit -m "feat: add unified zip backup builder and atomic restore with rollback"`

---

### Task 11: Google Drive Backup Service, Conflict Coordinator & Settings/Welcome Wiring

**Files:**
- Create: `lib/data/backup/cloud_backup_client.dart`, `lib/data/backup/google_drive_backup_service.dart`, `lib/data/backup/backup_coordinator.dart`, `lib/features/settings/widgets/drive_conflict_dialog.dart`
- Modify: `lib/core/providers/app_providers.dart`, `lib/features/onboarding/welcome_screen.dart`, `lib/features/shell/main_shell.dart`, `lib/features/home/home_screen.dart`, `lib/features/settings/settings_screen.dart`, `lib/features/detail/detail_screen.dart`, `lib/features/entry_form/entry_form_screen.dart`, `lib/features/settings/manage_tags_screen.dart`
- Test: `test/data/backup_coordinator_test.dart`

**Interfaces:**
- Consumes: `BackupArchiveService`, `LocalBackupController`, `MediaRepository`, `SharedPreferences`, `connectivity_plus`, `google_sign_in`, `googleapis` (`drive.appdata`), `dataVersionProvider`.
- Produces:
  - `class AuthExpiredException implements Exception {}`
  - `abstract class CloudBackupClient { Future<String?> signInInteractive(); Future<String?> signInSilently(); Future<void> signOut(); Future<BackupInfo?> getLatestBackupInfo(); Future<void> uploadBackupWithRotation(File zipFile, {required int entryCount, required int createdAtMs}); Future<File> downloadBackup(String fileId, String destinationPath); }`
  - `enum DriveConnectOutcome { connectedAndUploaded, remoteAvailableForEmptyLocal, conflictNeedsChoice, cancelled, authFailed }`
  - `class DriveBackupState { final String? accountEmail; final bool needsReconnect; final bool autoBackupEnabled; final bool wifiOnly; final bool pendingBackup; final bool isBusy; final BackupInfo? lastRemoteBackup; final String? lastError; }`
  - `class BackupCoordinator extends StateNotifier<DriveBackupState>` with methods: `init()`, `connectAccount()`, `resolveConflictUseDrive()`, `resolveConflictUseLocal()`, `disconnect()`, `backupNow()`, `restoreFromDrive()`, `restoreFromLocalZip()`, `notifyDataChanged()`, `onAppPaused()`, `setAutoBackup(bool)`, `setWifiOnly(bool)`.
  - `DriveConflictDialog.show(BuildContext context, {required int localCount, required BackupInfo remoteInfo})`

- [x] **Step 1: Write failing unit tests in `test/data/backup_coordinator_test.dart`** (using fake `CloudBackupClient`, fake connectivity, fake clock)
  - `connect_with_empty_local_and_existing_remote_offers_restore_without_uploading`: returns `remoteAvailableForEmptyLocal`, zero uploads (**Review Focus #1**).
  - `connect_with_nonempty_local_and_existing_remote_returns_conflict_and_never_overwrites`: returns `conflictNeedsChoice`, zero uploads; calling `resolveConflictUseLocal()` triggers `uploadBackupWithRotation` (**Review Focus #1**).
  - `auto_backup_respects_wifi_only_30s_debounce_and_5m_throttle`: skips upload on mobile data when `wifiOnly == true`, collapses rapid edits within 30s into 1 upload, defers second upload within 5m and marks `pendingBackup == true`.
  - `auth_expired_sets_needsReconnect_and_pendingBackup_without_throwing`: `uploadBackupWithRotation` throws `AuthExpiredException` → `state.needsReconnect == true`, `state.pendingBackup == true`, offline app remains usable (**Review Focus #3**).
  - `post_local_import_does_not_auto_overwrite_drive_silently`.
- [x] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/data/backup_coordinator_test.dart`
  - Expected: FAIL.
- [x] **Step 3: Implement `CloudBackupClient`, `GoogleDriveBackupService`, `BackupCoordinator`, `DriveConflictDialog`**
  - In `GoogleDriveBackupService`: request scope `https://www.googleapis.com/auth/drive.appdata`; on `uploadBackupWithRotation`, rename/replace existing `scenema_backup_latest.zip` → `scenema_backup_prev.zip` (deleting any older `prev` only after confirming the new upload succeeds), store `entry_count` and `created_at_ms` in `appProperties`.
  - Persist `autoBackupEnabled` (default `true`), `wifiOnly` (default `true`), and `pendingBackup` in `SharedPreferences`.
  - Wire `BackupCoordinator` into `WelcomeScreen` (1-tap Restore offer on empty local DB), `SettingsScreen` (full Drive card, reconnect banner when `needsReconnect == true`, local Export/Import `.zip` + post-import prompt to upload or pause auto-backup), and call `notifyDataChanged()` after mutations in Detail/EntryForm/Home/ManageTags.
  - Hook `AppLifecycleState.paused` via `WidgetsBindingObserver` in `MainShell` to call `onAppPaused()`.
- [x] **Step 4: Run full test suite, analyzer, and Android debug build check**
  - Run: `flutter test && flutter analyze && flutter build apk --debug`
  - Expected: All unit/widget tests PASS, analyzer clean, debug APK builds cleanly.
- [x] **Step 5: Commit**
  - `git add lib/ test/`
  - `git commit -m "feat: add Google Drive appDataFolder sync, conflict rules, and full backup UI"`

---

## Final Manual Verification Checklist (After Milestone 6)

- [ ] Safin follows `docs/setup-keys-guide.md` to add `TMDB_API_KEY` into local `secrets.json` and configures Google Cloud Console (`drive.appdata`, SHA-1 debug + release, Test Users emails).
- [ ] Build release APK: `flutter build apk --release --dart-define-from-file=secrets.json`.
- [ ] On Android phone: test offline install → manual add → note formatting → close/reopen → Stats → Export `.zip` → Import `.zip`.
- [ ] Connect Google Drive → verify `Backup Sekarang` → clear app data (simulate HP reset) → reopen → connect Google Drive → 1-tap Restore → verify entries, ratings, notes, and posters return intact.
- [ ] Verify conflict dialog by skipping Drive on fresh install, adding 1 local entry, then connecting Drive that already has backup.

---

## Milestone 7 — Testing, Profiling & Optimasi Performa

**Goal:** Mengoptimalkan kecepatan UI/scroll, menghilangkan freeze saat proses gambar/ZIP, mempercepat cold start & efisiensi query SQLite, menurunkan konsumsi RAM bitmap, dan memangkas ukuran APK release (`arm64-v8a` + R8) dengan **zero breaking change** terhadap tampilan, fitur, schema DB v1, maupun format backup `.zip` / Drive.

- [x] **Step 1:** Buat `lib/core/config/app_image_cache.dart` dengan konstanta lebar decode kanonis (`posterCardWidth`, `detailBackdropBlurWidth`, `tmdbSearchThumbWidth`, `formPickedPreviewWidth`), batas `imageCache` (64 MB / 120 entri), dan helper eviction bucket.
- [x] **Step 2:** Offload decode/resize/encode JPEG (`PosterStorageService`) dan build/extract `.zip` (`BackupArchiveService`) ke `Isolate.run(...)`, gunakan `ZipFileEncoder.store` untuk JPEG di dalam `.zip`, tambahkan in-memory file existence cache (`warmFileCache`, `resolveExistingFileSync`, `invalidateFileCache`), hilangkan re-decode ZIP di `BackupCoordinator`, serta paralelkan unduhan poster+backdrop & batasi resolusi `ImagePicker` di `EntryFormScreen`.
- [x] **Step 3:** Terapkan batas `imageCache` global + `warmFileCache()` di `main.dart` (dan invalidasi pasca restore di `app_providers.dart`), ganti `existsSync()` di `build()` menjadi `resolveExistingFileSync()`, tambahkan `cacheWidth`, `gaplessPlayback`, `filterQuality: FilterQuality.low`, `RepaintBoundary`, `ValueKey`, `addAutomaticKeepAlives: false`, dan `scrollCacheExtent: ScrollCacheExtent.pixels(300)`.
- [x] **Step 4:** Aktifkan `PRAGMA journal_mode = WAL` + `PRAGMA synchronous = NORMAL` di `DatabaseHelper`, tambahkan `queryHomeSummaries` (tanpa blob/tags) & batch `findExistingIdsByTmdbKeys` di `MediaRepository`, wire ke `home_providers.dart`/`HomeScreen`/`TmdbSearchScreen`, serta terapkan lazy tab mounting di `MainShell` dan `isActive` gate di `StatsScreen`.
- [x] **Step 5:** Aktifkan R8 `isMinifyEnabled = true`, `isShrinkResources = true`, dan `android/app/proguard-rules.pro` aman untuk Flutter, Google Sign-In, Play Services, dan seluruh plugin Android.
- [x] **Step 6:** Tambahkan stress/benchmark test lokal terisolasi (`test/performance/performance_benchmark_test.dart`) dengan 250 entri & 40 poster JPEG (tanpa menyentuh data HP).
- [x] **Step 7:** Jalankan `flutter test`, `flutter analyze`, build `flutter build apk --release --split-per-abi --dart-define-from-file=secrets.json`, dan live profiling (`am start -W`, `dumpsys meminfo`, `dumpsys gfxinfo`, `logcat`) di **TECNO LG8n** (`09400372AK000511`).

---

## Milestone 8 — Revisi Client 1: My Notes Read-Only di Detail & Editor di Form Tambah/Edit

**Skills:** `writing-plans`, `test-driven-development`, `anti-slop`, `ponytail`, `verification-before-completion`

- [x] **Step 1:** Buat shared helper `lib/core/utils/notes_document_helper.dart` (`buildQuillDocument` dengan fallback aman untuk JSON delta korup & `serializeQuillDocument` yang mengembalikan `null` bila kosong/whitespace).
- [x] **Step 2:** Tambahkan l10n `notesEmpty` (`"No notes yet"` / `"Belum ada catatan"`) dan `statusUpcoming` (`"Upcoming"` / `"Segera Tayang"`), lalu jalankan `flutter gen-l10n`.
- [x] **Step 3:** Refaktor `lib/features/detail/widgets/my_notes_card.dart` menjadi murni *read-only* (tanpa toolbar, tanpa kotak edit, tanpa tombol *Save Notes*), tetap tampil saat kosong dengan tombol ikon **Edit** (`notes_edit_button`) di header, serta sinkronkan dokumen di `didUpdateWidget` dan `Flexible` pada judul agar bebas overflow di `360dp` + `2.0x` text scale.
- [x] **Step 4:** Buat `lib/features/entry_form/widgets/notes_editor_field.dart` (5 tombol dasar Quill) dan integrasikan ke `lib/features/entry_form/entry_form_screen.dart` untuk mode Tambah & Edit; simpan/bersihkan `notes_*` atomik saat tombol *Save* ditekan sembari tetap menjaga timestamp & concurrent edit bila catatan tidak disentuh.
- [x] **Step 5:** Perbarui `detail_and_notes_test.dart` dan `entry_form_test.dart` (33/33 PASS), jalankan `flutter analyze` (0 issue), lalu commit (`6e36b9d`).

---

## Milestone 9 — Revisi Client 2: Filter Upcoming, TMDB Auto-Detect, Badge Status Poster & Stats

**Skills:** `writing-plans`, `test-driven-development`, `anti-slop`, `ponytail`, `verification-before-completion`

- [x] **Step 1:** Tambah `WatchStatus.upcoming('upcoming')` pada `lib/data/db/models/media_entry.dart` (DB schema tetap `v1`, backup `.zip` & Drive tetap kompatibel).
- [x] **Step 2:** Tambah `releaseDate` (`YYYY-MM-DD`) dan `isUpcomingRelease({DateTime? now})` pada `TmdbDetails` + parsing di `TmdbService.fetchDetails`.
- [x] **Step 3:** Tambah konstanta warna status terpadu di `AppColors` (`statusWatched`, `statusWatching`, `statusWantToWatch`, `statusUpcoming`) dan integrasikan `countUpcoming` ke `StatsRepository` (`totalEntries` menyertakan `countUpcoming`) serta bar/legend `StatsScreen`.
- [x] **Step 4:** Tambah `toggleUpcoming()` di `EntryFilterNotifier`, pill cepat `home_upcoming_filter` (*Segera Tayang / Upcoming*) di sebelah *Favorit* yang sinkron 2 arah dengan dropdown Status, opsi `WatchStatus.upcoming` di `DetailScreen` & `EntryFormScreen` (auto-pilih bila `prefillTmdb` rilis masa depan), serta badge 4 status tontonan pada seluruh `PosterCard` (`poster_status_badge_<id>`).
- [x] **Step 5:** Tambah/perbarui test di `database_and_repositories_test.dart`, `tmdb_service_test.dart`, `stats_repository_test.dart`, `stats_screen_test.dart`, `home_screen_test.dart`, `entry_form_test.dart`, dan `detail_and_notes_test.dart`; jalankan `flutter analyze` (0 issue) dan full `flutter test` (148/148 PASS), lalu commit.

---

## Milestone 10 — Dynamic Theme Engine (Light/Dark/System + Color Picker), Lumi Assets & Rename `My Notes` → `Review`

**Skills:** `anti-slop` (during), `ponytail`, `test-driven-development`, `verification-before-completion`

- [x] **Step 1:** Catat Milestone 10 & Milestone 11 di `PLAN.md`.
- [x] **Step 2:** Ekstrak aset maskot Lumi (`1.0x`, `2.0x`, `3.0x` tanpa folder `hd/` agar APK tetap ramping) ke `assets/images/mascots/`, salin `android_res/mipmap-*/ic_launcher.png` ke `android/app/src/main/res/`, dan daftarkan di `pubspec.yaml`.
- [x] **Step 3:** Bangun dynamic theme engine (`lib/core/theme/scenema_theme_config.dart` + refaktor `lib/core/theme/app_theme.dart`) dengan `ScenemaColors` (`ThemeExtension`), 8 preset warna kurasi (default Lumi Lavender `#5B4FE0`), serta auto-kontras WCAG AA+ untuk Light & Dark mode.
- [x] **Step 4:** Tambahkan `themeModeProvider` (`system` / `light` / `dark`) dan `themeSeedColorProvider` (persisten di `SharedPreferences`), lalu wire ke `MaterialApp` di `lib/main.dart`.
- [x] **Step 5:** Perbarui l10n (`app_en.arb` & `app_id.arb`) untuk mengganti `My Notes` / `Catatan` → `Review` serta menambahkan key `navTags` dan `settingsAppearance*`, lalu jalankan `flutter gen-l10n`.
- [x] **Step 6:** Buat `ColorPickerSheet` (`lib/features/settings/widgets/color_picker_sheet.dart`) dan `AppearanceSection` (`lib/features/settings/widgets/appearance_section.dart`), lalu pasang di `SettingsScreen`.
- [x] **Step 7:** Migrasi seluruh referensi `AppColors.*` di 14 file fitur ke `context.scenemaColors` agar seluruh layar merespons perubahan tema & mode secara langsung.
- [x] **Step 8:** Perbarui & tambahkan unit/widget test (rasio kontras WCAG AA+ pada seluruh preset & warna ekstrem, persistensi tema, `AppearanceSection` & `ColorPickerSheet`, serta wording `Review`).
- [x] **Step 9:** Jalankan `flutter gen-l10n`, `flutter analyze` (0 issue), `flutter test` (100% PASS), centang Milestone 10 di `PLAN.md`, lalu commit.

---

## Milestone 11 — Redesign UI HCI Soft Lavender + Lumi & Anti-Slop Status Badges (Seluruh Layar)

**Skills:** `anti-slop` (during), `ponytail`, `test-driven-development`, `verification-before-completion`

- [x] **Step 1:** Redesign `MainShell` menjadi 4 tab (`Home`, `Stats`, `Tags`, `Settings`) dengan tombol `+` diamond di tengah (tap target >= 48×48dp); dukung mode embedded tab pada `ManageTagsScreen`.
- [x] **Step 2:** Redesign `HomeScreen` (header avatar Lumi + `SCENEMA.` + filter/sort icon button, filter container lembut dengan `Upcoming`, empty state memakai `lumi_clapperboard`) dan `PosterCard` anti-slop (micro icon-only status badge 24dp kiri atas, rating pill kuning kanan atas, favorit micro-heart di metadata bawah, menu aksi via long-press).
- [x] **Step 3:** Redesign `WelcomeScreen`, `DetailScreen` (subtle ambient top wash + kartu `Review` read-only + tombol Edit), `StatsScreen` (`6M/12M`, bar chart track lembut, Donut chart 4 status termasuk `Upcoming` + Top 5 Genres), `TmdbSearchScreen`, dan `SettingsScreen` (kartu Drive + maskot Lumi).
- [x] **Step 4:** Perbarui & tambah widget test seluruh layar, jalankan `flutter analyze` & `flutter test`, cek `flutter build apk --debug`, lalu commit.


