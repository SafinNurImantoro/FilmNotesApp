import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scenema/core/providers/app_providers.dart';
import 'package:scenema/core/theme/app_theme.dart';
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/db/repositories/media_repository.dart';
import 'package:scenema/data/db/repositories/tag_repository.dart';
import 'package:scenema/data/storage/poster_storage_service.dart';
import 'package:scenema/features/home/home_providers.dart';
import 'package:scenema/features/home/home_screen.dart';
import 'package:scenema/features/onboarding/welcome_screen.dart';
import 'package:scenema/features/shell/main_shell.dart';
import 'package:scenema/features/stats/stats_screen.dart';
import 'package:scenema/l10n/app_localizations.dart';
import 'package:scenema/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<SharedPreferences> createPrefs([
    Map<String, Object> initialValues = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(initialValues);
    return SharedPreferences.getInstance();
  }

  Future<void> waitForHomeDb(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      final homeFinder = find.byType(HomeScreen);
      if (homeFinder.evaluate().isNotEmpty) {
        final container = ProviderScope.containerOf(tester.element(homeFinder));
        final entriesReady = !container.read(filteredEntriesProvider).isLoading;
        final tagsReady = !container.read(allTagsProvider).isLoading;
        final statsReady = !container.read(statsSummaryProvider(12)).isLoading;
        if (entriesReady && tagsReady && statsReady) {
          break;
        }
      }
    }
    await tester.pumpAndSettle();
  }

  List<Override> buildTestOverrides(SharedPreferences prefs) {
    final dbHelper = DatabaseHelper(
      dbPath: inMemoryDatabasePath,
      databaseFactory: databaseFactoryFfi,
    );
    final posterStorage = PosterStorageService(
      postersDirPath: 'build/test_posters',
    );
    return [
      sharedPreferencesProvider.overrideWithValue(prefs),
      databaseHelperProvider.overrideWithValue(dbHelper),
      posterStorageServiceProvider.overrideWithValue(posterStorage),
    ];
  }

  group('Core Providers', () {
    test('unoverridden environment providers throw UnimplementedError', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        () => container.read(sharedPreferencesProvider),
        throwsA(
          isA<ProviderException>().having(
            (e) => e.exception,
            'exception',
            isA<UnimplementedError>(),
          ),
        ),
      );
      expect(
        () => container.read(databaseHelperProvider),
        throwsA(
          isA<ProviderException>().having(
            (e) => e.exception,
            'exception',
            isA<UnimplementedError>(),
          ),
        ),
      );
      expect(
        () => container.read(posterStorageServiceProvider),
        throwsA(
          isA<ProviderException>().having(
            (e) => e.exception,
            'exception',
            isA<UnimplementedError>(),
          ),
        ),
      );
    });

    test('repository providers and dataVersionProvider resolve cleanly', () async {
      final prefs = await createPrefs();
      final container = ProviderContainer(
        overrides: buildTestOverrides(prefs),
      );
      addTearDown(container.dispose);

      expect(container.read(mediaRepositoryProvider), isA<MediaRepository>());
      expect(container.read(tagRepositoryProvider), isA<TagRepository>());
      expect(container.read(dataVersionProvider), 0);

      container.read(dataVersionProvider.notifier).state++;
      expect(container.read(dataVersionProvider), 1);
    });

    test('LocaleOverrideNotifier persists null, id, and en in SharedPreferences',
        () async {
      final initialPrefs = await createPrefs();
      final container = ProviderContainer(
        overrides: buildTestOverrides(initialPrefs),
      );
      expect(container.read(localeOverrideProvider), isNull);

      await container
          .read(localeOverrideProvider.notifier)
          .setLocale(const Locale('id'));
      expect(container.read(localeOverrideProvider), const Locale('id'));
      expect(initialPrefs.getString('locale_override'), 'id');

      await container
          .read(localeOverrideProvider.notifier)
          .setLocale(const Locale('en'));
      expect(container.read(localeOverrideProvider), const Locale('en'));
      expect(initialPrefs.getString('locale_override'), 'en');

      await container.read(localeOverrideProvider.notifier).setLocale(null);
      expect(container.read(localeOverrideProvider), isNull);
      expect(initialPrefs.getString('locale_override'), isNull);
      container.dispose();

      final preloadedPrefs = await createPrefs({'locale_override': 'id'});
      final reloadedContainer = ProviderContainer(
        overrides: buildTestOverrides(preloadedPrefs),
      );
      addTearDown(reloadedContainer.dispose);
      expect(
        reloadedContainer.read(localeOverrideProvider),
        const Locale('id'),
      );
    });
  });

  group('WelcomeScreen', () {
    testWidgets('renders_scenema_branding_and_two_action_buttons',
        (tester) async {
      final prefs = await createPrefs();

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(prefs),
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('en'),
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FlutterQuillLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const WelcomeScreen(),
          ),
        ),
      );

      expect(find.text('SCENEMA.'), findsOneWidget);
      expect(
        find.text('Your Personal Cinema Journal — Watch. Write. Remember.'),
        findsOneWidget,
      );
      expect(find.text('Get Started (No Account)'), findsOneWidget);
      expect(find.text('Connect Google Drive'), findsOneWidget);

      await tester.tap(find.text('Connect Google Drive'));
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);

      var driveHookCalled = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(prefs),
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('id'),
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FlutterQuillLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: WelcomeScreen(
              onConnectDrive: () => driveHookCalled = true,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('SCENEMA.'), findsOneWidget);
      expect(
        find.text('Your Personal Cinema Journal — Watch. Write. Remember.'),
        findsOneWidget,
      );
      expect(find.text('Mulai Sekarang (Tanpa Akun)'), findsOneWidget);
      expect(find.text('Hubungkan Google Drive'), findsOneWidget);

      await tester.tap(find.text('Hubungkan Google Drive'));
      await tester.pump();
      expect(driveHookCalled, isTrue);
    });

    testWidgets(
        'tapping_start_without_account_marks_onboarding_done_and_opens_main_shell',
        (tester) async {
      final prefs = await createPrefs();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...buildTestOverrides(prefs),
            localeOverrideProvider.overrideWith(
              (ref) => LocaleOverrideNotifier(prefs)..setLocale(const Locale('en')),
            ),
          ],
          child: const ScenemaApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(MainShell), findsNothing);

      final element = tester.element(find.byType(WelcomeScreen));
      final container = ProviderScope.containerOf(element);
      expect(container.read(onboardingCompleteProvider), isFalse);

      await tester.tap(find.text('Get Started (No Account)'));
      await waitForHomeDb(tester);

      expect(container.read(onboardingCompleteProvider), isTrue);
      expect(prefs.getBool('onboarding_complete'), isTrue);
      expect(find.byType(MainShell), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Stats'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
    });
  });

  group('MainShell', () {
    testWidgets('switches between 3 tabs and preserves tab state with IndexedStack',
        (tester) async {
      final prefs = await createPrefs({'onboarding_complete': true});

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(prefs),
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('en'),
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FlutterQuillLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const MainShell(
              homeTab: _StatefulCounterTab(label: 'Home Body'),
              statsTab: Center(child: Text('Stats Body')),
              settingsTab: Center(child: Text('Settings Body')),
            ),
          ),
        ),
      );

      expect(find.byType(IndexedStack), findsOneWidget);
      expect(find.text('Home Body: 0'), findsOneWidget);

      await tester.tap(find.text('Increment'));
      await tester.pump();
      expect(find.text('Home Body: 1'), findsOneWidget);

      await tester.tap(find.text('Stats'));
      await tester.pump();
      expect(find.text('Stats Body'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await tester.pump();
      expect(find.text('Settings Body'), findsOneWidget);

      await tester.tap(find.text('Home'));
      await tester.pump();
      expect(find.text('Home Body: 1'), findsOneWidget);
    });

    testWidgets('default placeholders render and switch cleanly across 3 tabs',
        (tester) async {
      final prefs = await createPrefs({'onboarding_complete': true});

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...buildTestOverrides(prefs),
            localeOverrideProvider.overrideWith(
              (ref) =>
                  LocaleOverrideNotifier(prefs)..setLocale(const Locale('en')),
            ),
          ],
          child: const ScenemaApp(),
        ),
      );
      await waitForHomeDb(tester);

      expect(find.byType(MainShell), findsOneWidget);
      final navBorderBox = tester.widget<DecoratedBox>(
        find.ancestor(
          of: find.byType(NavigationBar),
          matching: find.byType(DecoratedBox),
        ).first,
      );
      expect(navBorderBox.position, DecorationPosition.foreground);
      expect(
        navBorderBox.decoration,
        BoxDecoration(
          border: Border(top: BorderSide(color: ScenemaColors.light().border)),
        ),
      );
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
      expect(find.text('No entries yet'), findsOneWidget);

      await tester.tap(find.text('Stats'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 1);
      expect(find.text('Not enough data yet'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 2);
      expect(find.text('About'), findsOneWidget);
    });
  });
}

class _StatefulCounterTab extends StatefulWidget {
  const _StatefulCounterTab({required this.label});

  final String label;

  @override
  State<_StatefulCounterTab> createState() => _StatefulCounterTabState();
}

class _StatefulCounterTabState extends State<_StatefulCounterTab> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${widget.label}: $_count'),
          ElevatedButton(
            onPressed: () => setState(() => _count++),
            child: const Text('Increment'),
          ),
        ],
      ),
    );
  }
}
