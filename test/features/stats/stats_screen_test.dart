import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scenema/core/providers/app_providers.dart';
import 'package:scenema/core/theme/app_theme.dart';
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/db/models/media_entry.dart';
import 'package:scenema/data/db/repositories/media_repository.dart';
import 'package:scenema/data/db/repositories/stats_repository.dart';
import 'package:scenema/data/db/repositories/tag_repository.dart';
import 'package:scenema/data/storage/poster_storage_service.dart';
import 'package:scenema/features/stats/stats_screen.dart';
import 'package:scenema/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<SharedPreferences> createPrefs() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    return SharedPreferences.getInstance();
  }

  Future<void> waitForStats(
    WidgetTester tester, {
    int months = 12,
  }) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      final finder = find.byType(StatsScreen);
      if (finder.evaluate().isNotEmpty) {
        final container = ProviderScope.containerOf(tester.element(finder));
        if (!container.read(statsSummaryProvider(months)).isLoading) {
          break;
        }
      }
    }
    await tester.pumpAndSettle();
  }

  Future<({DatabaseHelper dbHelper, List<Override> overrides})>
      buildHarness({DateTime? fixedNow}) async {
    final prefs = await createPrefs();
    final dbHelper = DatabaseHelper(
      dbPath: inMemoryDatabasePath,
      databaseFactory: databaseFactoryFfi,
    );
    DateTime nowFn() => fixedNow ?? DateTime(2026, 3, 15);
    return (
      dbHelper: dbHelper,
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseHelperProvider.overrideWithValue(dbHelper),
        posterStorageServiceProvider.overrideWithValue(
          PosterStorageService(postersDirPath: 'build/test_posters'),
        ),
        statsRepositoryProvider.overrideWithValue(
          StatsRepository(dbHelper, now: nowFn),
        ),
      ],
    );
  }

  Widget buildApp({required List<Override> overrides}) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: AppTheme.dark(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const StatsScreen(),
      ),
    );
  }

  testWidgets('stats_screen_renders_empty_state_and_chart_with_data',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final emptyHarness = await buildHarness();
    addTearDown(emptyHarness.dbHelper.close);

    await tester.pumpWidget(buildApp(overrides: emptyHarness.overrides));
    await waitForStats(tester);

    expect(find.text('Not enough data yet'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is ResizeImage &&
            (w.image as ResizeImage).imageProvider is AssetImage &&
            ((w.image as ResizeImage).imageProvider as AssetImage).assetName ==
                'assets/images/mascots/lumi_star.png',
      ),
      findsOneWidget,
    );
    expect(find.byType(BackButton), findsNothing);
    expect(find.byType(BarChart), findsNothing);
    expect(find.byType(PieChart), findsNothing);

    final mediaRepo = MediaRepository(emptyHarness.dbHelper);
    final tagRepo = TagRepository(emptyHarness.dbHelper);

    await tester.runAsync(() async {
      final sciFi = await tagRepo.getOrCreateTag('Sci-Fi');
      final drama = await tagRepo.getOrCreateTag('Drama');
      final nowMs = DateTime(2026, 3, 15).millisecondsSinceEpoch;
      await mediaRepo.upsertEntry(
        MediaEntry(
          id: 'e1',
          mediaType: MediaType.movie,
          title: 'Interstellar',
          watchStatus: WatchStatus.watched,
          userRating: 9.0,
          isFavorite: true,
          watchedDate: '2026-03-01',
          notesPlainText: 'Incredible score',
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
        tagIds: <int>[sciFi.id, drama.id],
      );
      await mediaRepo.upsertEntry(
        MediaEntry(
          id: 'e2',
          mediaType: MediaType.series,
          title: 'Dark',
          watchStatus: WatchStatus.watched,
          userRating: 8.0,
          isFavorite: false,
          watchedDate: '2026-01-12',
          notesPlainText: '\n',
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
        tagIds: <int>[sciFi.id],
      );
      await mediaRepo.upsertEntry(
        MediaEntry(
          id: 'e3',
          mediaType: MediaType.movie,
          title: 'Queued Film',
          watchStatus: WatchStatus.wantToWatch,
          isFavorite: true,
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
      await mediaRepo.upsertEntry(
        MediaEntry(
          id: 'e4',
          mediaType: MediaType.movie,
          title: 'Future Film',
          watchStatus: WatchStatus.upcoming,
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
    });

    final container = ProviderScope.containerOf(
      tester.element(find.byType(StatsScreen)),
    );
    bumpDataVersion(container);
    await waitForStats(tester);

    expect(find.text('Not enough data yet'), findsNothing);
    expect(find.text('Total Watched'), findsOneWidget);
    expect(find.text('1 Movies • 1 Series'), findsOneWidget);
    expect(find.text('Average Rating'), findsOneWidget);
    expect(find.text('8.5'), findsOneWidget);
    expect(find.text('Status Distribution'), findsOneWidget);
    expect(find.byType(PieChart), findsOneWidget);
    final pieChart = tester.widget<PieChart>(find.byType(PieChart));
    expect(pieChart.data.sections.length, 4);
    expect(find.textContaining('Upcoming'), findsOneWidget);
    expect(find.text('Top 5 Genres / Tags'), findsOneWidget);
    expect(
      find.text('Based on all entries (no watched entries yet)'),
      findsNothing,
    );
    expect(find.text('Sci-Fi'), findsOneWidget);
    expect(find.text('Monthly Activity'), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);
    final initialBarChart = tester.widget<BarChart>(find.byType(BarChart));
    expect(
      initialBarChart.data.barGroups.first.barRods.first.backDrawRodData.show,
      isTrue,
    );

    await tester.ensureVisible(find.text('12M'));
    final scrollable = find.byType(Scrollable).first;
    final scrollOffsetBefore =
        tester.state<ScrollableState>(scrollable).position.pixels;
    await tester.tap(find.text('12M'));
    await tester.pump();
    // Instant in-memory slice: never replaces the scroll view with a spinner
    // and never resets scroll position.
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(BarChart), findsOneWidget);
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      scrollOffsetBefore,
    );
    await tester.pumpAndSettle();

    final chart = tester.widget<BarChart>(find.byType(BarChart));
    expect(chart.data.barGroups.length, 12);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('6M'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      tester.widget<BarChart>(find.byType(BarChart)).data.barGroups.length,
      6,
    );
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      scrollOffsetBefore,
    );
  });

  testWidgets('stats_screen_shows_fallback_caption_when_zero_watched',
      (tester) async {
    final harness = await buildHarness();
    addTearDown(harness.dbHelper.close);

    final mediaRepo = MediaRepository(harness.dbHelper);
    final tagRepo = TagRepository(harness.dbHelper);
    final nowMs = DateTime(2026, 3, 15).millisecondsSinceEpoch;

    await tester.runAsync(() async {
      final anime = await tagRepo.getOrCreateTag('Anime');
      await mediaRepo.upsertEntry(
        MediaEntry(
          id: 'w0',
          mediaType: MediaType.series,
          title: 'Frieren',
          watchStatus: WatchStatus.watching,
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
        tagIds: <int>[anime.id],
      );
    });

    await tester.pumpWidget(buildApp(overrides: harness.overrides));
    await waitForStats(tester);

    expect(
      find.text('Based on all entries (no watched entries yet)'),
      findsOneWidget,
    );
    expect(find.text('Anime'), findsOneWidget);
    expect(find.text('No watched activity in this period'), findsOneWidget);
  });

  testWidgets('stats_screen_renders_indonesian_short_month_labels',
      (tester) async {
    final harness = await buildHarness(fixedNow: DateTime(2026, 1, 15));
    addTearDown(harness.dbHelper.close);

    final mediaRepo = MediaRepository(harness.dbHelper);
    final nowMs = DateTime(2026, 1, 15).millisecondsSinceEpoch;
    await tester.runAsync(() async {
      await mediaRepo.upsertEntry(
        MediaEntry(
          id: 'id-oct',
          mediaType: MediaType.movie,
          title: 'Film Okt',
          watchStatus: WatchStatus.watched,
          watchedDate: '2025-10-10',
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
      await mediaRepo.upsertEntry(
        MediaEntry(
          id: 'id-dec',
          mediaType: MediaType.movie,
          title: 'Film Des',
          watchStatus: WatchStatus.watched,
          watchedDate: '2025-12-20',
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        child: MaterialApp(
          theme: AppTheme.dark(),
          locale: const Locale('id'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const StatsScreen(),
        ),
      ),
    );
    await waitForStats(tester);

    expect(find.text('Agu'), findsOneWidget);
    expect(find.text('Okt'), findsOneWidget);
    expect(find.text('Des'), findsOneWidget);
    expect(find.text('Aug'), findsNothing);
    expect(find.text('Oct'), findsNothing);
    expect(find.text('Dec'), findsNothing);
  });

  testWidgets('stats_screen_renders_without_overflow_at_360dp_and_2x_scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final harness = await buildHarness();
    addTearDown(harness.dbHelper.close);
    final mediaRepo = MediaRepository(harness.dbHelper);
    final tagRepo = TagRepository(harness.dbHelper);
    final nowMs = DateTime(2026, 3, 15).millisecondsSinceEpoch;

    await tester.runAsync(() async {
      final sciFi = await tagRepo.getOrCreateTag('Sci-Fi');
      await mediaRepo.upsertEntry(
        MediaEntry(
          id: 'sc1',
          mediaType: MediaType.movie,
          title: 'Arrival',
          watchStatus: WatchStatus.watched,
          userRating: 9.0,
          watchedDate: '2026-03-01',
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
        tagIds: <int>[sciFi.id],
      );
      await mediaRepo.upsertEntry(
        MediaEntry(
          id: 'sc2',
          mediaType: MediaType.series,
          title: 'Upcoming Show',
          watchStatus: WatchStatus.upcoming,
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('id'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
          home: const StatsScreen(),
        ),
      ),
    );
    await waitForStats(tester);

    expect(find.byType(PieChart), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
