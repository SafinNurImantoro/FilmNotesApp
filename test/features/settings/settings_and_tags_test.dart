import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scenema/core/providers/app_providers.dart';
import 'package:scenema/core/theme/app_theme.dart';
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/db/models/tag.dart';
import 'package:scenema/data/db/repositories/tag_repository.dart';
import 'package:scenema/data/storage/poster_storage_service.dart';
import 'package:scenema/features/home/home_providers.dart';
import 'package:scenema/features/settings/manage_tags_screen.dart';
import 'package:scenema/features/settings/settings_screen.dart';
import 'package:scenema/features/stats/stats_screen.dart';
import 'package:scenema/l10n/app_localizations.dart';
import 'package:scenema/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<({
    SharedPreferences prefs,
    DatabaseHelper dbHelper,
    List<Override> overrides,
  })> buildHarness({Map<String, Object> prefsValues = const {}}) async {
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
        appVersionProvider.overrideWith((ref) async => '1.0.0'),
      ],
    );
  }

  Future<void> waitForTags(
    WidgetTester tester, {
    int? expectedVersion,
  }) async {
    for (var i = 0; i < 60; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      final finder = find.byType(ManageTagsScreen);
      if (finder.evaluate().isNotEmpty) {
        final container = ProviderScope.containerOf(tester.element(finder));
        final versionOk = expectedVersion == null ||
            container.read(dataVersionProvider) >= expectedVersion;
        final dialogClosed = find.byType(AlertDialog).evaluate().isEmpty;
        if (versionOk &&
            dialogClosed &&
            !container.read(allTagsProvider).isLoading) {
          break;
        }
      }
    }
    await tester.pumpAndSettle();
  }

  Future<void> waitForShellDb(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      final finder = find.byType(SettingsScreen);
      if (finder.evaluate().isNotEmpty) {
        final container = ProviderScope.containerOf(tester.element(finder));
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

  Future<void> scrollToTag(WidgetTester tester, Finder target) async {
    final scrollable = find.byType(Scrollable).first;
    final state = tester.state<ScrollableState>(scrollable);
    state.position.jumpTo(0);
    await tester.pump();
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
  }

  Widget wrapHome(Widget home, List<Override> overrides) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: AppTheme.dark(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    );
  }

  testWidgets(
      'settings_screen_renders_backup_shells_language_manage_tags_and_verbatim_tmdb_attribution',
      (tester) async {
    final harness = await buildHarness();
    addTearDown(harness.dbHelper.close);

    var connectTapped = false;
    var exportTapped = false;
    var importTapped = false;

    await tester.pumpWidget(
      wrapHome(
        SettingsScreen(
          onConnectDrive: () => connectTapped = true,
          onExportZip: () => exportTapped = true,
          onImportZip: () => importTapped = true,
        ),
        harness.overrides,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Google Drive Backup'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is ResizeImage &&
            (w.image as ResizeImage).imageProvider is AssetImage &&
            ((w.image as ResizeImage).imageProvider as AssetImage).assetName ==
                'assets/images/mascots/lumi_clapperboard.png',
      ),
      findsOneWidget,
    );
    expect(find.text('Not connected'), findsOneWidget);
    expect(find.text('Auto-Backup'), findsOneWidget);
    expect(find.text('Wi-Fi Only'), findsOneWidget);
    expect(find.text('Backup Now'), findsOneWidget);
    expect(find.text('Restore from Google Drive'), findsOneWidget);
    expect(find.text('Local Backup (Offline)'), findsOneWidget);
    expect(find.text('Export Backup (.zip)'), findsOneWidget);
    expect(find.text('Import Backup (.zip)'), findsOneWidget);
    expect(find.text('Manage Tags'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('About'), findsOneWidget);
    expect(find.text('Scenema'), findsOneWidget);
    expect(find.text('Version 1.0.0'), findsOneWidget);
    expect(
      find.text(
        'This product uses the TMDB API but is not endorsed or certified by TMDB.',
      ),
      findsOneWidget,
    );

    final backupNowButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Backup Now'),
    );
    expect(backupNowButton.onPressed, isNull);

    final restoreButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Restore from Google Drive'),
    );
    expect(restoreButton.onPressed, isNull);

    await tester.tap(find.text('Connect Account'));
    await tester.pump();
    expect(connectTapped, isTrue);

    await tester.ensureVisible(find.text('Export Backup (.zip)'));
    await tester.tap(find.text('Export Backup (.zip)'));
    await tester.pump();
    expect(exportTapped, isTrue);

    await tester.ensureVisible(find.text('Import Backup (.zip)'));
    await tester.tap(find.text('Import Backup (.zip)'));
    await tester.pump();
    expect(importTapped, isTrue);

    final autoSwitch = find.widgetWithText(SwitchListTile, 'Auto-Backup');
    await tester.ensureVisible(autoSwitch);
    await tester.tap(autoSwitch);
    await tester.pumpAndSettle();
    expect(harness.prefs.getBool('drive_auto_backup'), isFalse);

    final wifiSwitch = find.widgetWithText(SwitchListTile, 'Wi-Fi Only');
    await tester.ensureVisible(wifiSwitch);
    await tester.tap(wifiSwitch);
    await tester.pumpAndSettle();
    expect(harness.prefs.getBool('drive_wifi_only'), isFalse);

    // Without callbacks, backup actions show a non-blocking SnackBar.
    await tester.pumpWidget(
      wrapHome(const SettingsScreen(), harness.overrides),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect Account'));
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('settings_language_selector_updates_locale_override_and_persists',
      (tester) async {
    final harness = await buildHarness(
      prefsValues: <String, Object>{
        'onboarding_complete': true,
        'tutorial_completed': true,
      },
    );
    addTearDown(harness.dbHelper.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          ...harness.overrides,
          localeOverrideProvider.overrideWith(
            (ref) =>
                LocaleOverrideNotifier(harness.prefs)..setLocale(const Locale('en')),
          ),
        ],
        child: const ScenemaApp(),
      ),
    );
    await waitForShellDb(tester);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsScreen)),
    );

    await tester.ensureVisible(find.text('Bahasa Indonesia'));
    await tester.tap(find.text('Bahasa Indonesia'));
    await tester.pumpAndSettle();
    expect(container.read(localeOverrideProvider), const Locale('id'));
    expect(harness.prefs.getString('locale_override'), 'id');
    expect(find.text('Kelola Tag'), findsOneWidget);

    // Switch back to Follow Device using Indonesian label inside language list.
    final followDeviceLangTile = find.descendant(
      of: find.byType(ListTile),
      matching: find.text('Ikuti Perangkat'),
    );
    await tester.ensureVisible(followDeviceLangTile);
    await tester.tap(followDeviceLangTile);
    await tester.pumpAndSettle();
    expect(container.read(localeOverrideProvider), isNull);
    expect(harness.prefs.getString('locale_override'), isNull);

    await tester.ensureVisible(find.text('English'));
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(container.read(localeOverrideProvider), const Locale('en'));
    expect(harness.prefs.getString('locale_override'), 'en');
    expect(find.text('Manage Tags'), findsOneWidget);
  });

  testWidgets(
      'manage_tags_screen_adds_renames_and_deletes_default_and_custom_tags_and_clears_active_home_filter',
      (tester) async {
    final harness = await buildHarness();
    addTearDown(harness.dbHelper.close);

    await tester.pumpWidget(
      wrapHome(const ManageTagsScreen(), harness.overrides),
    );
    await waitForTags(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ManageTagsScreen)),
    );
    expect(find.text('Action'), findsOneWidget);
    expect(find.text('Default'), findsWidgets);

    // Reject blank and case-insensitive duplicate when adding.
    await tester.tap(find.byTooltip('Add Tag'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Tag name cannot be empty.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'action');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('A tag with this name already exists.'), findsOneWidget);

    // Add valid custom tag.
    await tester.enterText(find.byType(TextField), '  Noir  ');
    await tester.tap(find.text('Save'));
    await waitForTags(tester, expectedVersion: 1);
    await scrollToTag(tester, find.text('Noir'));
    expect(find.text('Noir'), findsOneWidget);
    expect(container.read(dataVersionProvider), 1);

    // Rename custom tag: reject collision with another tag, allow casing change of self.
    await tester.tap(find.byKey(const ValueKey<String>('rename-tag-Noir')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ACTION');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('A tag with this name already exists.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'NOIR');
    await tester.tap(find.text('Save'));
    await waitForTags(tester, expectedVersion: 2);
    await scrollToTag(tester, find.text('NOIR'));
    expect(find.text('NOIR'), findsOneWidget);
    expect(container.read(dataVersionProvider), 2);

    await tester.tap(find.byKey(const ValueKey<String>('rename-tag-NOIR')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Neo-Noir');
    await tester.tap(find.text('Save'));
    await waitForTags(tester, expectedVersion: 3);
    await scrollToTag(tester, find.text('Neo-Noir'));
    expect(find.text('Neo-Noir'), findsOneWidget);
    expect(container.read(dataVersionProvider), 3);

    // Rename a seeded default tag.
    await scrollToTag(
      tester,
      find.byKey(const ValueKey<String>('rename-tag-Action')),
    );
    await tester.tap(find.byKey(const ValueKey<String>('rename-tag-Action')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Action+');
    await tester.tap(find.text('Save'));
    await waitForTags(tester, expectedVersion: 4);
    await scrollToTag(tester, find.text('Action+'));
    expect(find.text('Action+'), findsOneWidget);
    expect(container.read(dataVersionProvider), 4);

    // Select the renamed default tag as active Home filter, then delete it.
    final tags = container.read(allTagsProvider).value!;
    final actionTag = tags.firstWhere((t) => t.name == 'Action+');
    container.read(entryFilterProvider.notifier).selectTag(actionTag.id);
    expect(container.read(entryFilterProvider).tagId, actionTag.id);

    await tester.tap(find.byKey(const ValueKey<String>('delete-tag-Action+')));
    await tester.pumpAndSettle();
    expect(find.text('Delete Tag?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await waitForTags(tester, expectedVersion: 5);

    expect(find.text('Action+'), findsNothing);
    expect(container.read(entryFilterProvider).tagId, isNull);
    expect(container.read(dataVersionProvider), 5);

    // Delete the custom tag too.
    await scrollToTag(
      tester,
      find.byKey(const ValueKey<String>('delete-tag-Neo-Noir')),
    );
    await tester.tap(find.byKey(const ValueKey<String>('delete-tag-Neo-Noir')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await waitForTags(tester, expectedVersion: 6);
    expect(find.text('Neo-Noir'), findsNothing);
    expect(container.read(dataVersionProvider), 6);
  });

  testWidgets('manage_tags_disables_add_button_while_loading', (tester) async {
    final harness = await buildHarness();
    addTearDown(harness.dbHelper.close);
    final loadCompleter = Completer<List<Tag>>();

    await tester.pumpWidget(
      wrapHome(
        const ManageTagsScreen(),
        <Override>[
          ...harness.overrides,
          allTagsProvider.overrideWith((ref) => loadCompleter.future),
        ],
      ),
    );
    await tester.pump();

    final addButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.add_rounded),
    );
    expect(addButton.onPressed, isNull);

    loadCompleter.complete(const <Tag>[Tag(id: 1, name: 'Action')]);
    await tester.pumpAndSettle();

    final enabledAddButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.add_rounded),
    );
    expect(enabledAddButton.onPressed, isNotNull);
  });

  testWidgets(
      'manage_tags_handles_unmounted_delete_and_delete_error_safely',
      (tester) async {
    final harness = await buildHarness();
    addTearDown(harness.dbHelper.close);
    final deleteCompleter = Completer<void>();
    var failDelete = false;

    final fakeRepo = _FakeTagRepository(
      harness.dbHelper,
      onDelete: (id) async {
        if (failDelete) {
          throw _FakeDbException('disk I/O error');
        }
        await deleteCompleter.future;
      },
    );

    final overrides = <Override>[
      ...harness.overrides,
      tagRepositoryProvider.overrideWithValue(fakeRepo),
    ];

    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          navigatorKey: navKey,
          theme: AppTheme.dark(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: Text('Root')),
        ),
      ),
    );

    navKey.currentState!.push<void>(
      MaterialPageRoute<void>(builder: (_) => const ManageTagsScreen()),
    );
    await tester.pump();
    await waitForTags(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ManageTagsScreen)),
    );
    final actionTag = container
        .read(allTagsProvider)
        .value!
        .firstWhere((t) => t.name == 'Action');
    container.read(entryFilterProvider.notifier).selectTag(actionTag.id);

    // Trigger delete error first: SnackBar appears, filter & dataVersion unchanged.
    failDelete = true;
    await tester.tap(find.byKey(const ValueKey<String>('delete-tag-Action')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Could not delete tag. Please try again.'), findsOneWidget);
    expect(container.read(entryFilterProvider).tagId, actionTag.id);
    expect(container.read(dataVersionProvider), 0);

    // Now start delete, pop ManageTagsScreen mid-flight, then complete delete.
    failDelete = false;
    await tester.tap(find.byKey(const ValueKey<String>('delete-tag-Action')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    navKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.byType(ManageTagsScreen), findsNothing);
    expect(container.read(entryFilterProvider).tagId, actionTag.id);

    deleteCompleter.complete();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();

    expect(container.read(entryFilterProvider).tagId, isNull);
    expect(container.read(dataVersionProvider), 1);
  });

  testWidgets(
      'manage_tags_shows_generic_error_on_non_unique_database_exception',
      (tester) async {
    final harness = await buildHarness();
    addTearDown(harness.dbHelper.close);

    final fakeRepo = _FakeTagRepository(
      harness.dbHelper,
      onRename: (id, newName) async =>
          throw _FakeDbException('database is locked'),
      onCreate: (name) async => throw _FakeDbException('database is locked'),
    );

    await tester.pumpWidget(
      wrapHome(
        const ManageTagsScreen(),
        <Override>[
          ...harness.overrides,
          tagRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      ),
    );
    await waitForTags(tester);

    // Rename failure shows generic error, NOT duplicate-name error.
    await tester.tap(find.byKey(const ValueKey<String>('rename-tag-Action')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'UpdatedAction');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save tag. Please try again.'), findsOneWidget);
    expect(find.text('A tag with this name already exists.'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Add failure shows generic error, NOT duplicate-name error.
    await tester.tap(find.byTooltip('Add Tag'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Mystery');
    await tester.tap(find.text('Save'));
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (find
          .text('Could not save tag. Please try again.')
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();
    expect(find.text('Could not save tag. Please try again.'), findsOneWidget);
    expect(find.text('A tag with this name already exists.'), findsNothing);
  });

  testWidgets('manage_tags_embedded_hides_back_button_and_shows_tags_title',
      (tester) async {
    final harness = await buildHarness();
    addTearDown(harness.dbHelper.close);

    await tester.pumpWidget(
      wrapHome(const ManageTagsScreen(embedded: true), harness.overrides),
    );
    await waitForTags(tester);

    expect(find.text('Tags'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
  });

  testWidgets('settings_and_tags_render_without_overflow_at_360dp_and_2x_scale',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final harness = await buildHarness();
    addTearDown(harness.dbHelper.close);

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
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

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
          home: const ManageTagsScreen(embedded: true),
        ),
      ),
    );
    await waitForTags(tester);
    expect(tester.takeException(), isNull);
  });
}

class _FakeDbException extends DatabaseException {
  _FakeDbException(super.message);

  @override
  int? getResultCode() => 5;

  @override
  Object? get result => null;
}

class _FakeTagRepository extends TagRepository {
  _FakeTagRepository(
    super.databaseHelper, {
    this.onCreate,
    this.onRename,
    this.onDelete,
  });

  final Future<Tag> Function(String name)? onCreate;
  final Future<void> Function(int id, String newName)? onRename;
  final Future<void> Function(int id)? onDelete;

  @override
  Future<Tag> getOrCreateTag(String name) {
    if (onCreate != null) return onCreate!(name);
    return super.getOrCreateTag(name);
  }

  @override
  Future<void> renameTag(int id, String newName) {
    if (onRename != null) return onRename!(id, newName);
    return super.renameTag(id, newName);
  }

  @override
  Future<void> deleteTag(int id) {
    if (onDelete != null) return onDelete!(id);
    return super.deleteTag(id);
  }
}
