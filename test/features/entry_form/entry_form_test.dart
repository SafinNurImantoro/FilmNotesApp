import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:scenema/core/providers/app_providers.dart';
import 'package:scenema/core/theme/app_theme.dart';
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/db/models/media_entry.dart';
import 'package:scenema/data/db/repositories/media_repository.dart';
import 'package:scenema/data/db/repositories/tag_repository.dart';
import 'package:scenema/data/storage/poster_storage_service.dart';
import 'package:scenema/data/tmdb/tmdb_models.dart';
import 'package:scenema/data/tmdb/tmdb_service.dart';
import 'package:scenema/features/detail/detail_screen.dart';
import 'package:scenema/features/entry_form/entry_form_screen.dart';
import 'package:scenema/features/entry_form/tmdb_search_screen.dart';
import 'package:scenema/features/entry_form/widgets/notes_editor_field.dart';
import 'package:scenema/features/home/home_screen.dart';
import 'package:scenema/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Uint8List _createValidPngBytes({int width = 40, int height = 60}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(108, 92, 231));
  return Uint8List.fromList(img.encodePng(image));
}

class _FakeTmdbService extends TmdbService {
  _FakeTmdbService({
    this.configured = true,
    this.searchHandler,
    this.downloadHandler,
  }) : super(apiKey: configured ? 'fake-key' : '');

  final bool configured;
  final Future<List<TmdbSearchItem>> Function(String query, String localeCode)?
      searchHandler;
  final Future<Uint8List?> Function(String url)? downloadHandler;

  final List<String> searchQueries = <String>[];
  final List<String> downloadedUrls = <String>[];

  @override
  bool get isConfigured => configured;

  @override
  Future<List<TmdbSearchItem>> searchMulti(
    String query, {
    required String localeCode,
  }) async {
    searchQueries.add(query);
    if (searchHandler != null) {
      return searchHandler!(query, localeCode);
    }
    return const <TmdbSearchItem>[];
  }

  @override
  Future<TmdbDetails> fetchDetails(
    int tmdbId,
    MediaType type, {
    required String localeCode,
  }) async {
    return TmdbDetails(
      tmdbId: tmdbId,
      mediaType: type,
      title: 'Fetched Title',
      releaseYear: 2024,
      runtimeMinutes: 120,
      synopsis: 'Fetched synopsis',
      tmdbRating: 8.1,
      canonicalTags: const <String>['Sci-Fi'],
    );
  }

