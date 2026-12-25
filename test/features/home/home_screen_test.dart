import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:scenema/core/providers/app_providers.dart';
import 'package:scenema/core/theme/app_theme.dart';
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/db/models/media_entry.dart';
import 'package:scenema/data/db/models/tag.dart';
import 'package:scenema/data/db/repositories/media_repository.dart';
import 'package:scenema/data/db/repositories/tag_repository.dart';
import 'package:scenema/data/storage/poster_storage_service.dart';
import 'package:scenema/features/home/home_providers.dart';
import 'package:scenema/features/home/home_screen.dart';
import 'package:scenema/features/home/widgets/poster_card.dart';
import 'package:scenema/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Uint8List _createValidPngBytes() {
  final image = img.Image(width: 40, height: 60);
  img.fill(image, color: img.ColorRgb8(108, 92, 231));
  return Uint8List.fromList(img.encodePng(image));
}

MediaEntry _makeEntry({
  required String id,
  required String title,
  MediaType mediaType = MediaType.movie,
  int? releaseYear = 2023,
  double? userRating,
  WatchStatus watchStatus = WatchStatus.watched,
  bool isFavorite = false,
  String? posterPath,
  String? backdropPath,
  String? notesPlainText,
  int createdAt = 1700000000000,
  int updatedAt = 1700000000000,
}) {
  return MediaEntry(
    id: id,
    mediaType: mediaType,
    title: title,
    releaseYear: releaseYear,
    userRating: userRating,
    watchStatus: watchStatus,
    isFavorite: isFavorite,
    posterPath: posterPath,
    backdropPath: backdropPath,
    notesPlainText: notesPlainText,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );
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
    tempDir = await Directory.systemTemp.createTemp('scenema_home_test_');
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

  Future<void> pumpHomeScreen(
    WidgetTester tester, {
    Locale locale = const Locale('id'),
    VoidCallback? onAddEntry,
    ValueChanged<MediaEntry>? onEditEntry,
    ValueChanged<MediaEntry>? onEntryTap,
    Size viewportSize = const Size(400, 900),
    TextScaler? textScaler,
    PosterStorageService? posterStorageOverride,
    MediaRepository? mediaRepositoryOverride,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = viewportSize;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseHelperProvider.overrideWithValue(dbHelper),
          posterStorageServiceProvider.overrideWithValue(
            posterStorageOverride ?? posterStorage,
          ),
          if (mediaRepositoryOverride != null)
            mediaRepositoryProvider.overrideWithValue(mediaRepositoryOverride),
        ],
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
          home: HomeScreen(
            onAddEntry: onAddEntry,
            onEditEntry: onEditEntry,
            onEntryTap: onEntryTap,
          ),
        ),
      ),
    );
    await waitForAsync(tester);
  }

  Future<Tag> findTagByName(String name) async {
    final tags = await tagRepo.getAllTags();
    return tags.firstWhere((t) => t.name == name);
  }

  testWidgets('shows_empty_state_with_add_button_when_no_entries', (
    tester,
  ) async {
    var addCalls = 0;
    await pumpHomeScreen(
      tester,
      onAddEntry: () => addCalls++,
    );

    expect(find.text('Belum ada tontonan'), findsOneWidget);
    expect(
      find.text(
        'Mulai catat film dan series yang kamu tonton, beri rating, dan simpan kesannya.',
      ),
      findsOneWidget,
    );
    expect(find.text('Tambah Tontonan'), findsOneWidget);
    expect(find.byKey(const Key('home_filter_sort_button')), findsOneWidget);
    expect(find.byKey(const Key('home_add_button')), findsNothing);
    // Header Lumi avatar + empty state Lumi clapperboard.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is ResizeImage &&
            (w.image as ResizeImage).imageProvider is AssetImage &&
            ((w.image as ResizeImage).imageProvider as AssetImage).assetName ==
                'assets/images/mascots/lumi_clapperboard.png',
      ),
      findsNWidgets(2),
    );

    await tester.tap(find.text('Tambah Tontonan'));
    await tester.pump();
    expect(addCalls, 1);
  });

  testWidgets(
    'filters_independently_by_media_type_and_favorite_and_single_select_tag',
    (tester) async {
      final actionTag = await tester.runAsync(() => findTagByName('Action'));
      final sciFiTag = await tester.runAsync(() => findTagByName('Sci-Fi'));

      await tester.runAsync(() async {
        await mediaRepo.upsertEntry(
          _makeEntry(
            id: 'm-fav-action',
            title: 'Mad Max',
            mediaType: MediaType.movie,
            isFavorite: true,
            createdAt: 4000,
          ),
          tagIds: <int>[actionTag!.id],
        );
        await mediaRepo.upsertEntry(
          _makeEntry(
            id: 'm-nonfav-action',
            title: 'John Wick',
            mediaType: MediaType.movie,
            isFavorite: false,
            createdAt: 3000,
          ),
          tagIds: <int>[actionTag.id],
        );
        await mediaRepo.upsertEntry(
          _makeEntry(
            id: 'm-fav-scifi',
            title: 'Arrival',
            mediaType: MediaType.movie,
            isFavorite: true,
            createdAt: 2000,
          ),
          tagIds: <int>[sciFiTag!.id],
        );
        await mediaRepo.upsertEntry(
          _makeEntry(
            id: 's-fav-action',
            title: 'Daredevil',
            mediaType: MediaType.series,
            isFavorite: true,
            createdAt: 1000,
          ),
          tagIds: <int>[actionTag.id],
        );
      });

      await pumpHomeScreen(tester);

      expect(find.byType(PosterCard), findsNWidgets(4));

      // Select Film + Favorit independently.
      await tester.tap(find.text('Film'));
      await waitForAsync(tester);
      final favoritePill = find.text('Favorit');
      await tester.ensureVisible(favoritePill);
      await tester.tap(favoritePill);
      await waitForAsync(tester);

      expect(find.text('Mad Max'), findsOneWidget);
      expect(find.text('Arrival'), findsOneWidget);
      expect(find.text('John Wick'), findsNothing);
      expect(find.text('Daredevil'), findsNothing);
      expect(find.byKey(const Key('home_entries_count')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('home_entries_count'))).data,
        '2',
      );

      // Select first tag (Action) -> only Mad Max.
      final actionChip = find.byKey(ValueKey<String>('home_tag_${actionTag!.id}'));
      await tester.ensureVisible(actionChip);
      await tester.tap(actionChip);
      await waitForAsync(tester);

      expect(find.text('Mad Max'), findsOneWidget);
      expect(find.text('Arrival'), findsNothing);

      // Verify single-select: tapping Sci-Fi replaces Action -> only Arrival.
      final sciFiChip = find.byKey(ValueKey<String>('home_tag_${sciFiTag!.id}'));
      await tester.ensureVisible(sciFiChip);
      await tester.tap(sciFiChip);
      await waitForAsync(tester);

      expect(find.text('Arrival'), findsOneWidget);
      expect(find.text('Mad Max'), findsNothing);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      expect(container.read(entryFilterProvider).tagId, sciFiTag.id);

      // Verify active tag pill styling matches theme primary without heavy glow.
      final activeContainer = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: sciFiChip,
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      final decoration = activeContainer.decoration! as BoxDecoration;
      expect(decoration.color, ScenemaColors.dark().primary);

      // Clear active tag with × chip -> Mad Max & Arrival both return.
      final clearTagChip = find.byKey(const Key('home_tag_clear'));
      final tagClearTooltip = tester.widget<Tooltip>(
        find.ancestor(of: clearTagChip, matching: find.byType(Tooltip)).first,
      );
      expect(tagClearTooltip.message, isNotEmpty);
      await tester.tap(clearTagChip);
      await waitForAsync(tester);

      expect(container.read(entryFilterProvider).tagId, isNull);
      expect(find.text('Mad Max'), findsOneWidget);
      expect(find.text('Arrival'), findsOneWidget);
      expect(find.text('John Wick'), findsNothing);
      expect(find.text('Daredevil'), findsNothing);
    },
  );

  testWidgets('uses_2_columns_below_360dp_and_3_columns_at_400dp', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await mediaRepo.upsertEntry(
        _makeEntry(id: 'e1', title: 'Entry One', createdAt: 3000),
      );
      await mediaRepo.upsertEntry(
        _makeEntry(id: 'e2', title: 'Entry Two', createdAt: 2000),
      );
      await mediaRepo.upsertEntry(
        _makeEntry(id: 'e3', title: 'Entry Three', createdAt: 1000),
      );
    });

    await pumpHomeScreen(tester, viewportSize: const Size(340, 800));

    final narrowGrid = tester.widget<GridView>(find.byType(GridView));
    final narrowDelegate =
        narrowGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(narrowDelegate.crossAxisCount, 2);

    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();

    final wideGrid = tester.widget<GridView>(find.byType(GridView));
    final wideDelegate =
        wideGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(wideDelegate.crossAxisCount, 3);
  });

  testWidgets('debounces_search_matching_notes_plain_text_and_clears', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 's1',
          title: 'Interstellar',
          notesPlainText: 'Docking sequence organ music',
          createdAt: 2000,
        ),
      );
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 's2',
          title: 'Spirited Away',
          notesPlainText: 'Incredible train scene over water',
          createdAt: 1000,
        ),
      );
    });

    await pumpHomeScreen(tester);
    expect(find.byType(PosterCard), findsNWidgets(2));

    await tester.enterText(find.byType(TextField), 'train scene');
    await tester.pump(const Duration(milliseconds: 100));

    // Debounce has not elapsed yet; both entries remain visible.
    expect(find.text('Interstellar'), findsOneWidget);
    expect(find.text('Spirited Away'), findsOneWidget);
    final clearSearchButton = tester.widget<IconButton>(
      find.byKey(const Key('home_search_clear')),
    );
    expect(clearSearchButton.tooltip, isNotNull);
    expect(clearSearchButton.tooltip, isNotEmpty);

    // Wait past 300ms debounce and let SQLite query finish.
    await tester.pump(const Duration(milliseconds: 250));
    await waitForAsync(tester);

    expect(find.text('Spirited Away'), findsOneWidget);
    expect(find.text('Interstellar'), findsNothing);

    await tester.tap(find.byKey(const Key('home_search_clear')));
    await waitForAsync(tester);

    expect(find.text('Interstellar'), findsOneWidget);
    expect(find.text('Spirited Away'), findsOneWidget);
    expect(find.byKey(const Key('home_search_clear')), findsNothing);
  });

  testWidgets('filters_by_status_and_sorts_entries', (tester) async {
    await tester.runAsync(() async {
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'st-alpha',
          title: 'Alpha',
          watchStatus: WatchStatus.watched,
          userRating: 7.0,
          releaseYear: 2010,
          createdAt: 1000,
        ),
      );
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'st-gamma',
          title: 'Gamma',
          watchStatus: WatchStatus.watching,
          userRating: 9.5,
          releaseYear: 2024,
          createdAt: 2000,
        ),
      );
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'st-beta',
          title: 'Beta',
          watchStatus: WatchStatus.wantToWatch,
          userRating: null,
          releaseYear: 2020,
          createdAt: 3000,
        ),
      );
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'st-up',
          title: 'Omega',
          watchStatus: WatchStatus.upcoming,
          userRating: null,
          releaseYear: 2027,
          createdAt: 4000,
        ),
      );
    });

    await pumpHomeScreen(tester);

    // Every PosterCard shows its 24dp micro icon-only watch status badge.
    for (final id in <String>['st-alpha', 'st-gamma', 'st-beta', 'st-up']) {
      final badgeFinder = find.byKey(ValueKey<String>('poster_status_badge_$id'));
      expect(badgeFinder, findsOneWidget);
      final badgeSize = tester.getSize(badgeFinder);
      expect(badgeSize.width, 24);
      expect(badgeSize.height, 24);
      expect(
        find.descendant(of: badgeFinder, matching: find.byType(Text)),
        findsNothing,
      );
    }

    // Quick Upcoming pill sits inside soft filter container and toggles filter.
    final upcomingPill = find.byKey(const Key('home_upcoming_filter'));
    await tester.ensureVisible(upcomingPill);
    await tester.tap(upcomingPill);
    await waitForAsync(tester);
    expect(find.byType(PosterCard), findsOneWidget);
    expect(find.text('Omega'), findsOneWidget);

    // Tap quick Upcoming pill again to clear filter.
    await tester.tap(upcomingPill);
    await waitForAsync(tester);
    expect(find.byType(PosterCard), findsNWidgets(4));

    // Open header Filter & Sort sheet: displays 4 status icon badges as legend.
    final filterSortButton = find.byKey(const Key('home_filter_sort_button'));
    await tester.tap(filterSortButton);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(StatusIconBadge),
      ),
      findsNWidgets(4),
    );
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Lagi Nonton'),
      ),
    );
    await waitForAsync(tester);

    expect(find.byType(PosterCard), findsOneWidget);
    expect(find.text('Gamma'), findsOneWidget);

    // Select Segera Tayang in sheet -> syncs quick pill.
    await tester.tap(filterSortButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Segera Tayang'),
      ),
    );
    await waitForAsync(tester);
    expect(find.byType(PosterCard), findsOneWidget);
    expect(find.text('Omega'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    expect(container.read(entryFilterProvider).status, WatchStatus.upcoming);

    // Reset back to Semua Status via sheet.
    await tester.tap(filterSortButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Semua Status'),
      ),
    );
    await waitForAsync(tester);
    expect(find.byType(PosterCard), findsNWidgets(4));

    List<String> renderedTitles() {
      return tester
          .widgetList<PosterCard>(find.byType(PosterCard))
          .map((card) => card.entry.title)
          .toList();
    }

    // Default sort: newest (createdAt DESC) -> Omega, Beta, Gamma, Alpha.
    expect(renderedTitles(), <String>['Omega', 'Beta', 'Gamma', 'Alpha']);

    // Sort by highest rating -> Gamma (9.5), Alpha (7.0), Beta/Omega (null, title asc).
    await tester.tap(filterSortButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Rating Tertinggi'),
      ),
    );
    await waitForAsync(tester);
    expect(renderedTitles(), <String>['Gamma', 'Alpha', 'Beta', 'Omega']);

    // Sort by title A-Z -> Alpha, Beta, Gamma, Omega.
    await tester.tap(filterSortButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Judul A–Z'),
      ),
    );
    await waitForAsync(tester);
    expect(renderedTitles(), <String>['Alpha', 'Beta', 'Gamma', 'Omega']);

    // Sort by release year -> Omega (2027), Gamma (2024), Beta (2020), Alpha (2010).
    await tester.tap(filterSortButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Tahun Rilis'),
      ),
    );
    await waitForAsync(tester);
    expect(renderedTitles(), <String>['Omega', 'Gamma', 'Beta', 'Alpha']);
  });

  testWidgets(
    'renders_poster_and_placeholder_toggles_favorite_and_deletes_with_files',
    (tester) async {
      final pngBytes = _createValidPngBytes();
      late String savedPoster;
      late String savedBackdrop;
      late File posterFile;
      late File backdropFile;

      await tester.runAsync(() async {
        savedPoster = await posterStorage.savePosterBytes('p1', pngBytes);
        savedBackdrop = await posterStorage.saveBackdropBytes('p1', pngBytes);
        posterFile = posterStorage.resolveFile(savedPoster)!;
        backdropFile = posterStorage.resolveFile(savedBackdrop)!;

        await mediaRepo.upsertEntry(
          _makeEntry(
            id: 'p1',
            title: 'Dune Part Two',
            userRating: 9.0,
            posterPath: savedPoster,
            backdropPath: savedBackdrop,
            createdAt: 2000,
          ),
        );
        await mediaRepo.upsertEntry(
          _makeEntry(
            id: 'p2',
            title: 'Missing Poster Film',
            posterPath: 'nonexistent_poster.jpg',
            createdAt: 1000,
          ),
        );
      });

      var addCalls = 0;
      MediaEntry? editedEntry;
      MediaEntry? tappedEntry;
      await pumpHomeScreen(
        tester,
        onAddEntry: () => addCalls++,
        onEditEntry: (entry) => editedEntry = entry,
        onEntryTap: (entry) => tappedEntry = entry,
      );

      // Trailing dashed add card exists when non-empty.
      expect(find.text('Tambah Tontonan'), findsOneWidget);
      await tester.tap(find.text('Tambah Tontonan'));
      await tester.pump();
      expect(addCalls, 1);

      // Poster image renders for p1 (plus header Lumi avatar), placeholder icon renders for p2.
      expect(find.byType(Image), findsNWidgets(2));
      expect(find.byIcon(Icons.movie_outlined), findsOneWidget);

      // Anti-slop: no overflow `...` button on PosterCard and no outer card border.
      expect(find.byKey(const ValueKey<String>('poster_menu_p1')), findsNothing);
      expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);
      final p1RatingBadge = find.byKey(
        const ValueKey<String>('poster_rating_badge_p1'),
      );
      expect(p1RatingBadge, findsOneWidget);
      expect(find.text('9.0'), findsOneWidget);

      // Tap card invokes onEntryTap.
      await tester.tap(find.text('Dune Part Two'));
      await tester.pump();
      expect(tappedEntry?.id, 'p1');

      // Long-press hint appears while entries exist and disappears after dismissal.
      expect(find.byKey(const Key('home_longpress_hint')), findsOneWidget);
      await tester.tap(find.byKey(const Key('home_longpress_hint_dismiss')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home_longpress_hint')), findsNothing);
      expect(prefs.getBool('home_longpress_hint_dismissed'), isTrue);

      final p1Card = find.byKey(const ValueKey<String>('p1'));

      // Long-press card opens action sheet -> Edit.
      await tester.longPress(p1Card);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Edit'),
        ),
      );
      await tester.pumpAndSettle();
      expect(editedEntry?.id, 'p1');

      // Long-press card -> Favorite -> shows micro-heart in bottom meta row.
      await tester.longPress(p1Card);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Favorit'),
        ),
      );
      await waitForAsync(tester);

      final favEntry = await tester.runAsync(() => mediaRepo.getById('p1'));
      expect(favEntry?.isFavorite, isTrue);
      expect(
        find.byKey(const ValueKey<String>('poster_favorite_icon_p1')),
        findsOneWidget,
      );

      // Long-press card -> Delete -> Cancel keeps entry and files.
      await tester.longPress(p1Card);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Hapus'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hapus Tontonan?'), findsOneWidget);
      expect(
        find.text(
          'Ini akan menghapus "Dune Part Two" beserta review-nya dari perangkat.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(await tester.runAsync(() => mediaRepo.getById('p1')), isNotNull);
      expect(posterFile.existsSync(), isTrue);
      expect(backdropFile.existsSync(), isTrue);

      // Long-press card -> Delete -> Confirm shows Undo SnackBar, Undo restores entry & files.
      await tester.longPress(p1Card);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Hapus'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Hapus'),
        ),
      );
      await waitForAsync(tester);

      expect(await tester.runAsync(() => mediaRepo.getById('p1')), isNull);
      expect(posterFile.existsSync(), isTrue);
      expect(backdropFile.existsSync(), isTrue);
      expect(find.text('Urungkan'), findsOneWidget);

      await tester.tap(find.text('Urungkan'));
      await waitForAsync(tester);
      expect((await tester.runAsync(() => mediaRepo.getById('p1')))?.title, 'Dune Part Two');
      expect(posterFile.existsSync(), isTrue);
      expect(backdropFile.existsSync(), isTrue);

      // Long-press card -> Delete -> Confirm, then expire SnackBar -> removes entry & local files.
      await tester.longPress(find.byKey(const ValueKey<String>('p1')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Hapus'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Hapus'),
        ),
      );
      await waitForAsync(tester);
      ScaffoldMessenger.of(
        tester.element(find.byType(HomeScreen)),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      await waitForAsync(tester);

      expect(await tester.runAsync(() => mediaRepo.getById('p1')), isNull);
      expect(posterFile.existsSync(), isFalse);
      expect(backdropFile.existsSync(), isFalse);
      expect(find.text('Dune Part Two'), findsNothing);
      expect(find.text('Missing Poster Film'), findsOneWidget);
    },
  );

  testWidgets(
    'shows_filtered_empty_state_and_resets_filters_while_preserving_sort_order',
    (tester) async {
      await tester.runAsync(() async {
        await mediaRepo.upsertEntry(
          _makeEntry(
            id: 'fe-alpha',
            title: 'Alpha',
            userRating: 7.0,
            createdAt: 2000,
          ),
        );
        await mediaRepo.upsertEntry(
          _makeEntry(
            id: 'fe-gamma',
            title: 'Gamma',
            userRating: 9.5,
            createdAt: 1000,
          ),
        );
      });

      await pumpHomeScreen(tester);
      expect(find.byType(PosterCard), findsNWidgets(2));

      // Change sort order to Highest Rating before applying a non-matching filter.
      final filterSortButton = find.byKey(const Key('home_filter_sort_button'));
      await tester.tap(filterSortButton);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Rating Tertinggi'),
        ),
      );
      await waitForAsync(tester);

      // Search for a term matching no entries.
      await tester.enterText(find.byType(TextField), 'no_match_xyz');
      await tester.pump(const Duration(milliseconds: 350));
      await waitForAsync(tester);

      expect(find.byIcon(Icons.search_off_rounded), findsOneWidget);
      expect(find.text('Belum ada tontonan'), findsOneWidget);
      expect(
        find.text(
          'Mulai catat film dan series yang kamu tonton, beri rating, dan simpan kesannya.',
        ),
        findsNothing,
      );

      final resetButton = find.descendant(
        of: find.byType(OutlinedButton),
        matching: find.text('Semua'),
      );
      expect(resetButton, findsOneWidget);
      await tester.tap(resetButton);
      await waitForAsync(tester);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final resetFilter = container.read(entryFilterProvider);
      expect(resetFilter.query, isEmpty);
      expect(resetFilter.sortOrder, SortOrder.highestRating);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        isEmpty,
      );
      expect(
        tester
            .widgetList<PosterCard>(find.byType(PosterCard))
            .map((card) => card.entry.title)
            .toList(),
        <String>['Gamma', 'Alpha'],
      );
    },
  );

  testWidgets('renders_poster_card_without_overflow_at_360dp_and_2x_text_scale', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'ts-1',
          title: 'Everything Everywhere All at Once',
          releaseYear: 2024,
          userRating: 10.0,
          isFavorite: true,
          createdAt: 3000,
        ),
      );
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'ts-2',
          title: 'Oppenheimer',
          releaseYear: 2023,
          userRating: 8.5,
          watchStatus: WatchStatus.upcoming,
          createdAt: 2000,
        ),
      );
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'ts-3',
          title: 'Past Lives',
          releaseYear: 2023,
          userRating: 9.0,
          watchStatus: WatchStatus.wantToWatch,
          createdAt: 1000,
        ),
      );
    });

    await pumpHomeScreen(
      tester,
      viewportSize: const Size(360, 800),
      textScaler: const TextScaler.linear(2.0),
    );

    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(TextField)).height, greaterThan(44));
    expect(find.text('2024 · Film'), findsOneWidget);
    expect(find.text('10.0'), findsOneWidget);
  });

  testWidgets('deletes_entry_and_updates_ui_even_if_poster_file_delete_throws', (
    tester,
  ) async {
    final pngBytes = _createValidPngBytes();
    late String savedPoster;
    late String savedBackdrop;
    late File backdropFile;

    await tester.runAsync(() async {
      savedPoster = await posterStorage.savePosterBytes('fail1', pngBytes);
      savedBackdrop = await posterStorage.saveBackdropBytes('fail1', pngBytes);
      backdropFile = posterStorage.resolveFile(savedBackdrop)!;

      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'fail1',
          title: 'Blade Runner',
          posterPath: savedPoster,
          backdropPath: savedBackdrop,
          createdAt: 1000,
        ),
      );
    });

    final failingStorage = _FailingPosterStorageService(
      postersDirPath: posterStorage.postersDirPath,
      failFilename: savedPoster,
    );

    await pumpHomeScreen(tester, posterStorageOverride: failingStorage);
    expect(find.text('Blade Runner'), findsOneWidget);

    await tester.longPress(find.byKey(const ValueKey<String>('fail1')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Hapus'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Hapus'),
      ),
    );
    await waitForAsync(tester);
    ScaffoldMessenger.of(
      tester.element(find.byType(HomeScreen)),
    ).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await waitForAsync(tester);

    expect(tester.takeException(), isNull);
    expect(await tester.runAsync(() => mediaRepo.getById('fail1')), isNull);
    expect(backdropFile.existsSync(), isFalse);
    expect(find.text('Blade Runner'), findsNothing);
  });

  testWidgets(
    'shows_loading_until_total_count_resolves_for_filtered_empty',
    (tester) async {
      final countCompleter = Completer<int>();
      final delayedRepo = _DelayedCountMediaRepository(
        dbHelper,
        countCompleter: countCompleter,
      );

      await tester.runAsync(() async {
        await delayedRepo.upsertEntry(
          _makeEntry(id: 'fc-1', title: 'Heat', createdAt: 1000),
        );
      });

      await pumpHomeScreen(tester, mediaRepositoryOverride: delayedRepo);
      expect(find.byType(PosterCard), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'no_match_xyz');
      await tester.pump(const Duration(milliseconds: 350));
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump();
      }

      // While totalEntryCountProvider is still loading, don't flash empty-library copy.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Belum ada tontonan'), findsNothing);
      expect(
        find.text(
          'Mulai catat film dan series yang kamu tonton, beri rating, dan simpan kesannya.',
        ),
        findsNothing,
      );

      countCompleter.complete(1);
      await waitForAsync(tester);

      expect(find.byIcon(Icons.search_off_rounded), findsOneWidget);
      expect(find.text('Belum ada tontonan'), findsOneWidget);
      expect(
        find.text(
          'Mulai catat film dan series yang kamu tonton, beri rating, dan simpan kesannya.',
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'home_screen_bumps_data_version_when_unmounted_mid_toggle_favorite',
    (tester) async {
      final toggleCompleter = Completer<void>();
      final delayedRepo = _DelayedFavoriteMediaRepository(
        dbHelper,
        toggleCompleter: toggleCompleter,
      );

      await tester.runAsync(() async {
        await delayedRepo.upsertEntry(
          _makeEntry(id: 'hf-1', title: 'Memento', createdAt: 1000),
        );
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseHelperProvider.overrideWithValue(dbHelper),
          posterStorageServiceProvider.overrideWithValue(posterStorage),
          mediaRepositoryProvider.overrideWithValue(delayedRepo),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('id'),
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              ...AppLocalizations.localizationsDelegates,
              FlutterQuillLocalizations.delegate,
            ],
            supportedLocales: const <Locale>[Locale('en'), Locale('id')],
            home: const HomeScreen(),
          ),
        ),
      );
      await waitForAsync(tester);

      final initialVersion = container.read(dataVersionProvider);
      await tester.longPress(find.byKey(const ValueKey<String>('hf-1')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Favorit'),
        ),
      );
      await tester.pump();

      // Unmount HomeScreen while toggleFavorite is still in flight.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SizedBox.shrink(),
        ),
      );
      await tester.pump();
      expect(find.byType(HomeScreen), findsNothing);

      toggleCompleter.complete();
      await waitForAsync(tester);

      expect(container.read(dataVersionProvider), initialVersion + 1);
      expect(
        (await tester.runAsync(() => delayedRepo.getById('hf-1')))?.isFavorite,
        isTrue,
      );
    },
  );
}

class _DelayedCountMediaRepository extends MediaRepository {
  _DelayedCountMediaRepository(
    super.databaseHelper, {
    required this.countCompleter,
  });

  final Completer<int> countCompleter;

  @override
  Future<int> countEntries() => countCompleter.future;
}

class _DelayedFavoriteMediaRepository extends MediaRepository {
  _DelayedFavoriteMediaRepository(
    super.databaseHelper, {
    required this.toggleCompleter,
  });

  final Completer<void> toggleCompleter;

  @override
  Future<void> toggleFavorite(String id, bool isFavorite) async {
    await toggleCompleter.future;
    return super.toggleFavorite(id, isFavorite);
  }
}

class _FailingPosterStorageService extends PosterStorageService {
  _FailingPosterStorageService({
    required super.postersDirPath,
    required this.failFilename,
  });

  final String failFilename;

  @override
  Future<void> deleteFile(String? relativeFilename) async {
    if (relativeFilename == failFilename) {
      throw const FileSystemException('Simulated poster delete failure');
    }
    return super.deleteFile(relativeFilename);
  }
}
