import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scenema/core/providers/app_providers.dart';
import 'package:scenema/core/theme/app_theme.dart';
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/storage/poster_storage_service.dart';
import 'package:scenema/features/home/home_providers.dart';
import 'package:scenema/features/home/home_screen.dart';
import 'package:scenema/features/home/widgets/poster_card.dart';
import 'package:scenema/features/settings/settings_screen.dart';
import 'package:scenema/features/shell/main_shell.dart';
import 'package:scenema/features/stats/stats_screen.dart';
import 'package:scenema/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<({
    SharedPreferences prefs,
    DatabaseHelper dbHelper,
    List<Override> overrides,
  })> buildHarness({
    Map<String, Object> prefsValues = const <String, Object>{
      'onboarding_complete': true,
    },
  }) async {
    SharedPreferences.setMockInitialValues(prefsValues);
    final prefs = await SharedPreferences.getInstance();
    final dbHelper = DatabaseHelper(
      dbPath: inMemoryDatabasePath,
      databaseFactory: databaseFactoryFfi,
    );
    return (
      prefs: prefs,
      dbHelper: dbHelper,
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseHelperProvider.overrideWithValue(dbHelper),
        posterStorageServiceProvider.overrideWithValue(
          PosterStorageService(postersDirPath: 'build/test_posters'),
        ),
        appVersionProvider.overrideWith((ref) async => '1.1.0'),
      ],
    );
  }

  Widget wrapShell(
    List<Override> overrides, {
    Locale locale = const Locale('id'),
    ThemeData? theme,
    TextScaler? textScaler,
  }) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        locale: locale,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          ...AppLocalizations.localizationsDelegates,
          FlutterQuillLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: textScaler == null
            ? null
            : (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: textScaler),
                child: child!,
              ),
        home: const MainShell(),
      ),
    );
  }

  Future<void> waitForDb(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      final homeFinder = find.byType(HomeScreen);
      if (homeFinder.evaluate().isNotEmpty) {
        final container = ProviderScope.containerOf(tester.element(homeFinder));
        if (!container.read(filteredEntriesProvider).isLoading &&
            !container.read(allTagsProvider).isLoading &&
            !container.read(statsSummaryProvider(12)).isLoading) {
          break;
        }
      }
    }
    await tester.pumpAndSettle();
  }

  bool hasMascotAsset(String assetPath) {
    return find
        .byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is ResizeImage &&
              (w.image as ResizeImage).imageProvider is AssetImage &&
              ((w.image as ResizeImage).imageProvider as AssetImage)
                      .assetName ==
                  assetPath,
        )
        .evaluate()
        .isNotEmpty;
  }

  testWidgets(
    'auto_shows_4_step_spotlight_tour_with_lumi_mascots_and_persists_completion',
    (tester) async {
      final harness = await buildHarness();
      addTearDown(harness.dbHelper.close);

      await tester.pumpWidget(wrapShell(harness.overrides));
      await waitForDb(tester);

      // Step 1/4: Add button + lumi_clapperboard
      expect(find.byKey(const Key('tutorial_overlay')), findsOneWidget);
      expect(find.text('1/4'), findsOneWidget);
      expect(find.text('Tambah Film & Series'), findsOneWidget);
      expect(hasMascotAsset('assets/images/mascots/lumi_clapperboard.png'), isTrue);

      await tester.tap(find.byKey(const Key('tutorial_next_button')));
      await tester.pumpAndSettle();

      // Step 2/4: Filter & Upcoming + lumi_search
      expect(find.text('2/4'), findsOneWidget);
      expect(find.text('Filter & Segera Tayang'), findsOneWidget);
      expect(hasMascotAsset('assets/images/mascots/lumi_search.png'), isTrue);

      await tester.tap(find.byKey(const Key('tutorial_next_button')));
      await tester.pumpAndSettle();

      // Step 3/4: Status icons & long-press tips + lumi_tips + 4 StatusIconBadge
      expect(find.text('3/4'), findsOneWidget);
      expect(find.text('Status & Aksi Cepat Poster'), findsOneWidget);
      expect(hasMascotAsset('assets/images/mascots/lumi_tips.png'), isTrue);
      expect(
        find.descendant(
          of: find.byKey(const Key('tutorial_overlay')),
          matching: find.byType(StatusIconBadge),
        ),
        findsNWidgets(4),
      );

      // Back button returns to Step 2/4.
      await tester.tap(find.byKey(const Key('tutorial_back_button')));
      await tester.pumpAndSettle();
      expect(find.text('2/4'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tutorial_next_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tutorial_next_button')));
      await tester.pumpAndSettle();

      // Step 4/4: Bottom tabs + lumi_notes
      expect(find.text('4/4'), findsOneWidget);
      expect(find.text('Statistik, Tag & Pengaturan'), findsOneWidget);
      expect(hasMascotAsset('assets/images/mascots/lumi_notes.png'), isTrue);

      await tester.tap(find.byKey(const Key('tutorial_next_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tutorial_overlay')), findsNothing);
      expect(harness.prefs.getBool('tutorial_completed'), isTrue);
    },
  );

  testWidgets(
    'skip_dismisses_tour_and_settings_replay_restarts_from_step_1_on_home',
    (tester) async {
      final harness = await buildHarness();
      addTearDown(harness.dbHelper.close);

      await tester.pumpWidget(wrapShell(harness.overrides));
      await waitForDb(tester);

      expect(find.byKey(const Key('tutorial_overlay')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tutorial_skip_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tutorial_overlay')), findsNothing);
      expect(harness.prefs.getBool('tutorial_completed'), isTrue);

      // Navigate to Settings and tap Replay Tutorial.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);

      final replayTile = find.byKey(const Key('settings_replay_tutorial'));
      await tester.ensureVisible(replayTile);
      await tester.tap(replayTile);
      await tester.pumpAndSettle();

      // Switches back to Home tab (index 0) and restarts overlay at 1/4.
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
      expect(find.byKey(const Key('tutorial_overlay')), findsOneWidget);
      expect(find.text('1/4'), findsOneWidget);
    },
  );

  testWidgets(
    'tutorial_does_not_auto_show_when_already_completed',
    (tester) async {
      final harness = await buildHarness(
        prefsValues: const <String, Object>{
          'onboarding_complete': true,
          'tutorial_completed': true,
        },
      );
      addTearDown(harness.dbHelper.close);

      await tester.pumpWidget(wrapShell(harness.overrides));
      await waitForDb(tester);

      expect(find.byKey(const Key('tutorial_overlay')), findsNothing);
    },
  );

  testWidgets(
    'tutorial_renders_without_overflow_at_360dp_and_2x_scale_in_dark_and_en',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(() {
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
      });

      final harness = await buildHarness();
      addTearDown(harness.dbHelper.close);

      await tester.pumpWidget(
        wrapShell(
          harness.overrides,
          locale: const Locale('en'),
          theme: AppTheme.dark(),
          textScaler: const TextScaler.linear(2.0),
        ),
      );
      await waitForDb(tester);

      for (var step = 1; step <= 4; step++) {
        expect(find.text('$step/4'), findsOneWidget);
        expect(tester.takeException(), isNull);
        final nextBtn = find.byKey(const Key('tutorial_next_button'));
        await tester.ensureVisible(nextBtn);
        await tester.tap(nextBtn);
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const Key('tutorial_overlay')), findsNothing);
    },
  );
}
