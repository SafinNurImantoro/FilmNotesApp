import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:scenema/data/storage/poster_storage_service.dart';

Uint8List _createPngBytes({required int width, required int height}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(40, 90, 140));
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  late Directory tempDir;
  late String postersDirPath;
  late PosterStorageService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('scenema_poster_test_');
    postersDirPath = p.join(tempDir.path, 'posters');
    service = PosterStorageService(postersDirPath: postersDirPath);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('PosterStorageService', () {
    test(
      'savePosterBytes_resizes_to_max_600_and_returns_relative_filename',
      () async {
        final input = _createPngBytes(width: 1200, height: 1800);

        final filename = await service.savePosterBytes('entry-123', input);

        expect(filename, 'entry-123_poster.jpg');
        expect(filename.contains('/'), isFalse);
        expect(filename.contains(r'\'), isFalse);

        final savedFile = File(p.join(postersDirPath, filename));
        expect(await savedFile.exists(), isTrue);

        final decoded = img.decodeJpg(await savedFile.readAsBytes());
        expect(decoded, isNotNull);
        expect(decoded!.width, 600);
        expect(decoded.height, 900);
      },
    );

    test(
      'saveBackdropBytes_resizes_to_max_1000_and_returns_relative_filename',
      () async {
        final input = _createPngBytes(width: 1920, height: 1080);

        final filename = await service.saveBackdropBytes('entry-456', input);

        expect(filename, 'entry-456_backdrop.jpg');
        expect(filename.contains('/'), isFalse);
        expect(filename.contains(r'\'), isFalse);

        final savedFile = File(p.join(postersDirPath, filename));
        expect(await savedFile.exists(), isTrue);

        final decoded = img.decodeJpg(await savedFile.readAsBytes());
        expect(decoded, isNotNull);
        expect(decoded!.width, lessThanOrEqualTo(1000));
        expect(decoded.width, 1000);
        expect(decoded.height, 563);
      },
    );

    test('savePosterBytes_does_not_upscale_smaller_image', () async {
      final input = _createPngBytes(width: 300, height: 450);

      final filename = await service.savePosterBytes('small-entry', input);

      expect(filename, 'small-entry_poster.jpg');
      final savedFile = File(p.join(postersDirPath, filename));
      expect(await savedFile.exists(), isTrue);

      final decoded = img.decodeJpg(await savedFile.readAsBytes());
      expect(decoded, isNotNull);
      expect(decoded!.width, 300);
      expect(decoded.height, 450);
    });

    test(
      'savePosterBytes_overwrites_existing_file_cleanly_without_tmp_leftover',
      () async {
        final firstInput = _createPngBytes(width: 800, height: 1200);
        final secondInput = _createPngBytes(width: 400, height: 600);

        final firstName = await service.savePosterBytes(
          'overwrite-id',
          firstInput,
        );
        final secondName = await service.savePosterBytes(
          'overwrite-id',
          secondInput,
        );

        expect(firstName, 'overwrite-id_poster.jpg');
        expect(secondName, 'overwrite-id_poster.jpg');

        final savedFile = File(p.join(postersDirPath, secondName));
        expect(await savedFile.exists(), isTrue);

        final decoded = img.decodeJpg(await savedFile.readAsBytes());
        expect(decoded, isNotNull);
        expect(decoded!.width, 400);
        expect(decoded.height, 600);

        final entries = await Directory(postersDirPath).list().toList();
        expect(entries.length, 1);
        expect(p.basename(entries.single.path), 'overwrite-id_poster.jpg');
      },
    );

    test('savePosterBytes_handles_concurrent_writes_for_same_entry_without_tmp_leftover', () async {
      final bytesA = _createPngBytes(width: 800, height: 1200);
      final bytesB = _createPngBytes(width: 500, height: 750);

      final results = await Future.wait<String>(<Future<String>>[
        service.savePosterBytes('same-id', bytesA),
        service.savePosterBytes('same-id', bytesB),
        service.savePosterBytes('same-id', bytesA),
        service.savePosterBytes('same-id', bytesB),
      ]);

      expect(results, everyElement('same-id_poster.jpg'));

      final savedFile = File(p.join(postersDirPath, 'same-id_poster.jpg'));
      expect(await savedFile.exists(), isTrue);

      final decoded = img.decodeJpg(await savedFile.readAsBytes());
      expect(decoded, isNotNull);
      expect(decoded!.width, anyOf(600, 500));

      final entries = await Directory(postersDirPath).list().toList();
      expect(entries.length, 1);
      expect(p.basename(entries.single.path), 'same-id_poster.jpg');
    });

    test('savePosterBytes_throws_typed_exception_on_invalid_bytes', () async {
      final garbage = Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6, 7, 8]);
      final empty = Uint8List(0);

      await expectLater(
        service.savePosterBytes('bad-bytes', garbage),
        throwsA(isA<PosterProcessingException>()),
      );
      await expectLater(
        service.savePosterBytes('empty-bytes', empty),
        throwsA(isA<PosterProcessingException>()),
      );
      await expectLater(
        service.saveBackdropBytes('bad-backdrop', garbage),
        throwsA(isA<PosterProcessingException>()),
      );
      await expectLater(
        service.saveBackdropBytes('empty-backdrop', empty),
        throwsA(isA<PosterProcessingException>()),
      );
    });

    test(
      'resolveFile_and_deleteFile_guard_against_path_traversal_and_empty_names',
      () async {
        await Directory(postersDirPath).create(recursive: true);
        final outsideFile = File(p.join(tempDir.path, 'secret.jpg'));
        await outsideFile.writeAsBytes(<int>[9, 9, 9]);
        final nestedDir = Directory(p.join(postersDirPath, 'sub'));
        await nestedDir.create(recursive: true);
        final nestedFile = File(p.join(nestedDir.path, 'file.jpg'));
        await nestedFile.writeAsBytes(<int>[8, 8, 8]);

        const invalidNames = <String?>[
          null,
          '',
          '   ',
          '.',
          '..',
          '../secret.jpg',
          'sub/file.jpg',
          r'sub\file.jpg',
        ];

        for (final name in invalidNames) {
          expect(service.resolveFile(name), isNull, reason: 'name=$name');
          await service.deleteFile(name);
        }

        expect(await outsideFile.exists(), isTrue);
        expect(await nestedFile.exists(), isTrue);

        final validFile = File(p.join(postersDirPath, 'valid_poster.jpg'));
        await validFile.writeAsBytes(<int>[1, 2, 3]);
        final resolved = service.resolveFile('valid_poster.jpg');
        expect(resolved, isNotNull);
        expect(resolved!.path, validFile.path);

        await service.deleteFile('valid_poster.jpg');
        expect(await validFile.exists(), isFalse);

        // Deleting a non-existent valid filename is a no-op.
        await service.deleteFile('does_not_exist.jpg');
      },
    );

    test('pruneOrphans_deletes_only_unreferenced_files', () async {
      await Directory(postersDirPath).create(recursive: true);
      final activePoster = File(p.join(postersDirPath, 'e1_poster.jpg'));
      final activeBackdrop = File(p.join(postersDirPath, 'e1_backdrop.jpg'));
      final orphanOne = File(p.join(postersDirPath, 'old_poster.jpg'));
      final orphanTwo = File(p.join(postersDirPath, 'stale.tmp'));
      final subDir = Directory(p.join(postersDirPath, 'nested'));

      await activePoster.writeAsBytes(<int>[1]);
      await activeBackdrop.writeAsBytes(<int>[2]);
      await orphanOne.writeAsBytes(<int>[3]);
      await orphanTwo.writeAsBytes(<int>[4]);
      await subDir.create();

      final deletedCount = await service.pruneOrphans(<String>{
        'e1_poster.jpg',
        'e1_backdrop.jpg',
      });

      expect(deletedCount, 2);
      expect(await activePoster.exists(), isTrue);
      expect(await activeBackdrop.exists(), isTrue);
      expect(await orphanOne.exists(), isFalse);
      expect(await orphanTwo.exists(), isFalse);
      expect(await subDir.exists(), isTrue);
    });

    test('pruneOrphans_returns_zero_when_directory_does_not_exist', () async {
      final deletedCount = await service.pruneOrphans(<String>{'a.jpg'});
      expect(deletedCount, 0);
    });

    test('pruneOrphans_overlapping_savePosterBytes_preserves_valid_jpeg_and_prunes_stale_tmp', () async {
      await Directory(postersDirPath).create(recursive: true);
      final staleTmp = File(p.join(postersDirPath, 'stale.tmp'));
      await staleTmp.writeAsBytes(<int>[1, 2, 3]);

      final input = _createPngBytes(width: 800, height: 1200);
      final results = await Future.wait<Object>(<Future<Object>>[
        service.savePosterBytes('concurrent-id', input),
        service.pruneOrphans(<String>{'concurrent-id_poster.jpg'}),
      ]);

      expect(results[0], 'concurrent-id_poster.jpg');
      expect(results[1], 1);
      expect(await staleTmp.exists(), isFalse);

      final savedFile = File(
        p.join(postersDirPath, 'concurrent-id_poster.jpg'),
      );
      expect(await savedFile.exists(), isTrue);
      final decoded = img.decodeJpg(await savedFile.readAsBytes());
      expect(decoded, isNotNull);
      expect(decoded!.width, 600);
      expect(decoded.height, 900);

      final entries = await Directory(postersDirPath).list().toList();
      expect(entries.where((e) => e.path.endsWith('.tmp')), isEmpty);
    });

    test('pruneOrphans_skips_reserved_in_flight_filenames_until_released', () async {
      await Directory(postersDirPath).create(recursive: true);
      final reservedFile = File(p.join(postersDirPath, 'inflight_poster.jpg'));
      final orphanFile = File(p.join(postersDirPath, 'stale_orphan.jpg'));
      await reservedFile.writeAsBytes(<int>[1, 2, 3]);
      await orphanFile.writeAsBytes(<int>[4, 5, 6]);

      // Invalid traversal names are ignored.
      service.reserveFilename('../escape.jpg');
      service.releaseFilename('../escape.jpg');

      // Ref-counted reservations protect the file until all holders release.
      service.reserveFilename('inflight_poster.jpg');
      service.reserveFilename('inflight_poster.jpg');

      final firstPrune = await service.pruneOrphans(<String>{});
      expect(firstPrune, 1);
      expect(await orphanFile.exists(), isFalse);
      expect(await reservedFile.exists(), isTrue);

      service.releaseFilename('inflight_poster.jpg');
      final secondPrune = await service.pruneOrphans(<String>{});
      expect(secondPrune, 0);
      expect(await reservedFile.exists(), isTrue);

      service.releaseFilename('inflight_poster.jpg');
      final thirdPrune = await service.pruneOrphans(<String>{});
      expect(thirdPrune, 1);
      expect(await reservedFile.exists(), isFalse);
    });

    test('rejects invalid entryId values', () async {
      final input = _createPngBytes(width: 100, height: 150);
      const invalidIds = <String>[
        '',
        '   ',
        '.',
        '..',
        '../bad',
        'a/b',
        r'a\b',
      ];

      for (final badId in invalidIds) {
        await expectLater(
          service.savePosterBytes(badId, input),
          throwsArgumentError,
          reason: 'poster entryId=$badId',
        );
        await expectLater(
          service.saveBackdropBytes(badId, input),
          throwsArgumentError,
          reason: 'backdrop entryId=$badId',
        );
      }
    });
  });
}
