import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
import 'package:scenema/data/db/models/tag.dart';
import 'package:scenema/data/db/repositories/media_repository.dart';
import 'package:scenema/data/db/repositories/tag_repository.dart';
import 'package:scenema/data/storage/poster_storage_service.dart';
import 'package:scenema/features/detail/detail_screen.dart';
import 'package:scenema/features/detail/widgets/my_notes_card.dart';
import 'package:scenema/features/detail/widgets/rating_picker_sheet.dart';
import 'package:scenema/features/home/home_screen.dart';
import 'package:scenema/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Uint8List _createValidPngBytes() {
  final image = img.Image(width: 40, height: 60);
  img.fill(image, color: img.ColorRgb8(108, 92, 231));
  return Uint8List.fromList(img.encodePng(image));
}

Widget _wrapWithApp(
  Widget child, {
  Locale locale = const Locale('id'),
  List<Override> overrides = const <Override>[],
  TextScaler? textScaler,
}) {
  return ProviderScope(
    overrides: overrides,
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
      home: child,
    ),
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('RatingPickerSheet', () {
    testWidgets('rating_picker_supports_half_step_0_5_to_10_0_and_clear', (
      tester,
    ) async {
      RatingPickerResult? lastResult = const RatingPickerResult(-1);
      double? nextInitial = 7.5;

      await tester.pumpWidget(
        _wrapWithApp(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const Key('open_picker'),
                  onPressed: () async {
                    lastResult = await RatingPickerSheet.show(
                      context,
                      initialRating: nextInitial,
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      // Select 8.5 (from initial 7.5 using two +0.5 steps) and Save.
      await tester.tap(find.byKey(const Key('open_picker')));
      await tester.pumpAndSettle();

      final slider = tester.widget<Slider>(find.byKey(const Key('rating_slider')));
      expect(slider.min, 0.5);
      expect(slider.max, 10.0);
      expect(slider.divisions, 19);
      expect(slider.value, 7.5);

      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('rating_decrement_button')))
            .tooltip,
        '−0.5',
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('rating_increment_button')))
            .tooltip,
        '+0.5',
      );

      await tester.tap(find.byKey(const Key('rating_increment_button')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('rating_increment_button')));
      await tester.pump();
      expect(find.text('8.5 / 10'), findsOneWidget);

      await tester.tap(find.byKey(const Key('rating_save_button')));
      await tester.pumpAndSettle();
      expect(lastResult, const RatingPickerResult(8.5));

      // Clear returns RatingPickerResult(null), distinct from dismissal null.
      nextInitial = 8.5;
      await tester.tap(find.byKey(const Key('open_picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rating_clear_button')));
      await tester.pumpAndSettle();
      expect(lastResult, isNotNull);
      expect(lastResult, const RatingPickerResult(null));
      expect(lastResult!.value, isNull);

      // Dismissing without change (tap Cancel) returns null.
      nextInitial = 8.5;
      await tester.tap(find.byKey(const Key('open_picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rating_cancel_button')));
      await tester.pumpAndSettle();
      expect(lastResult, isNull);
    });
  });

  group('MyNotesCard', () {
    testWidgets('my_notes_card_degrades_gracefully_on_malformed_delta_json', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithApp(
          Scaffold(
            body: SingleChildScrollView(
              child: MyNotesCard(
                initialDeltaJson: '{invalid json',
                initialPlainText: 'Fallback note',
                lastEditedMs: null,
                onSave: (deltaJson, plainText) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
      expect(editor.controller.document.toPlainText().trimRight(), 'Fallback note');

      // Also verify non-List JSON and empty List degrade safely.
      await tester.pumpWidget(
        _wrapWithApp(
          Scaffold(
            body: SingleChildScrollView(
              child: MyNotesCard(
                key: const ValueKey<String>('map_delta'),
                initialDeltaJson: '{"ops":[{"insert":"bad"}]}',
                initialPlainText: 'Map fallback',
                lastEditedMs: null,
                onSave: (deltaJson, plainText) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final mapEditor = tester.widget<QuillEditor>(find.byType(QuillEditor));
      expect(
        mapEditor.controller.document.toPlainText().trimRight(),
        'Map fallback',
      );

      await tester.pumpWidget(
        _wrapWithApp(
          Scaffold(
            body: SingleChildScrollView(
              child: MyNotesCard(
                key: const ValueKey<String>('empty_list_delta'),
                initialDeltaJson: '[]',
                initialPlainText: 'Empty list fallback',
                lastEditedMs: null,
                onSave: (deltaJson, plainText) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final emptyListEditor = tester.widget<QuillEditor>(
        find.byType(QuillEditor),
      );
      expect(
        emptyListEditor.controller.document.toPlainText().trimRight(),
        'Empty list fallback',
      );
    });

    testWidgets(
      'my_notes_card_toolbar_contains_only_5_basic_formatting_controls',
      (tester) async {
        await tester.pumpWidget(
          _wrapWithApp(
            Scaffold(
              body: SingleChildScrollView(
                child: MyNotesCard(
                  initialDeltaJson: null,
                  initialPlainText: null,
                  lastEditedMs: null,
                  onSave: (deltaJson, plainText) async {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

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

        expect(find.byType(QuillToolbarLinkStyleButton), findsNothing);
        expect(find.byType(QuillToolbarLinkStyleButton2), findsNothing);
        expect(find.byType(QuillToolbarColorButton), findsNothing);
        expect(find.byType(QuillToolbarClearFormatButton), findsNothing);
        expect(
          find.byType(QuillToolbarSelectHeaderStyleDropdownButton),
          findsNothing,
        );
        expect(find.byType(QuillToolbarSelectHeaderStyleButtons), findsNothing);
        expect(find.byType(QuillToolbarHistoryButton), findsNothing);
        expect(find.byType(QuillToolbarIndentButton), findsNothing);
        expect(find.byType(QuillToolbarToggleCheckListButton), findsNothing);
        expect(find.byType(QuillToolbarSearchButton), findsNothing);
        // ignore: experimental_member_use
        expect(find.byType(QuillToolbarClipboardButton), findsNothing);
        expect(find.byType(QuillToolbarFontFamilyButton), findsNothing);
        expect(find.byType(QuillToolbarFontSizeButton), findsNothing);
        expect(find.byType(QuillToolbarSelectAlignmentButton), findsNothing);
        expect(find.byType(QuillToolbarCustomButton), findsNothing);
      },
    );

    testWidgets(
      'my_notes_card_triggers_save_on_explicit_button_and_2s_debounce',
      (tester) async {
        final saves = <(String, String)>[];

        await tester.pumpWidget(
          _wrapWithApp(
            Scaffold(
              body: SingleChildScrollView(
                child: MyNotesCard(
                  initialDeltaJson: null,
                  initialPlainText: null,
                  lastEditedMs: null,
                  onSave: (deltaJson, plainText) async {
                    saves.add((deltaJson, plainText));
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
        editor.controller.document.insert(0, 'Opening scene');
        await tester.pump(const Duration(milliseconds: 500));
        expect(saves, isEmpty);

        // Explicit Save cancels debounce and saves immediately.
        await tester.tap(find.byKey(const Key('notes_save_button')));
        await tester.pumpAndSettle();
        expect(saves, hasLength(1));
        expect(saves[0].$2, 'Opening scene');
        final decoded = jsonDecode(saves[0].$1);
        expect(decoded, isA<List<dynamic>>());
        expect(
          jsonEncode(decoded),
          contains('Opening scene'),
        );

        // Wait past 2s to ensure cancelled debounce doesn't trigger a duplicate save.
        await tester.pump(const Duration(seconds: 3));
        expect(saves, hasLength(1));

        // Edit again and verify 2s debounce triggers auto-save.
        editor.controller.document.insert(13, ' was haunting');
        await tester.pump(const Duration(milliseconds: 1900));
        expect(saves, hasLength(1));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(saves, hasLength(2));
        expect(saves[1].$2, 'Opening scene was haunting');

        // Edit again and dispose -> flushes dirty note immediately.
        editor.controller.document.insert(26, '!');
        await tester.pump(const Duration(milliseconds: 100));
        expect(saves, hasLength(2));

        await tester.pumpWidget(_wrapWithApp(const SizedBox.shrink()));
        await tester.pump();
        expect(saves, hasLength(3));
        expect(saves[2].$2, 'Opening scene was haunting!');
      },
    );

    testWidgets(
      'my_notes_card_header_gives_status_label_expanded_right_aligned_space',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(360, 800);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapWithApp(
            Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: MyNotesCard(
                  initialDeltaJson: null,
                  initialPlainText: null,
                  lastEditedMs: DateTime(2026, 12, 21, 23, 46).millisecondsSinceEpoch,
                  onSave: (deltaJson, plainText) async {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final titleFinder = find.text('My Notes');
        final statusFinder = find.text('Terakhir diubah: 21/12/2026 23:46');
        expect(titleFinder, findsOneWidget);
        expect(statusFinder, findsOneWidget);

        // Title is plain Text (not wrapped in Expanded inside MyNotesCard).
        expect(
          find.descendant(
            of: find.byType(MyNotesCard),
            matching: find.ancestor(
              of: titleFinder,
              matching: find.byType(Expanded),
            ),
          ),
          findsNothing,
        );

        // Status label sits directly inside Expanded and uses right alignment.
        final statusWidget = tester.widget<Text>(statusFinder);
        expect(statusWidget.textAlign, TextAlign.right);
        expect(statusWidget.maxLines, 1);
        expect(statusWidget.overflow, TextOverflow.ellipsis);
        expect(
          find.descendant(
            of: find.byType(MyNotesCard),
            matching: find.ancestor(
              of: statusFinder,
              matching: find.byType(Expanded),
            ),
          ),
          findsOneWidget,
        );

        // Status label uses all remaining header width rather than a 50/50 split.
        final headerRow = find
            .ancestor(of: titleFinder, matching: find.byType(Row))
            .first;
        final rowWidth = tester.getSize(headerRow).width;
        final titleWidth = tester.getSize(titleFinder).width;
        final statusWidth = tester.getSize(statusFinder).width;
        const iconAndGaps = 20.0 + 6.0 + 8.0;
        final remainingWidth = rowWidth - iconAndGaps - titleWidth;
        expect(statusWidth, closeTo(remainingWidth, 0.5));
        expect(statusWidth, greaterThan((rowWidth - iconAndGaps) * 0.5));
      },
    );
  });

  group('DetailScreen & HomeScreen integration', () {
    late Directory tempDir;
    late DatabaseHelper dbHelper;
    late MediaRepository mediaRepo;
    late TagRepository tagRepo;
    late PosterStorageService posterStorage;
    late SharedPreferences prefs;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('scenema_detail_test_');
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

    testWidgets(
      'detail_screen_end_to_end_persists_mutations_notes_and_deletes_files',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(400, 900);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        final pngBytes = _createValidPngBytes();
        late String savedPoster;
        late String savedBackdrop;
        late File posterFile;
        late File backdropFile;
        late Tag actionTag;
        late Tag sciFiTag;

        await tester.runAsync(() async {
          savedPoster = await posterStorage.savePosterBytes('d1', pngBytes);
          savedBackdrop = await posterStorage.saveBackdropBytes('d1', pngBytes);
          posterFile = posterStorage.resolveFile(savedPoster)!;
          backdropFile = posterStorage.resolveFile(savedBackdrop)!;

          final tags = await tagRepo.getAllTags();
          actionTag = tags.firstWhere((t) => t.name == 'Action');
          sciFiTag = tags.firstWhere((t) => t.name == 'Sci-Fi');

          await mediaRepo.upsertEntry(
            MediaEntry(
              id: 'd1',
              mediaType: MediaType.movie,
              title: 'Dune: Part Two',
              originalTitle: 'Dune: Part Two (IMAX)',
              releaseYear: 2024,
              runtimeMinutes: 166,
              synopsis:
                  'Paul Atreides unites with Chani and the Fremen while seeking '
                  'revenge against the conspirators who destroyed his family. '
                  'Facing a choice between the love of his life and the fate of '
                  'the universe, he endeavors to prevent a terrible future that '
                  'only he can foresee across the vast desert dunes of Arrakis.',
              posterPath: savedPoster,
              backdropPath: savedBackdrop,
              tmdbRating: 8.4,
              userRating: 8.5,
              watchStatus: WatchStatus.watched,
              isFavorite: false,
              notesDeltaJson: jsonEncode(<Map<String, Object?>>[
                <String, Object?>{'insert': 'Sound design was immense\n'},
              ]),
              notesPlainText: 'Sound design was immense',
              notesUpdatedAt: 1700000000000,
              createdAt: 1700000000000,
              updatedAt: 1700000000000,
            ),
            tagIds: <int>[actionTag.id, sciFiTag.id],
          );
        });

        MediaEntry? editedEntry;
        var stillOnCaller = false;

        await tester.pumpWidget(
          _wrapWithApp(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const Key('push_detail'),
                    onPressed: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => DetailScreen(
                            entryId: 'd1',
                            onEditEntry: (entry) => editedEntry = entry,
                          ),
                        ),
                      );
                    },
                    child: const Text('Go'),
                  ),
                ),
              ),
            ),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              databaseHelperProvider.overrideWithValue(dbHelper),
              posterStorageServiceProvider.overrideWithValue(posterStorage),
            ],
          ),
        );

        await tester.tap(find.byKey(const Key('push_detail')));
        await waitForAsync(tester);

        expect(find.text('Dune: Part Two'), findsOneWidget);
        expect(find.text('2024 • Film • 166 mnt'), findsOneWidget);
        expect(find.text('8.5 / 10'), findsOneWidget);
        expect(find.text('TMDB 8.4'), findsOneWidget);
        expect(find.text('Selesai'), findsOneWidget);
        expect(find.text('Action'), findsOneWidget);
        expect(find.text('Sci-Fi'), findsOneWidget);

        // Expand and collapse synopsis.
        expect(find.byKey(const Key('detail_synopsis_toggle')), findsOneWidget);
        expect(find.text('Selengkapnya'), findsOneWidget);
        await tester.tap(find.byKey(const Key('detail_synopsis_toggle')));
        await tester.pumpAndSettle();
        expect(find.text('Ringkas'), findsOneWidget);

        // Toggle favorite bookmark.
        await tester.tap(find.byKey(const Key('detail_favorite_button')));
        await waitForAsync(tester);
        MediaEntry? fetched = await tester.runAsync<MediaEntry?>(
          () => mediaRepo.getById('d1'),
        );
        expect(fetched?.isFavorite, isTrue);

        // Change status via interactive status pill.
        await tester.tap(find.byKey(const Key('detail_status_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lagi Nonton'));
        await waitForAsync(tester);
        fetched = await tester.runAsync<MediaEntry?>(
          () => mediaRepo.getById('d1'),
        );
        expect(fetched?.watchStatus, WatchStatus.watching);
        expect(find.text('Lagi Nonton'), findsOneWidget);

        // Rating picker: dismiss leaves 8.5 unchanged.
        await tester.tap(find.byKey(const Key('detail_rating_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('rating_cancel_button')));
        await waitForAsync(tester);
        fetched = await tester.runAsync<MediaEntry?>(
          () => mediaRepo.getById('d1'),
        );
        expect(fetched?.userRating, 8.5);

        // Rating picker: update to 9.0.
        await tester.tap(find.byKey(const Key('detail_rating_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('rating_increment_button')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('rating_save_button')));
        await waitForAsync(tester);
        fetched = await tester.runAsync<MediaEntry?>(
          () => mediaRepo.getById('d1'),
        );
        expect(fetched?.userRating, 9.0);
        expect(find.text('9.0 / 10'), findsOneWidget);

        // Rating picker: clear sets userRating to null.
        await tester.tap(find.byKey(const Key('detail_rating_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('rating_clear_button')));
        await waitForAsync(tester);
        fetched = await tester.runAsync<MediaEntry?>(
          () => mediaRepo.getById('d1'),
        );
        expect(fetched?.userRating, isNull);
        expect(find.text('Belum dirating'), findsOneWidget);

        // Edit notes and save; editor retains text across dataVersionProvider bump.
        final editorFinder = find.byType(QuillEditor);
        await tester.ensureVisible(editorFinder);
        final editor = tester.widget<QuillEditor>(editorFinder);
        expect(
          editor.controller.document.toPlainText().trimRight(),
          'Sound design was immense',
        );
        editor.controller.document.insert(24, ' in IMAX');
        await tester.pump();

        final saveBtn = find.byKey(const Key('notes_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await waitForAsync(tester);

        fetched = await tester.runAsync<MediaEntry?>(
          () => mediaRepo.getById('d1'),
        );
        expect(fetched?.notesPlainText, 'Sound design was immense in IMAX');
        expect(fetched?.notesDeltaJson, contains('Sound design was immense in IMAX'));
        final editorAfterSave = tester.widget<QuillEditor>(editorFinder);
        expect(identical(editorAfterSave.controller, editor.controller), isTrue);

        // More menu -> Edit invokes onEditEntry.
        final moreMenu = find.byKey(const Key('detail_more_menu'));
        await tester.ensureVisible(moreMenu);
        await tester.pumpAndSettle();
        await tester.tap(moreMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();
        expect(editedEntry?.id, 'd1');

        // More menu -> Delete -> Cancel keeps entry and files.
        await tester.tap(moreMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(await tester.runAsync(() => mediaRepo.getById('d1')), isNotNull);
        expect(posterFile.existsSync(), isTrue);
        expect(backdropFile.existsSync(), isTrue);

        // More menu -> Delete -> Confirm deletes entry, removes local files, pops route.
        await tester.tap(moreMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Hapus'),
          ),
        );
        await waitForAsync(tester);

        stillOnCaller = find.byKey(const Key('push_detail')).evaluate().isNotEmpty;
        expect(stillOnCaller, isTrue);
        expect(await tester.runAsync(() => mediaRepo.getById('d1')), isNull);
        expect(posterFile.existsSync(), isFalse);
        expect(backdropFile.existsSync(), isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'home_screen_card_tap_navigates_to_detail_screen_and_flushes_dirty_notes',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(400, 900);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        await tester.runAsync(() async {
          await mediaRepo.upsertEntry(
            const MediaEntry(
              id: 'nav1',
              mediaType: MediaType.series,
              title: 'Severance',
              releaseYear: 2022,
              userRating: 9.5,
              createdAt: 1700000000000,
              updatedAt: 1700000000000,
            ),
          );
        });

        await tester.pumpWidget(
          _wrapWithApp(
            const HomeScreen(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              databaseHelperProvider.overrideWithValue(dbHelper),
              posterStorageServiceProvider.overrideWithValue(posterStorage),
            ],
          ),
        );
        await waitForAsync(tester);

        expect(find.text('Severance'), findsOneWidget);
        await tester.tap(find.text('Severance'));
        await waitForAsync(tester);

        expect(find.byType(DetailScreen), findsOneWidget);
        expect(find.text('My Notes'), findsOneWidget);

        // Edit notes without tapping Save, then navigate back -> flushes to SQLite.
        final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
        editor.controller.document.insert(0, 'Waffle party mystery');
        await tester.pump(const Duration(milliseconds: 100));

        await tester.tap(find.byKey(const Key('detail_back_button')));
        await waitForAsync(tester);

        expect(find.byType(DetailScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
        final saved = await tester.runAsync(() => mediaRepo.getById('nav1'));
        expect(saved?.notesPlainText, 'Waffle party mystery');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'detail_screen_delete_with_dirty_notes_skips_flush_and_empty_flash',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(400, 900);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        final spyRepo = _SpyMediaRepository(dbHelper);
        await tester.runAsync(() async {
          await spyRepo.upsertEntry(
            const MediaEntry(
              id: 'del-dirty',
              mediaType: MediaType.movie,
              title: 'Past Lives',
              releaseYear: 2023,
              createdAt: 1700000000000,
              updatedAt: 1700000000000,
            ),
          );
        });

        await tester.pumpWidget(
          _wrapWithApp(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const Key('push_detail_dirty'),
                    onPressed: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const DetailScreen(entryId: 'del-dirty'),
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              databaseHelperProvider.overrideWithValue(dbHelper),
              posterStorageServiceProvider.overrideWithValue(posterStorage),
              mediaRepositoryProvider.overrideWithValue(spyRepo),
            ],
          ),
        );

        final container = ProviderScope.containerOf(
          tester.element(find.byKey(const Key('push_detail_dirty'))),
        );
        final initialDataVersion = container.read(dataVersionProvider);

        await tester.tap(find.byKey(const Key('push_detail_dirty')));
        await waitForAsync(tester);
        expect(find.text('Past Lives'), findsOneWidget);

        // Make notes dirty without saving or waiting for the 2s debounce.
        final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
        editor.controller.document.insert(0, 'Unsaved before delete');
        await tester.pump(const Duration(milliseconds: 100));

        // Open more menu -> Delete -> Confirm.
        final moreMenu = find.byKey(const Key('detail_more_menu'));
        await tester.ensureVisible(moreMenu);
        await tester.pumpAndSettle();
        await tester.tap(moreMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Hapus'),
          ),
        );

        // Step through the exit transition and verify empty state never flashes.
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          expect(find.text('Belum ada tontonan'), findsNothing);
        }
        await waitForAsync(tester);

        expect(find.byKey(const Key('push_detail_dirty')), findsOneWidget);
        expect(find.byType(DetailScreen), findsNothing);
        expect(spyRepo.deleteEntryCalls, 1);
        expect(spyRepo.updateNotesCalls, 0);
        expect(container.read(dataVersionProvider), initialDataVersion + 1);
        expect(
          await tester.runAsync<MediaEntry?>(
            () => mediaRepo.getById('del-dirty'),
          ),
          isNull,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'detail_screen_hero_header_expands_without_overlap_at_360dp_2x_text_scale',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(360, 800);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        await tester.runAsync(() async {
          await mediaRepo.upsertEntry(
            const MediaEntry(
              id: 'hero-scale',
              mediaType: MediaType.movie,
              title:
                  'Everything Everywhere All at Once Extended Director Cut Edition',
              originalTitle:
                  'Everything Everywhere All at Once (Original Theatrical Festival Release)',
              releaseYear: 2022,
              runtimeMinutes: 139,
              createdAt: 1700000000000,
              updatedAt: 1700000000000,
            ),
          );
        });

        await tester.pumpWidget(
          _wrapWithApp(
            const DetailScreen(entryId: 'hero-scale'),
            textScaler: const TextScaler.linear(2.0),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              databaseHelperProvider.overrideWithValue(dbHelper),
              posterStorageServiceProvider.overrideWithValue(posterStorage),
            ],
          ),
        );
        await waitForAsync(tester);

        expect(tester.takeException(), isNull);
        final actionsRect = tester.getRect(
          find.byKey(const Key('detail_hero_actions')),
        );
        final titleRect = tester.getRect(
          find.byKey(const Key('detail_hero_title')),
        );
        expect(actionsRect.bottom, lessThanOrEqualTo(titleRect.top));
      },
    );

    testWidgets(
      'detail_screen_bumps_data_version_when_popped_mid_mutation',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(400, 900);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        final delayedRepo = _SpyMediaRepository(dbHelper);
        await tester.runAsync(() async {
          await delayedRepo.upsertEntry(
            const MediaEntry(
              id: 'mid-mut',
              mediaType: MediaType.movie,
              title: 'Arrival',
              releaseYear: 2016,
              watchStatus: WatchStatus.wantToWatch,
              createdAt: 1700000000000,
              updatedAt: 1700000000000,
            ),
          );
        });

        await tester.pumpWidget(
          _wrapWithApp(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const Key('push_mid_mut'),
                    onPressed: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const DetailScreen(entryId: 'mid-mut'),
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              databaseHelperProvider.overrideWithValue(dbHelper),
              posterStorageServiceProvider.overrideWithValue(posterStorage),
              mediaRepositoryProvider.overrideWithValue(delayedRepo),
            ],
          ),
        );

        final container = ProviderScope.containerOf(
          tester.element(find.byKey(const Key('push_mid_mut'))),
        );
        var expectedVersion = container.read(dataVersionProvider);

        // 1. Pop mid toggleFavorite.
        delayedRepo.toggleFavoriteCompleter = Completer<void>();
        await tester.tap(find.byKey(const Key('push_mid_mut')));
        await waitForAsync(tester);
        await tester.tap(find.byKey(const Key('detail_favorite_button')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('detail_back_button')));
        await tester.pumpAndSettle();
        expect(find.byType(DetailScreen), findsNothing);
        delayedRepo.toggleFavoriteCompleter!.complete();
        await waitForAsync(tester);
        expectedVersion++;
        expect(container.read(dataVersionProvider), expectedVersion);

        // 2. Pop mid updateRating.
        delayedRepo.updateRatingCompleter = Completer<void>();
        await tester.tap(find.byKey(const Key('push_mid_mut')));
        await waitForAsync(tester);
        await tester.tap(find.byKey(const Key('detail_rating_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('rating_save_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('detail_back_button')));
        await tester.pumpAndSettle();
        expect(find.byType(DetailScreen), findsNothing);
        delayedRepo.updateRatingCompleter!.complete();
        await waitForAsync(tester);
        expectedVersion++;
        expect(container.read(dataVersionProvider), expectedVersion);

        // 3. Pop mid updateStatus.
        delayedRepo.updateStatusCompleter = Completer<void>();
        await tester.tap(find.byKey(const Key('push_mid_mut')));
        await waitForAsync(tester);
        await tester.tap(find.byKey(const Key('detail_status_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lagi Nonton'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('detail_back_button')));
        await tester.pumpAndSettle();
        expect(find.byType(DetailScreen), findsNothing);
        delayedRepo.updateStatusCompleter!.complete();
        await waitForAsync(tester);
        expectedVersion++;
        expect(container.read(dataVersionProvider), expectedVersion);

        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _SpyMediaRepository extends MediaRepository {
  _SpyMediaRepository(super.databaseHelper);

  int updateNotesCalls = 0;
  int deleteEntryCalls = 0;
  Completer<void>? toggleFavoriteCompleter;
  Completer<void>? updateRatingCompleter;
  Completer<void>? updateStatusCompleter;

  @override
  Future<void> toggleFavorite(String id, bool isFavorite) async {
    if (toggleFavoriteCompleter != null) {
      await toggleFavoriteCompleter!.future;
    }
    return super.toggleFavorite(id, isFavorite);
  }

  @override
  Future<void> updateRating(String id, double? userRating) async {
    if (updateRatingCompleter != null) {
      await updateRatingCompleter!.future;
    }
    return super.updateRating(id, userRating);
  }

  @override
  Future<void> updateStatus(
    String id,
    WatchStatus watchStatus, {
    String? watchedDate,
  }) async {
    if (updateStatusCompleter != null) {
      await updateStatusCompleter!.future;
    }
    return super.updateStatus(id, watchStatus, watchedDate: watchedDate);
  }

  @override
  Future<void> updateNotes(
    String id, {
    required String? deltaJson,
    required String? plainText,
    required int updatedAtMs,
  }) {
    updateNotesCalls++;
    return super.updateNotes(
      id,
      deltaJson: deltaJson,
      plainText: plainText,
      updatedAtMs: updatedAtMs,
    );
  }

  @override
  Future<void> deleteEntry(String id) {
    deleteEntryCalls++;
    return super.deleteEntry(id);
  }
}