  @override
  Future<Uint8List?> downloadImage(String url) async {
    downloadedUrls.add(url);
    if (downloadHandler != null) {
      return downloadHandler!(url);
    }
    return null;
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory tempDir;
  late DatabaseHelper dbHelper;
  late MediaRepository mediaRepo;
  late TagRepository tagRepo;
  late PosterStorageService posterStorage;
  late SharedPreferences prefs;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('scenema_entry_form_test_');
    dbHelper = DatabaseHelper(
      dbPath: p.join(tempDir.path, 'scenema.db'),
      databaseFactory: databaseFactoryFfi,
    );
    mediaRepo = MediaRepository(dbHelper);
    tagRepo = TagRepository(dbHelper);
    posterStorage = PosterStorageService(
      postersDirPath: p.join(tempDir.path, 'posters'),
    );
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
  });

  tearDown(() async {
    await dbHelper.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> waitForAsync(WidgetTester tester, {int maxTicks = 25}) async {
    for (var i = 0; i < maxTicks; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  List<Override> baseOverrides({
    required TmdbService tmdbService,
    Future<bool> Function()? connectivityChecker,
  }) {
    return <Override>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      databaseHelperProvider.overrideWithValue(dbHelper),
      posterStorageServiceProvider.overrideWithValue(posterStorage),
      tmdbServiceProvider.overrideWithValue(tmdbService),
      connectivityCheckerProvider.overrideWithValue(
        connectivityChecker ?? () async => true,
      ),
    ];
  }

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    required Widget home,
    required TmdbService tmdbService,
    Future<bool> Function()? connectivityChecker,
    Locale locale = const Locale('id'),
    Size viewportSize = const Size(400, 900),
    TextScaler? textScaler,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = viewportSize;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final container = ProviderContainer(
      overrides: baseOverrides(
        tmdbService: tmdbService,
        connectivityChecker: connectivityChecker,
      ),
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        key: ObjectKey(container),
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark(),
          locale: locale,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            ...AppLocalizations.localizationsDelegates,
            FlutterQuillLocalizations.delegate,
          ],
          supportedLocales: const <Locale>[Locale('en'), Locale('id')],
          builder: textScaler == null
              ? null
              : (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: textScaler),
                  child: child!,
                ),
          home: home,
        ),
      ),
    );
    await waitForAsync(tester, maxTicks: 10);
    return container;
  }

  testWidgets('manual_form_saves_with_title_only_and_rejects_empty_title', (
    tester,
  ) async {
    final tmdb = _FakeTmdbService();
    MediaEntry? returnedEntry;

    final container = await pumpApp(
      tester,
      tmdbService: tmdb,
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            key: const Key('open_form'),
            onPressed: () async {
              returnedEntry = await Navigator.of(context).push<MediaEntry>(
                MaterialPageRoute<MediaEntry>(
                  builder: (_) => const EntryFormScreen(),
                ),
              );
            },
            child: const Text('Open Form'),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open_form')));
    await waitForAsync(tester, maxTicks: 8);

    // Submitting blank title fails validation and does not persist.
    await tester.tap(find.byKey(const Key('entry_save_button')));
    await tester.pumpAndSettle();

    expect(find.text('Judul wajib diisi'), findsOneWidget);
    expect(await tester.runAsync(() => mediaRepo.countEntries()), 0);
    expect(container.read(dataVersionProvider), 0);

    // Whitespace-only title is also rejected.
    await tester.enterText(find.byKey(const Key('entry_title_field')), '   ');
    await tester.tap(find.byKey(const Key('entry_save_button')));
    await tester.pumpAndSettle();

    expect(find.text('Judul wajib diisi'), findsOneWidget);
    expect(await tester.runAsync(() => mediaRepo.countEntries()), 0);

    // Providing only Title succeeds and pops the saved entry.
    await tester.enterText(
      find.byKey(const Key('entry_title_field')),
      'Past Lives',
    );
    await tester.tap(find.byKey(const Key('entry_save_button')));
    await waitForAsync(tester, maxTicks: 15);

    expect(returnedEntry, isNotNull);
    expect(returnedEntry!.title, 'Past Lives');
    expect(returnedEntry!.mediaType, MediaType.movie);
    expect(returnedEntry!.watchStatus, WatchStatus.watched);
    expect(returnedEntry!.posterPath, isNull);
    expect(container.read(dataVersionProvider), 1);

    final fetched = await tester.runAsync(
      () => mediaRepo.getById(returnedEntry!.id),
    );
    expect(fetched?.title, 'Past Lives');
  });

  testWidgets(
    'prefill_from_tmdb_saves_entry_even_when_image_download_fails',
    (tester) async {
      final tmdb = _FakeTmdbService(
        downloadHandler: (_) async => null,
      );
      MediaEntry? returnedEntry;

      const prefill = TmdbDetails(
        tmdbId: 438631,
        mediaType: MediaType.movie,
        title: 'Dune',
        originalTitle: 'Dune',
        releaseYear: 2021,
        runtimeMinutes: 155,
        synopsis: 'A noble family becomes embroiled in a war for control.',
        tmdbRating: 7.8,
        posterUrl: 'https://image.tmdb.org/t/p/w500/dune.jpg',
        backdropUrl: 'https://image.tmdb.org/t/p/w780/dune_bg.jpg',
        canonicalTags: <String>['Sci-Fi', 'CustomTmdbGenre'],
      );

      final container = await pumpApp(
        tester,
        tmdbService: tmdb,
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              key: const Key('open_prefill'),
              onPressed: () async {
                returnedEntry = await Navigator.of(context).push<MediaEntry>(
                  MaterialPageRoute<MediaEntry>(
                    builder: (_) => const EntryFormScreen(prefillTmdb: prefill),
                  ),
                );
              },
              child: const Text('Open Prefill'),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_prefill')));
      await waitForAsync(tester, maxTicks: 10);

      expect(find.text('Dune'), findsWidgets);
      expect(find.text('CustomTmdbGenre'), findsOneWidget);

      await tester.tap(find.byKey(const Key('entry_save_button')));
      await waitForAsync(tester, maxTicks: 20);

      expect(tmdb.downloadedUrls, <String>[
        'https://image.tmdb.org/t/p/w500/dune.jpg',
        'https://image.tmdb.org/t/p/w780/dune_bg.jpg',
      ]);

      expect(returnedEntry, isNotNull);
      expect(returnedEntry!.tmdbId, 438631);
      expect(returnedEntry!.title, 'Dune');
      expect(returnedEntry!.releaseYear, 2021);
      expect(returnedEntry!.runtimeMinutes, 155);
      expect(returnedEntry!.tmdbRating, 7.8);
      expect(returnedEntry!.posterPath, isNull);
      expect(returnedEntry!.backdropPath, isNull);
      expect(
        returnedEntry!.tags.map((t) => t.name).toSet(),
        containsAll(<String>['Sci-Fi', 'CustomTmdbGenre']),
      );
      expect(container.read(dataVersionProvider), 1);

      // Non-blocking snackbar informs user about failed image download.
      expect(
        find.text('Tontonan tersimpan, namun poster/backdrop gagal diunduh.'),
        findsOneWidget,
      );

      final allTags = await tester.runAsync(() => tagRepo.getAllTags());
      expect(
        allTags!.map((t) => t.name),
        contains('CustomTmdbGenre'),
      );
    },
  );

  testWidgets(
    'tmdb_search_shows_duplicate_badge_for_existing_tmdb_id_and_offers_manual_button',
    (tester) async {
      final existing = await tester.runAsync(
        () => mediaRepo.upsertEntry(
          const MediaEntry(
            id: 'dup-1',
            tmdbId: 603,
            mediaType: MediaType.movie,
            title: 'The Matrix',
            releaseYear: 1999,
            createdAt: 1700000000000,
            updatedAt: 1700000000000,
          ),
        ),
      );
      expect(existing, isNotNull);

      final tmdb = _FakeTmdbService(
        searchHandler: (query, localeCode) async {
          return const <TmdbSearchItem>[
            TmdbSearchItem(
              tmdbId: 603,
              mediaType: MediaType.movie,
              title: 'The Matrix',
              releaseYear: 1999,
              posterUrl: 'https://image.tmdb.org/t/p/w500/matrix.jpg',
              tmdbRating: 8.2,
            ),
            TmdbSearchItem(
              tmdbId: 604,
              mediaType: MediaType.movie,
              title: 'The Matrix Reloaded',
              releaseYear: 2003,
              posterUrl: 'https://image.tmdb.org/t/p/w500/reloaded.jpg',
              tmdbRating: 7.0,
            ),
          ];
        },
      );

      await pumpApp(
        tester,
        tmdbService: tmdb,
        home: const TmdbSearchScreen(),
      );

      // Always-visible manual add button is present immediately.
      final manualButton = find.byKey(const Key('tmdb_add_manual_button'));
      expect(manualButton, findsOneWidget);
      expect(find.text('Tambah Manual'), findsWidgets);

      // Debounce check: no search before 400ms.
      await tester.enterText(
        find.byKey(const Key('tmdb_search_field')),
        'Matrix',
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(tmdb.searchQueries, isEmpty);

      // Triggers after 400ms total.
      await tester.pump(const Duration(milliseconds: 200));
      await waitForAsync(tester, maxTicks: 15);

      expect(tmdb.searchQueries, <String>['Matrix']);
      expect(find.text('The Matrix'), findsOneWidget);
      expect(find.text('The Matrix Reloaded'), findsOneWidget);

      // Duplicate badge appears only on the existing entry.
      expect(
        find.byKey(const Key('tmdb_duplicate_badge_movie_603')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('tmdb_duplicate_badge_movie_604')),
        findsNothing,
      );
      expect(find.text('Sudah ada di koleksi'), findsOneWidget);

      // Tapping duplicate jumps directly to DetailScreen.
      await tester.tap(find.byKey(const Key('tmdb_result_movie_603')));
      await waitForAsync(tester, maxTicks: 12);

      expect(find.byType(DetailScreen), findsOneWidget);
      expect(find.byKey(const Key('detail_hero_title')), findsOneWidget);

      // Return and tap manual add -> opens EntryFormScreen.
      await tester.tap(find.byKey(const Key('detail_back_button')));
      await waitForAsync(tester, maxTicks: 8);

      await tester.tap(manualButton);
      await waitForAsync(tester, maxTicks: 8);

      expect(find.byType(EntryFormScreen), findsOneWidget);
    },
  );

  testWidgets(
    'tmdb_search_shows_offline_and_unconfigured_banners_with_manual_fallback',
    (tester) async {
      // Unconfigured API key banner.
      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(configured: false),
        home: const TmdbSearchScreen(),
      );
      expect(find.byKey(const Key('tmdb_unconfigured_banner')), findsOneWidget);
      expect(
        find.text(
          'API key TMDB belum diatur. Kamu tetap bisa menambah tontonan secara manual.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('tmdb_add_manual_button')), findsOneWidget);

      // Offline banner.
      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(configured: true),
        connectivityChecker: () async => false,
        home: const TmdbSearchScreen(),
      );
      expect(find.byKey(const Key('tmdb_offline_banner')), findsOneWidget);
      expect(
        find.text(
          'Kamu sedang offline. Kamu tetap bisa menambah tontonan secara manual.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('tmdb_add_manual_button')), findsOneWidget);
    },
  );

  testWidgets('edit_mode_preserves_notes_favorite_and_updates_fields', (
    tester,
  ) async {
    final existing = await tester.runAsync(
      () => mediaRepo.upsertEntry(
        const MediaEntry(
          id: 'edit-1',
          tmdbId: 999,
          mediaType: MediaType.movie,
          title: 'Old Title',
          originalTitle: 'Original Title',
          releaseYear: 2020,
          runtimeMinutes: 100,
          synopsis: 'Old synopsis',
          tmdbRating: 7.5,
          userRating: 8.0,
          watchStatus: WatchStatus.watching,
          isFavorite: true,
          notesDeltaJson: '[{"insert":"Keep my note\\n"}]',
          notesPlainText: 'Keep my note',
          notesUpdatedAt: 1700000001000,
          createdAt: 1700000000000,
          updatedAt: 1700000001000,
        ),
      ),
    );

    MediaEntry? updated;
    final container = await pumpApp(
      tester,
      tmdbService: _FakeTmdbService(),
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            key: const Key('open_edit'),
            onPressed: () async {
              updated = await Navigator.of(context).push<MediaEntry>(
                MaterialPageRoute<MediaEntry>(
                  builder: (_) => EntryFormScreen(existingEntry: existing),
                ),
              );
            },
            child: const Text('Edit'),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open_edit')));
    await waitForAsync(tester, maxTicks: 10);

    await tester.enterText(
      find.byKey(const Key('entry_title_field')),
      'Updated Title',
    );
    await tester.enterText(find.byKey(const Key('entry_year_field')), '2022');
    await tester.enterText(
      find.byKey(const Key('entry_runtime_field')),
      '135',
    );
    await tester.enterText(
      find.byKey(const Key('entry_synopsis_field')),
      'Updated synopsis',
    );

    await tester.tap(find.byKey(const Key('entry_save_button')));
    await waitForAsync(tester, maxTicks: 15);

    expect(updated, isNotNull);
    expect(updated!.id, 'edit-1');
    expect(updated!.title, 'Updated Title');
    expect(updated!.releaseYear, 2022);
    expect(updated!.runtimeMinutes, 135);
    expect(updated!.synopsis, 'Updated synopsis');
    // Preserved fields
    expect(updated!.tmdbId, 999);
    expect(updated!.originalTitle, 'Original Title');
    expect(updated!.tmdbRating, 7.5);
    expect(updated!.isFavorite, isTrue);
    expect(updated!.notesDeltaJson, '[{"insert":"Keep my note\\n"}]');
    expect(updated!.notesPlainText, 'Keep my note');
    expect(updated!.notesUpdatedAt, 1700000001000);
    expect(updated!.createdAt, 1700000000000);
    expect(container.read(dataVersionProvider), 1);
  });

  testWidgets('inline_tag_creation_adds_and_selects_tag_and_saves_on_submit', (
    tester,
  ) async {
    MediaEntry? saved;
    await pumpApp(
      tester,
      tmdbService: _FakeTmdbService(),
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            key: const Key('open_form'),
            onPressed: () async {
              saved = await Navigator.of(context).push<MediaEntry>(
                MaterialPageRoute<MediaEntry>(
                  builder: (_) => const EntryFormScreen(),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open_form')));
    await waitForAsync(tester, maxTicks: 10);

    await tester.enterText(
      find.byKey(const Key('entry_title_field')),
      'Blade Runner',
    );
    final newTagField = find.byKey(const Key('entry_new_tag_field'));
    final addTagButton = find.byKey(const Key('entry_add_tag_button'));
    await tester.ensureVisible(newTagField);
    await tester.pumpAndSettle();
    await tester.enterText(newTagField, 'Cyberpunk');
    await tester.ensureVisible(addTagButton);
    await tester.pumpAndSettle();
    await tester.tap(addTagButton);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilterChip, 'Cyberpunk'), findsOneWidget);
    final chip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'Cyberpunk'),
    );
    expect(chip.selected, isTrue);

    await tester.tap(find.byKey(const Key('entry_save_button')));
    await waitForAsync(tester, maxTicks: 15);

    expect(saved, isNotNull);
    expect(saved!.tags.map((t) => t.name), contains('Cyberpunk'));

    final dbTags = await tester.runAsync(() => tagRepo.getAllTags());
    expect(dbTags!.map((t) => t.name), contains('Cyberpunk'));
  });

  testWidgets('gallery_poster_picker_saves_and_removes_poster', (
    tester,
  ) async {
    final pngBytes = _createValidPngBytes();
    MediaEntry? saved;

    await pumpApp(
      tester,
      tmdbService: _FakeTmdbService(),
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            key: const Key('open_form'),
            onPressed: () async {
              saved = await Navigator.of(context).push<MediaEntry>(
                MaterialPageRoute<MediaEntry>(
                  builder: (_) => EntryFormScreen(
                    pickPosterBytes: () async => pngBytes,
                  ),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open_form')));
    await waitForAsync(tester, maxTicks: 10);

    await tester.enterText(
      find.byKey(const Key('entry_title_field')),
      'Arrival',
    );
    await tester.tap(find.byKey(const Key('entry_pick_poster_button')));
    await waitForAsync(tester, maxTicks: 8);

    await tester.tap(find.byKey(const Key('entry_save_button')));
    await waitForAsync(tester, maxTicks: 20);

    expect(saved, isNotNull);
    expect(saved!.posterPath, isNotNull);
    final posterFile = posterStorage.resolveFile(saved!.posterPath);
    expect(posterFile, isNotNull);
    expect(posterFile!.existsSync(), isTrue);

    // Reopen in edit mode and remove poster.
    await pumpApp(
      tester,
      tmdbService: _FakeTmdbService(),
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            key: const Key('open_edit'),
            onPressed: () async {
              saved = await Navigator.of(context).push<MediaEntry>(
                MaterialPageRoute<MediaEntry>(
                  builder: (_) => EntryFormScreen(existingEntry: saved),
                ),
              );
            },
            child: const Text('Edit'),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open_edit')));
    await waitForAsync(tester, maxTicks: 10);

    await tester.tap(find.byKey(const Key('entry_remove_poster_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('entry_save_button')));
    await waitForAsync(tester, maxTicks: 15);

    expect(saved, isNotNull);
    expect(saved!.posterPath, isNull);
    expect(posterFile.existsSync(), isFalse);
  });

  testWidgets('home_add_opens_tmdb_search_and_detail_edit_opens_entry_form', (
    tester,
  ) async {
    await tester.runAsync(
      () => mediaRepo.upsertEntry(
        const MediaEntry(
          id: 'nav-1',
          mediaType: MediaType.movie,
          title: 'Interstellar',
          releaseYear: 2014,
          createdAt: 1700000000000,
          updatedAt: 1700000000000,
        ),
      ),
    );

    await pumpApp(
      tester,
      tmdbService: _FakeTmdbService(),
      home: const HomeScreen(),
    );

    // Home trailing add card opens TmdbSearchScreen.
    await tester.tap(find.byKey(const Key('home_add_card')));
    await waitForAsync(tester, maxTicks: 8);
    expect(find.byType(TmdbSearchScreen), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await waitForAsync(tester, maxTicks: 8);

    // Tapping entry opens DetailScreen, then Edit opens EntryFormScreen.
    await tester.tap(find.text('Interstellar'));
    await waitForAsync(tester, maxTicks: 10);
    expect(find.byType(DetailScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('detail_more_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await waitForAsync(tester, maxTicks: 8);

    expect(find.byType(EntryFormScreen), findsOneWidget);
  });

  testWidgets('no_overflow_at_360dp_and_2x_text_scale', (tester) async {
    final tmdb = _FakeTmdbService(
      searchHandler: (_, _) async => const <TmdbSearchItem>[
        TmdbSearchItem(
          tmdbId: 100,
          mediaType: MediaType.movie,
          title: 'A Very Long Movie Title That Might Wrap On Narrow Screens',
          releaseYear: 2024,
          tmdbRating: 8.6,
        ),
      ],
    );

    // TmdbSearchScreen
    await pumpApp(
      tester,
      tmdbService: tmdb,
      viewportSize: const Size(360, 800),
      textScaler: const TextScaler.linear(2.0),
      home: const TmdbSearchScreen(),
    );
    await tester.enterText(
      find.byKey(const Key('tmdb_search_field')),
      'Long',
    );
    await tester.pump(const Duration(milliseconds: 450));
    await waitForAsync(tester, maxTicks: 10);
    expect(tester.takeException(), isNull);

    // EntryFormScreen
    await pumpApp(
      tester,
      tmdbService: tmdb,
      viewportSize: const Size(360, 800),
      textScaler: const TextScaler.linear(2.0),
      home: const EntryFormScreen(),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tmdb_linked_form_locks_media_type_chips_and_rejects_duplicate_on_save',
    (tester) async {
      await tester.runAsync(
        () => mediaRepo.upsertEntry(
          const MediaEntry(
            id: 'dup-save-1',
            tmdbId: 550,
            mediaType: MediaType.movie,
            title: 'Fight Club',
            releaseYear: 1999,
            createdAt: 1700000000000,
            updatedAt: 1700000000000,
          ),
        ),
      );

      const prefill = TmdbDetails(
        tmdbId: 550,
        mediaType: MediaType.movie,
        title: 'Fight Club',
        releaseYear: 1999,
        canonicalTags: <String>['Drama'],
      );

      final container = await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: const EntryFormScreen(prefillTmdb: prefill),
      );

      // MediaType choice chips must be disabled for TMDB prefill.
      final movieChip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Film'),
      );
      final seriesChip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Series'),
      );
      expect(movieChip.onSelected, isNull);
      expect(seriesChip.onSelected, isNull);

      // Saving an already-existing (tmdbId, mediaType) is rejected with snackbar.
      await tester.tap(find.byKey(const Key('entry_save_button')));
      await waitForAsync(tester, maxTicks: 10);

      expect(
        find.text('Judul TMDB ini sudah ada di koleksi.'),
        findsOneWidget,
      );
      expect(await tester.runAsync(() => mediaRepo.countEntries()), 1);
      expect(container.read(dataVersionProvider), 0);

      // Edit mode on a TMDB-linked entry also disables MediaType chips.
      final existing = await tester.runAsync(
        () => mediaRepo.getById('dup-save-1'),
      );
      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: EntryFormScreen(existingEntry: existing),
      );

      final editMovieChip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Film'),
      );
      final editSeriesChip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Series'),
      );
      expect(editMovieChip.onSelected, isNull);
      expect(editSeriesChip.onSelected, isNull);
    },
  );

  testWidgets(
    'save_snapshots_form_fields_before_async_image_download',
    (tester) async {
      final downloadCompleter = Completer<Uint8List?>();
      final tmdb = _FakeTmdbService(
        downloadHandler: (_) => downloadCompleter.future,
      );
      MediaEntry? saved;

      const prefill = TmdbDetails(
        tmdbId: 27205,
        mediaType: MediaType.movie,
        title: 'Inception',
        releaseYear: 2010,
        posterUrl: 'https://image.tmdb.org/t/p/w500/inception.jpg',
        canonicalTags: <String>['Sci-Fi'],
      );

      await pumpApp(
        tester,
        tmdbService: tmdb,
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              key: const Key('open_snapshot'),
              onPressed: () async {
                saved = await Navigator.of(context).push<MediaEntry>(
                  MaterialPageRoute<MediaEntry>(
                    builder: (_) => const EntryFormScreen(prefillTmdb: prefill),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_snapshot')));
      await waitForAsync(tester, maxTicks: 8);

      await tester.tap(find.byKey(const Key('entry_save_button')));
      await tester.pump();

      // While downloadImage is in flight, mutate the underlying title controller
      // and verify the text field is disabled during save.
      final titleField = tester.widget<TextFormField>(
        find.byKey(const Key('entry_title_field')),
      );
      expect(titleField.enabled, isFalse);
      titleField.controller!.clear();
      await tester.pump();

      downloadCompleter.complete(null);
      await waitForAsync(tester, maxTicks: 15);

      expect(saved, isNotNull);
      expect(saved!.title, 'Inception');
      expect(saved!.releaseYear, 2010);
      expect(saved!.posterPath, isNull);
    },
  );

  testWidgets(
    'corrupt_gallery_poster_saves_metadata_and_shows_poster_save_failed_snackbar',
    (tester) async {
      final corruptBytes = Uint8List.fromList(<int>[1, 2, 3, 4, 5]);
      MediaEntry? saved;

      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              key: const Key('open_corrupt'),
              onPressed: () async {
                saved = await Navigator.of(context).push<MediaEntry>(
                  MaterialPageRoute<MediaEntry>(
                    builder: (_) => EntryFormScreen(
                      pickPosterBytes: () async => corruptBytes,
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_corrupt')));
      await waitForAsync(tester, maxTicks: 8);

      await tester.enterText(
        find.byKey(const Key('entry_title_field')),
        'Memento',
      );
      await tester.tap(find.byKey(const Key('entry_pick_poster_button')));
      await waitForAsync(tester, maxTicks: 8);

      await tester.tap(find.byKey(const Key('entry_save_button')));
      await waitForAsync(tester, maxTicks: 15);

      expect(saved, isNotNull);
      expect(saved!.title, 'Memento');
      expect(saved!.posterPath, isNull);
      expect(
        find.text(
          'Tontonan tersimpan, namun poster yang dipilih gagal diproses.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Tontonan tersimpan, namun poster/backdrop gagal diunduh.'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'tmdb_search_offline_banner_retry_recovers_and_enables_search',
    (tester) async {
      var isOnline = false;
      final tmdb = _FakeTmdbService(
        searchHandler: (query, _) async => const <TmdbSearchItem>[
          TmdbSearchItem(
            tmdbId: 155,
            mediaType: MediaType.movie,
            title: 'The Dark Knight',
            releaseYear: 2008,
            tmdbRating: 8.5,
          ),
        ],
      );

      await pumpApp(
        tester,
        tmdbService: tmdb,
        connectivityChecker: () async => isOnline,
        home: const TmdbSearchScreen(),
      );

      expect(find.byKey(const Key('tmdb_offline_banner')), findsOneWidget);
      final retryButton = find.byKey(const Key('tmdb_retry_button'));
      expect(retryButton, findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);

      // Connectivity recovers; tapping Retry clears banner and enables search.
      isOnline = true;
      await tester.tap(retryButton);
      await waitForAsync(tester, maxTicks: 10);

      expect(find.byKey(const Key('tmdb_offline_banner')), findsNothing);
      final searchField = find.byKey(const Key('tmdb_search_field'));
      expect(tester.widget<TextField>(searchField).enabled, isTrue);

      await tester.enterText(searchField, 'Dark Knight');
      await tester.pump(const Duration(milliseconds: 450));
      await waitForAsync(tester, maxTicks: 10);

      expect(tmdb.searchQueries, <String>['Dark Knight']);
      expect(find.text('The Dark Knight'), findsOneWidget);
    },
  );

  testWidgets(
    'edit_mode_re_fetches_latest_row_preserving_concurrent_notes_and_favorite',
    (tester) async {
      final initial = await tester.runAsync(
        () => mediaRepo.upsertEntry(
          const MediaEntry(
            id: 'concurrent-edit-1',
            tmdbId: 777,
            mediaType: MediaType.movie,
            title: 'Original Title',
            originalTitle: 'Orig Title',
            releaseYear: 2021,
            tmdbRating: 7.2,
            isFavorite: false,
            notesDeltaJson: '[{"insert":"Old note\\n"}]',
            notesPlainText: 'Old note',
            notesUpdatedAt: 1700000001000,
            createdAt: 1700000000000,
            updatedAt: 1700000001000,
          ),
        ),
      );
      expect(initial, isNotNull);

      MediaEntry? saved;
      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              key: const Key('open_concurrent_edit'),
              onPressed: () async {
                saved = await Navigator.of(context).push<MediaEntry>(
                  MaterialPageRoute<MediaEntry>(
                    builder: (_) => EntryFormScreen(existingEntry: initial),
                  ),
                );
              },
              child: const Text('Open Edit'),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_concurrent_edit')));
      await waitForAsync(tester, maxTicks: 8);

      // Simulate MyNotesCard 2s debounce auto-save and favorite toggle firing
      // underneath while EntryFormScreen is open with the stale snapshot.
      const newDelta = '[{"insert":"Just auto-saved note\\n"}]';
      const newPlain = 'Just auto-saved note';
      const newNotesTs = 1700000099000;
      await tester.runAsync(() async {
        await mediaRepo.updateNotes(
          initial!.id,
          deltaJson: newDelta,
          plainText: newPlain,
          updatedAtMs: newNotesTs,
        );
        await mediaRepo.toggleFavorite(initial.id, true);
      });

      await tester.enterText(
        find.byKey(const Key('entry_title_field')),
        'Renamed Title',
      );
      await tester.tap(find.byKey(const Key('entry_save_button')));
      await waitForAsync(tester, maxTicks: 15);

      expect(saved, isNotNull);
      final persisted = await tester.runAsync(
        () => mediaRepo.getById(initial!.id),
      );
      expect(persisted, isNotNull);
      expect(persisted!.title, 'Renamed Title');
      expect(persisted.notesDeltaJson, newDelta);
      expect(persisted.notesPlainText, newPlain);
      expect(persisted.notesUpdatedAt, newNotesTs);
      expect(persisted.isFavorite, isTrue);
    },
  );

  testWidgets(
    'edit_mode_aborts_gracefully_if_entry_was_deleted_while_editing',
    (tester) async {
      final initial = await tester.runAsync(
        () => mediaRepo.upsertEntry(
          const MediaEntry(
            id: 'deleted-during-edit-1',
            mediaType: MediaType.movie,
            title: 'Vanishing Film',
            createdAt: 1700000000000,
            updatedAt: 1700000000000,
          ),
        ),
      );
      MediaEntry? saved = initial;

      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              key: const Key('open_deleted_edit'),
              onPressed: () async {
                saved = await Navigator.of(context).push<MediaEntry>(
                  MaterialPageRoute<MediaEntry>(
                    builder: (_) => EntryFormScreen(existingEntry: initial),
                  ),
                );
              },
              child: const Text('Open Edit'),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_deleted_edit')));
      await waitForAsync(tester, maxTicks: 8);

      await tester.runAsync(() => mediaRepo.deleteEntry(initial!.id));

      await tester.enterText(
        find.byKey(const Key('entry_title_field')),
        'Should Not Resurrect',
      );
      await tester.tap(find.byKey(const Key('entry_save_button')));
      await waitForAsync(tester, maxTicks: 15);

      expect(saved, isNull);
      expect(await tester.runAsync(() => mediaRepo.getById(initial!.id)), isNull);
      expect(await tester.runAsync(() => mediaRepo.countEntries()), 0);
    },
  );

  testWidgets(
    'edit_mode_evicts_replaced_poster_from_image_cache',
    (tester) async {
      final imageRed = img.Image(width: 40, height: 60);
      img.fill(imageRed, color: img.ColorRgb8(220, 40, 40));
      final redPng = Uint8List.fromList(img.encodePng(imageRed));

      final imageBlue = img.Image(width: 40, height: 60);
      img.fill(imageBlue, color: img.ColorRgb8(40, 90, 220));
      final bluePng = Uint8List.fromList(img.encodePng(imageBlue));

      final posterFilename = await tester.runAsync(
        () => posterStorage.savePosterBytes('cache-edit-1', redPng),
      );
      final posterFile = posterStorage.resolveFile(posterFilename)!;
      final existing = await tester.runAsync(
        () => mediaRepo.upsertEntry(
          MediaEntry(
            id: 'cache-edit-1',
            mediaType: MediaType.movie,
            title: 'Cached Poster Movie',
            posterPath: posterFilename,
            createdAt: 1700000000000,
            updatedAt: 1700000000000,
          ),
        ),
      );

      final imageCache = PaintingBinding.instance.imageCache;
      imageCache.clear();
      imageCache.clearLiveImages();

      MediaEntry? saved;
      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              key: const Key('open_cache_edit'),
              onPressed: () async {
                saved = await Navigator.of(context).push<MediaEntry>(
                  MaterialPageRoute<MediaEntry>(
                    builder: (_) => EntryFormScreen(
                      existingEntry: existing,
                      pickPosterBytes: () async => bluePng,
                    ),
                  ),
                );
              },
              child: const Text('Open Edit'),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_cache_edit')));
      await waitForAsync(tester, maxTicks: 10);

      // Confirm the original FileImage is cached before replacement.
      expect(imageCache.containsKey(FileImage(posterFile)), isTrue);

      await tester.tap(find.byKey(const Key('entry_pick_poster_button')));
      await waitForAsync(tester, maxTicks: 8);

      await tester.tap(find.byKey(const Key('entry_save_button')));
      await waitForAsync(tester, maxTicks: 20);

      expect(saved, isNotNull);
      expect(saved!.posterPath, posterFilename);
      expect(imageCache.containsKey(FileImage(posterFile)), isFalse);
    },
  );

  testWidgets(
    'tmdb_search_keyboard_submit_triggers_immediately_without_debounce_wait',
    (tester) async {
      final tmdb = _FakeTmdbService(
        searchHandler: (query, _) async => const <TmdbSearchItem>[
          TmdbSearchItem(
            tmdbId: 335984,
            mediaType: MediaType.movie,
            title: 'Blade Runner 2049',
            releaseYear: 2017,
            tmdbRating: 8.0,
          ),
        ],
      );

      await pumpApp(
        tester,
        tmdbService: tmdb,
        home: const TmdbSearchScreen(),
      );

      final searchField = find.byKey(const Key('tmdb_search_field'));
      await tester.tap(searchField);
      await tester.enterText(searchField, 'Blade Runner');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      // Assert immediately without advancing fake clock past the 400ms debounce.
      await tester.pump();
      expect(tmdb.searchQueries, <String>['Blade Runner']);

      await waitForAsync(tester, maxTicks: 10);
      expect(find.text('Blade Runner 2049'), findsOneWidget);

      // Ensure the cancelled debounce timer does not trigger a duplicate search.
      await tester.pump(const Duration(milliseconds: 500));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
      expect(tmdb.searchQueries, <String>['Blade Runner']);
    },
  );

  testWidgets(
    'tmdb_search_error_state_shows_retry_button_that_reruns_search',
    (tester) async {
      var shouldFail = true;
      final tmdb = _FakeTmdbService(
        searchHandler: (query, _) async {
          if (shouldFail) {
            throw const TmdbException('Network failure');
          }
          return const <TmdbSearchItem>[
            TmdbSearchItem(
              tmdbId: 680,
              mediaType: MediaType.movie,
              title: 'Pulp Fiction',
              releaseYear: 1994,
              tmdbRating: 8.5,
            ),
          ];
        },
      );

      await pumpApp(
        tester,
        tmdbService: tmdb,
        home: const TmdbSearchScreen(),
      );

      await tester.enterText(
        find.byKey(const Key('tmdb_search_field')),
        'Pulp Fiction',
      );
      await tester.pump(const Duration(milliseconds: 450));
      await waitForAsync(tester, maxTicks: 10);

      expect(
        find.text('Gagal mencari di TMDB. Coba lagi atau tambah manual.'),
        findsOneWidget,
      );
      final retryButton = find.byKey(const Key('tmdb_search_retry_button'));
      expect(retryButton, findsOneWidget);

      shouldFail = false;
      await tester.tap(retryButton);
      await waitForAsync(tester, maxTicks: 10);

      expect(tmdb.searchQueries, <String>['Pulp Fiction', 'Pulp Fiction']);
      expect(find.text('Pulp Fiction'), findsWidgets);
      expect(find.byKey(const Key('tmdb_result_movie_680')), findsOneWidget);
    },
  );

  testWidgets(
    'notes_editor_toolbar_contains_only_5_basic_formatting_controls',
    (tester) async {
      final controller = QuillController.basic();
      final focusNode = FocusNode();
      final scrollController = ScrollController();
      addTearDown(controller.dispose);
      addTearDown(focusNode.dispose);
      addTearDown(scrollController.dispose);

      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: NotesEditorField(
              controller: controller,
              focusNode: focusNode,
              scrollController: scrollController,
              enabled: true,
            ),
          ),
        ),
      );

      final toolbar = tester.widget<QuillSimpleToolbar>(
        find.byType(QuillSimpleToolbar),
      );
      expect(toolbar.config.multiRowsDisplay, isFalse);
      expect(toolbar.config.showDividers, isFalse);
      expect(toolbar.config.embedButtons, isNull);
      expect(toolbar.config.customButtons, isEmpty);

      final toggleButtons = tester
          .widgetList<QuillToolbarToggleStyleButton>(
            find.byType(QuillToolbarToggleStyleButton),
          )
          .toList();
      expect(toggleButtons, hasLength(5));
      final attrs = toggleButtons
          .map((btn) => '${btn.attribute.key}:${btn.attribute.value}')
          .toSet();
      expect(
        attrs,
        <String>{
          '${Attribute.bold.key}:${Attribute.bold.value}',
          '${Attribute.italic.key}:${Attribute.italic.value}',
          '${Attribute.underline.key}:${Attribute.underline.value}',
          '${Attribute.ul.key}:${Attribute.ul.value}',
          '${Attribute.ol.key}:${Attribute.ol.value}',
        },
      );
    },
  );

  testWidgets(
    'manual_add_saves_rich_text_notes_and_persists_to_detail_readonly',
    (tester) async {
      MediaEntry? saved;
      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              key: const Key('open_add_notes'),
              onPressed: () async {
                saved = await Navigator.of(context).push<MediaEntry>(
                  MaterialPageRoute<MediaEntry>(
                    builder: (_) => const EntryFormScreen(),
                  ),
                );
                if (saved != null && context.mounted) {
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => DetailScreen(entryId: saved!.id),
                    ),
                  );
                }
              },
              child: const Text('Add'),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_add_notes')));
      await waitForAsync(tester, maxTicks: 8);

      await tester.enterText(
        find.byKey(const Key('entry_title_field')),
        'Blade Runner',
      );
      final editorFinder = find.byType(QuillEditor);
      await tester.ensureVisible(editorFinder);
      final editor = tester.widget<QuillEditor>(editorFinder);
      editor.controller.document.insert(0, 'Tears in rain');
      editor.controller.formatText(0, 5, Attribute.bold);
      await tester.pump();

      await tester.tap(find.byKey(const Key('entry_save_button')));
      await waitForAsync(tester, maxTicks: 15);

      expect(saved, isNotNull);
      expect(saved!.notesPlainText, 'Tears in rain');
      expect(saved!.notesDeltaJson, contains('"bold":true'));
      expect(saved!.notesUpdatedAt, isNotNull);

      expect(find.byType(DetailScreen), findsOneWidget);
      expect(find.byType(QuillSimpleToolbar), findsNothing);
      final detailEditor = tester.widget<QuillEditor>(find.byType(QuillEditor));
      expect(detailEditor.controller.readOnly, isTrue);
      expect(
        detailEditor.controller.document.toPlainText().trimRight(),
        'Tears in rain',
      );
    },
  );

  testWidgets(
    'edit_entry_updates_notes_and_clears_notes_when_emptied',
    (tester) async {
      final existing = await tester.runAsync(
        () => mediaRepo.upsertEntry(
          const MediaEntry(
            id: 'edit-notes-1',
            mediaType: MediaType.movie,
            title: 'Whiplash',
            notesDeltaJson: '[{"insert":"Not my tempo\\n"}]',
            notesPlainText: 'Not my tempo',
            notesUpdatedAt: 1700000001000,
            createdAt: 1700000000000,
            updatedAt: 1700000001000,
          ),
        ),
      );

      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: DetailScreen(entryId: existing!.id),
      );

      // Update notes via DetailScreen -> notes_edit_button -> EntryFormScreen.
      final editBtn = find.byKey(const Key('notes_edit_button'));
      await tester.ensureVisible(editBtn);
      await tester.tap(editBtn);
      await waitForAsync(tester, maxTicks: 8);

      final formEditorFinder = find.byType(QuillEditor);
      await tester.ensureVisible(formEditorFinder);
      final formEditor = tester.widget<QuillEditor>(formEditorFinder);
      expect(
        formEditor.controller.document.toPlainText().trimRight(),
        'Not my tempo',
      );
      formEditor.controller.document.insert(12, ' — finale!');
      await tester.pump();
      await tester.tap(find.byKey(const Key('entry_save_button')));
      await waitForAsync(tester, maxTicks: 15);

      MediaEntry? persisted = await tester.runAsync<MediaEntry?>(
        () => mediaRepo.getById(existing.id),
      );
      expect(persisted?.notesPlainText, 'Not my tempo — finale!');
      expect(
        tester
            .widget<QuillEditor>(find.byType(QuillEditor))
            .controller
            .document
            .toPlainText()
            .trimRight(),
        'Not my tempo — finale!',
      );

      // Clear notes to whitespace only -> clears columns to null & shows empty state.
      await tester.ensureVisible(find.byKey(const Key('notes_edit_button')));
      await tester.tap(find.byKey(const Key('notes_edit_button')));
      await waitForAsync(tester, maxTicks: 8);

      final clearEditor = tester.widget<QuillEditor>(find.byType(QuillEditor));
      final length = clearEditor.controller.document.length - 1;
      clearEditor.controller.document.replace(0, length, '   ');
      await tester.pump();
      await tester.tap(find.byKey(const Key('entry_save_button')));
      await waitForAsync(tester, maxTicks: 15);

      persisted = await tester.runAsync<MediaEntry?>(
        () => mediaRepo.getById(existing.id),
      );
      expect(persisted?.notesDeltaJson, isNull);
      expect(persisted?.notesPlainText, isNull);
      expect(persisted?.notesUpdatedAt, isNull);
      expect(find.text('Belum ada review'), findsOneWidget);
    },
  );

  testWidgets(
    'edit_entry_degrades_gracefully_on_malformed_delta_json',
    (tester) async {
      final existing = await tester.runAsync(
        () => mediaRepo.upsertEntry(
          const MediaEntry(
            id: 'corrupt-notes-1',
            mediaType: MediaType.movie,
            title: 'Oldboy',
            notesDeltaJson: '{broken json',
            notesPlainText: 'Hallway fight',
            notesUpdatedAt: 1700000001000,
            createdAt: 1700000000000,
            updatedAt: 1700000001000,
          ),
        ),
      );

      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: EntryFormScreen(existingEntry: existing),
      );

      expect(tester.takeException(), isNull);
      final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
      expect(
        editor.controller.document.toPlainText().trimRight(),
        'Hallway fight',
      );
    },
  );

  testWidgets(
    'prefill_from_future_tmdb_release_auto_selects_upcoming_status',
    (tester) async {
      const futurePrefill = TmdbDetails(
        tmdbId: 999001,
        mediaType: MediaType.movie,
        title: 'Dune Messiah',
        releaseYear: 2027,
        releaseDate: '2027-12-18',
        canonicalTags: <String>['Sci-Fi'],
      );
      MediaEntry? saved;

      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              key: const Key('open_future_prefill'),
              onPressed: () async {
                saved = await Navigator.of(context).push<MediaEntry>(
                  MaterialPageRoute<MediaEntry>(
                    builder: (_) => EntryFormScreen(
                      prefillTmdb: futurePrefill,
                      now: () => DateTime(2026, 12, 25),
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_future_prefill')));
      await waitForAsync(tester, maxTicks: 8);

      final upcomingChip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Segera Tayang'),
      );
      expect(upcomingChip.selected, isTrue);

      await tester.tap(find.byKey(const Key('entry_save_button')));
      await waitForAsync(tester, maxTicks: 15);
      expect(saved?.watchStatus, WatchStatus.upcoming);
      expect(saved?.watchedDate, isNull);
    },
  );

  testWidgets(
    'notes_editor_long_press_paste_uses_material_ui_menu_and_ignores_html_bridge',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') {
          return <String, Object?>{'text': 'Copied from phone notes\nLine 2'};
        }
        if (call.method == 'Clipboard.hasStrings') {
          return <String, Object?>{'value': true};
        }
        return null;
      });

      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: const EntryFormScreen(),
      );

      final editorFinder = find.byType(QuillEditor);
      await tester.ensureVisible(editorFinder);
      await tester.pumpAndSettle();
      await tester.tap(editorFinder);
      await tester.pumpAndSettle();
      await tester.longPress(editorFinder);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final pasteFinder = find.text('Tempel');
      expect(pasteFinder, findsOneWidget);

      await tester.tap(pasteFinder);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final editor = tester.widget<QuillEditor>(editorFinder);
      expect(
        // ignore: experimental_member_use
        editor.controller.config.clipboardConfig?.enableExternalRichPaste,
        isFalse,
      );
      expect(
        editor.controller.document.toPlainText().trimRight(),
        'Copied from phone notes\nLine 2',
      );
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    },
  );

  testWidgets(
    'notes_editor_paste_replaces_existing_selection_without_range_error',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') {
          return <String, Object?>{'text': 'OK'};
        }
        if (call.method == 'Clipboard.hasStrings') {
          return <String, Object?>{'value': true};
        }
        return null;
      });

      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: const EntryFormScreen(),
      );

      final editorFinder = find.byType(QuillEditor);
      await tester.ensureVisible(editorFinder);
      final editor = tester.widget<QuillEditor>(editorFinder);
      editor.controller.document.insert(0, 'Hello wonderful world');
      editor.controller.updateSelection(
        const TextSelection(baseOffset: 6, extentOffset: 15),
        ChangeSource.local,
      );
      await tester.pump();

      // ignore: experimental_member_use
      await editor.controller.clipboardPaste();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        editor.controller.document.toPlainText().trimRight(),
        'Hello OK world',
      );
    },
  );

  testWidgets(
    'review_editor_scrolls_above_soft_keyboard_when_focused',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(() {
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
        tester.view.resetViewInsets();
      });

      await pumpApp(
        tester,
        tmdbService: _FakeTmdbService(),
        home: const EntryFormScreen(),
      );

      final editorFinder = find.byType(QuillEditor);
      await tester.ensureVisible(editorFinder);
      await tester.tap(editorFinder);
      await tester.pump();

      // Simulate Android soft keyboard opening (320px tall).
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pumpAndSettle();

      final editorRect = tester.getRect(editorFinder);
      final viewportHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final visibleBottom = viewportHeight - 320.0;
      expect(editorRect.bottom, lessThanOrEqualTo(visibleBottom));
      expect(editorRect.top, greaterThanOrEqualTo(56.0));
      expect(tester.takeException(), isNull);
    },
  );
}
