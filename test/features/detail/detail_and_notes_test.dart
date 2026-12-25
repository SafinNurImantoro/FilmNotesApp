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
                onEdit: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
      expect(editor.controller.readOnly, isTrue);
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
                onEdit: () {},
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
                onEdit: () {},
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
      'my_notes_card_renders_read_only_without_toolbar_or_save_button',
      (tester) async {
        var editCalls = 0;

        await tester.pumpWidget(
          _wrapWithApp(
            Scaffold(
              body: SingleChildScrollView(
                child: MyNotesCard(
                  initialDeltaJson: jsonEncode(<Map<String, Object?>>[
                    <String, Object?>{
                      'insert': 'Unforgettable ending',
                      'attributes': <String, Object?>{'bold': true},
                    },
                    <String, Object?>{'insert': '\n'},
                  ]),
                  initialPlainText: 'Unforgettable ending',
                  lastEditedMs: null,
                  onEdit: () => editCalls++,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(QuillSimpleToolbar), findsNothing);
        expect(find.byKey(const Key('notes_save_button')), findsNothing);
        final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
        expect(editor.controller.readOnly, isTrue);
        expect(editor.config.showCursor, isFalse);
        expect(
          editor.controller.document.toPlainText().trimRight(),
          'Unforgettable ending',
        );

        await tester.tap(find.byKey(const Key('notes_edit_button')));
        await tester.pump();
        expect(editCalls, 1);

        // Long-pressing read-only MyNotesCard never throws missing localizations.
        await tester.longPress(find.byType(QuillEditor));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'my_notes_card_shows_empty_placeholder_and_edit_button_when_empty',
      (tester) async {
        var editCalls = 0;

        await tester.pumpWidget(
          _wrapWithApp(
            Scaffold(
              body: SingleChildScrollView(
                child: MyNotesCard(
                  initialDeltaJson: null,
                  initialPlainText: '   \n',
                  lastEditedMs: DateTime(2026, 12, 21, 23, 46)
                      .millisecondsSinceEpoch,
                  onEdit: () => editCalls++,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Belum ada review'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Image &&
                w.image is AssetImage &&
                (w.image as AssetImage).assetName ==
                    'assets/images/mascots/lumi_notes.png',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Terakhir diubah:'), findsNothing);
        expect(find.byType(QuillEditor), findsNothing);
        expect(find.byType(QuillSimpleToolbar), findsNothing);
        expect(find.byKey(const Key('notes_save_button')), findsNothing);

        await tester.tap(find.byKey(const Key('notes_edit_button')));
        await tester.pump();
        expect(editCalls, 1);
      },
    );

    testWidgets(
      'my_notes_card_updates_content_when_entry_notes_change',
      (tester) async {
        await tester.pumpWidget(
          _wrapWithApp(
            Scaffold(
              body: SingleChildScrollView(
                child: MyNotesCard(
                  key: const ValueKey<String>('my_notes_sync'),
                  initialDeltaJson: null,
                  initialPlainText: null,
                  lastEditedMs: null,
                  onEdit: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Belum ada review'), findsOneWidget);

        await tester.pumpWidget(
          _wrapWithApp(
            Scaffold(
              body: SingleChildScrollView(
                child: MyNotesCard(
                  key: const ValueKey<String>('my_notes_sync'),
                  initialDeltaJson: jsonEncode(<Map<String, Object?>>[
                    <String, Object?>{'insert': 'Updated note\n'},
                  ]),
                  initialPlainText: 'Updated note',
                  lastEditedMs: DateTime(2026, 12, 25, 14, 30)
                      .millisecondsSinceEpoch,
                  onEdit: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Belum ada review'), findsNothing);
        final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
        expect(
          editor.controller.document.toPlainText().trimRight(),
          'Updated note',
        );
        expect(find.text('Terakhir diubah: 25/12/2026 14:30'), findsOneWidget);

        // Clearing notes returns to the empty placeholder.
        await tester.pumpWidget(
          _wrapWithApp(
            Scaffold(
              body: SingleChildScrollView(
                child: MyNotesCard(
                  key: const ValueKey<String>('my_notes_sync'),
                  initialDeltaJson: null,
                  initialPlainText: null,
                  lastEditedMs: null,
                  onEdit: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Belum ada review'), findsOneWidget);
        expect(find.byType(QuillEditor), findsNothing);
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
                  initialPlainText: 'Header layout note',
                  lastEditedMs: DateTime(2026, 12, 21, 23, 46).millisecondsSinceEpoch,
                  onEdit: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final titleFinder = find.text('Review');
        final statusFinder = find.text('Terakhir diubah: 21/12/2026 23:46');
        final editButtonFinder = find.byKey(const Key('notes_edit_button'));
        expect(titleFinder, findsOneWidget);
        expect(statusFinder, findsOneWidget);
        expect(editButtonFinder, findsOneWidget);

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

        final headerRow = find
            .ancestor(of: titleFinder, matching: find.byType(Row))
            .first;
        final rowWidth = tester.getSize(headerRow).width;
        final titleWidth = tester.getSize(titleFinder).width;
        final statusWidth = tester.getSize(statusFinder).width;
        final editWidth = tester.getSize(editButtonFinder).width;
        expect(statusWidth, lessThan(rowWidth - titleWidth - editWidth));
        expect(statusWidth, greaterThan(0));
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

        // Change status via interactive status pill to Segera Tayang, then Lagi Nonton.
        await tester.tap(find.byKey(const Key('detail_status_pill')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(ListTile),
            matching: find.text('Segera Tayang'),
          ),
        );
        await waitForAsync(tester);
        fetched = await tester.runAsync<MediaEntry?>(
          () => mediaRepo.getById('d1'),
        );
        expect(fetched?.watchStatus, WatchStatus.upcoming);
        expect(find.text('Segera Tayang'), findsOneWidget);

        await tester.tap(find.byKey(const Key('detail_status_pill')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(ListTile),
            matching: find.text('Lagi Nonton'),
          ),
        );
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

        // Notes are read-only in DetailScreen; Edit button opens edit flow.
        expect(find.byType(QuillSimpleToolbar), findsNothing);
        expect(find.byKey(const Key('notes_save_button')), findsNothing);
        final editorFinder = find.byType(QuillEditor);
        await tester.ensureVisible(editorFinder);
        final editor = tester.widget<QuillEditor>(editorFinder);
        expect(editor.controller.readOnly, isTrue);
        expect(
          editor.controller.document.toPlainText().trimRight(),
          'Sound design was immense',
        );

        final notesEditBtn = find.byKey(const Key('notes_edit_button'));
        await tester.ensureVisible(notesEditBtn);
        await tester.tap(notesEditBtn);
        await tester.pumpAndSettle();
        expect(editedEntry?.id, 'd1');
        editedEntry = null;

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
      'home_screen_card_tap_navigates_to_detail_screen_with_readonly_notes',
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
        expect(find.text('Review'), findsOneWidget);
        expect(find.text('Belum ada review'), findsOneWidget);
        expect(find.byType(QuillSimpleToolbar), findsNothing);
        expect(find.byKey(const Key('notes_save_button')), findsNothing);

        await tester.tap(find.byKey(const Key('detail_back_button')));
        await waitForAsync(tester);

        expect(find.byType(DetailScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'detail_screen_delete_skips_empty_flash',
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
