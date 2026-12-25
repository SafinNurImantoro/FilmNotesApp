import 'dart:typed_data';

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
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is ResizeImage &&
              (w.image as ResizeImage).imageProvider is AssetImage &&
              ((w.image as ResizeImage).imageProvider as AssetImage)
                      .assetName ==
                  'assets/images/mascots/lumi_clapperboard.png',
        ),
        findsOneWidget,
      );
      // No 4 decorative pagination dots.
      final dotCircles = find.byWidgetPredicate((w) {
        if (w is! Container) return false;
        final d = w.decoration;
        return d is BoxDecoration &&
            d.shape == BoxShape.circle &&
            (w.constraints?.maxWidth ?? 0) <= 12;
      });
      expect(dotCircles, findsNothing);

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
      expect(find.text('Tags'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.byKey(const Key('shell_add_button')), findsOneWidget);
    });

    testWidgets('renders_without_overflow_at_360dp_and_2x_text_scale',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final prefs = await createPrefs();
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(prefs),
          child: MaterialApp(
            theme: AppTheme.light(),
            locale: const Locale('id'),
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FlutterQuillLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2.0)),
              child: child!,
            ),
            home: const WelcomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('MainShell', () {
    testWidgets(
        'switches between 4 tabs, keeps state, and shows >=48dp diamond add button',
        (tester) async {
      final prefs = await createPrefs({'onboarding_complete': true});
      var addCalls = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(prefs),
          child: MaterialApp(
            theme: AppTheme.light(),
            locale: const Locale('en'),
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FlutterQuillLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: MainShell(
              homeTab: const _StatefulCounterTab(label: 'Home Body'),
              statsTab: const Center(child: Text('Stats Body')),
              tagsTab: const Center(child: Text('Tags Body')),
              settingsTab: const Center(child: Text('Settings Body')),
              onAddEntry: () => addCalls++,
            ),
          ),
        ),
      );

      expect(find.byType(IndexedStack), findsOneWidget);
      expect(find.text('Home Body: 0'), findsOneWidget);

      final addFinder = find.byKey(const Key('shell_add_button'));
      expect(addFinder, findsOneWidget);
      final addSize = tester.getSize(addFinder);
      expect(addSize.width, greaterThanOrEqualTo(48));
      expect(addSize.height, greaterThanOrEqualTo(48));
      await tester.tap(addFinder);
      await tester.pump();
      expect(addCalls, 1);

      await tester.tap(find.text('Increment'));
      await tester.pump();
      expect(find.text('Home Body: 1'), findsOneWidget);

      await tester.tap(find.text('Stats'));
      await tester.pump();
      expect(find.text('Stats Body'), findsOneWidget);

      await tester.tap(find.text('Tags'));
      await tester.pump();
      expect(find.text('Tags Body'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await tester.pump();
      expect(find.text('Settings Body'), findsOneWidget);

      await tester.tap(find.text('Home'));
      await tester.pump();
      expect(find.text('Home Body: 1'), findsOneWidget);
    });

    testWidgets(
        'default tabs switch cleanly across 4 tabs without root back arrows',
        (tester) async {
      final prefs = await createPrefs({
        'onboarding_complete': true,
        'tutorial_completed': true,
      });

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
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
      expect(find.text('No entries yet'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);

      await tester.tap(find.text('Stats'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 1);
      expect(find.text('Not enough data yet'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);

      await tester.tap(find.text('Tags'));
      await waitForHomeDb(tester);
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 2);
      expect(find.text('Action'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);

      await tester.tap(find.text('Settings'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
      expect(find.text('About'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
    });

    testWidgets('shell bar renders without overflow at 360dp and 2.0x scale',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final prefs = await createPrefs({'onboarding_complete': true});
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(prefs),
          child: MaterialApp(
            theme: AppTheme.light(),
            locale: const Locale('en'),
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FlutterQuillLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2.0)),
              child: child!,
            ),
            home: const MainShell(
              homeTab: SizedBox.shrink(),
              statsTab: SizedBox.shrink(),
              tagsTab: SizedBox.shrink(),
              settingsTab: SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('clears imageCache when OS signals memory pressure',
        (tester) async {
      final prefs = await createPrefs({'onboarding_complete': true});
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(prefs),
          child: MaterialApp(
            theme: AppTheme.light(),
            locale: const Locale('en'),
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FlutterQuillLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const MainShell(
              homeTab: SizedBox.shrink(),
              statsTab: SizedBox.shrink(),
              tagsTab: SizedBox.shrink(),
              settingsTab: SizedBox.shrink(),
            ),
          ),
        ),
      );

      final imageCache = PaintingBinding.instance.imageCache;
      final provider = MemoryImage(
        // 1x1 transparent PNG.
        Uint8List.fromList(<int>[
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
          0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
          0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
          0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
          0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
          0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
          0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
          0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
          0x42, 0x60, 0x82,
        ]),
      );
      final completer = provider.resolve(ImageConfiguration.empty);
      final listener = ImageStreamListener((_, _) {});
      completer.addListener(listener);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      expect(imageCache.currentSize, greaterThan(0));

      tester.binding.handleMemoryPressure();
      await tester.pump();
      expect(imageCache.currentSize, 0);
      completer.removeListener(listener);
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
