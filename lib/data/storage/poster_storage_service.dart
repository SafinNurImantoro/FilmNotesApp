import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

/// Exception thrown when image bytes cannot be decoded, resized, or encoded.
class PosterProcessingException implements Exception {
  const PosterProcessingException(this.message);

  final String message;

  @override
  String toString() => 'PosterProcessingException: $message';
}

/// Manages local resizing, JPEG compression, resolution, and cleanup of poster
/// and backdrop images stored inside [postersDirPath].
class PosterStorageService {
  PosterStorageService({required this.postersDirPath});

  static const int _posterMaxWidth = 600;
  static const int _backdropMaxWidth = 1000;
  static const int _jpegQuality = 80;
  static int _tempWriteCounter = 0;

  final String postersDirPath;
  final Map<String, Future<void>> _pendingWrites = <String, Future<void>>{};
  final Set<String> _inFlightTempPaths = <String>{};
  final Map<String, int> _inFlightFinalFilenames = <String, int>{};

  /// Marks [filename] as reserved by an in-flight save so [pruneOrphans] will
  /// not delete it before the owning database row commits. Ref-counted.
  void reserveFilename(String filename) {
    if (resolveFile(filename) == null) {
      return;
    }
    _inFlightFinalFilenames[filename] =
        (_inFlightFinalFilenames[filename] ?? 0) + 1;
  }

  /// Releases one reservation previously acquired via [reserveFilename].
  void releaseFilename(String filename) {
    final count = _inFlightFinalFilenames[filename];
    if (count == null) {
      return;
    }
    if (count <= 1) {
      _inFlightFinalFilenames.remove(filename);
    } else {
      _inFlightFinalFilenames[filename] = count - 1;
    }
  }

  /// Resizes (if wider than 600px) and compresses [bytes] as a JPEG poster for
  /// [entryId], returning the relative filename (`<entryId>_poster.jpg`).
  Future<String> savePosterBytes(String entryId, Uint8List bytes) {
    return _saveImageBytes(
      entryId: entryId,
      bytes: bytes,
      suffix: 'poster',
      maxWidth: _posterMaxWidth,
    );
  }

  /// Resizes (if wider than 1000px) and compresses [bytes] as a JPEG backdrop
  /// for [entryId], returning the relative filename (`<entryId>_backdrop.jpg`).
  Future<String> saveBackdropBytes(String entryId, Uint8List bytes) {
    return _saveImageBytes(
      entryId: entryId,
      bytes: bytes,
      suffix: 'backdrop',
      maxWidth: _backdropMaxWidth,
    );
  }

  /// Safely resolves [relativeFilename] inside [postersDirPath], returning
  /// `null` for blank values or path traversal attempts.
  File? resolveFile(String? relativeFilename) {
    if (relativeFilename == null ||
        relativeFilename.trim().isEmpty ||
        relativeFilename == '.' ||
        relativeFilename == '..' ||
        relativeFilename.contains('/') ||
        relativeFilename.contains(r'\') ||
        p.basename(relativeFilename) != relativeFilename) {
      return null;
    }
    return File(p.join(postersDirPath, relativeFilename));
  }

  /// Deletes [relativeFilename] inside [postersDirPath] if it resolves safely
  /// and exists on disk.
  Future<void> deleteFile(String? relativeFilename) async {
    final file = resolveFile(relativeFilename);
    if (file != null && await file.exists()) {
      await file.delete();
    }
  }

  /// Removes regular files in [postersDirPath] whose basename is absent from
  /// [activeFilenames] and returns the number of deleted files.
  Future<int> pruneOrphans(Set<String> activeFilenames) async {
    final dir = Directory(postersDirPath);
    if (!await dir.exists()) {
      return 0;
    }

    var deletedCount = 0;
    await for (final entity in dir.list(recursive: false, followLinks: false)) {
      final basename = p.basename(entity.path);
      if (entity is File &&
          !_inFlightTempPaths.contains(p.normalize(p.absolute(entity.path))) &&
          !_inFlightFinalFilenames.containsKey(basename) &&
          !activeFilenames.contains(basename)) {
        await entity.delete();
        deletedCount++;
      }
    }
    return deletedCount;
  }

  Future<String> _saveImageBytes({
    required String entryId,
    required Uint8List bytes,
    required String suffix,
    required int maxWidth,
  }) async {
    _validateEntryId(entryId);
    if (bytes.isEmpty) {
      throw const PosterProcessingException('Image bytes must not be empty.');
    }

    final img.Image? decoded;
    try {
      decoded = img.decodeImage(bytes);
    } catch (e) {
      throw PosterProcessingException('Failed to decode image bytes: $e');
    }
    if (decoded == null) {
      throw const PosterProcessingException(
        'Unsupported or corrupted image bytes.',
      );
    }

    final img.Image processed = decoded.width > maxWidth
        ? img.copyResize(
            decoded,
            width: maxWidth,
            interpolation: img.Interpolation.linear,
          )
        : decoded;

    final Uint8List encoded;
    try {
      encoded = Uint8List.fromList(
        img.encodeJpg(processed, quality: _jpegQuality),
      );
    } catch (e) {
      throw PosterProcessingException('Failed to encode JPEG image: $e');
    }

    final filename = '${entryId}_$suffix.jpg';
    final targetPath = p.join(postersDirPath, filename);

    await _withWriteLock(targetPath, () async {
      final tempNonce =
          '${DateTime.now().microsecondsSinceEpoch}_${_tempWriteCounter++}';
      final tempFile = File('$targetPath.$tempNonce.tmp');
      final normalizedTempPath = p.normalize(p.absolute(tempFile.path));
      _inFlightTempPaths.add(normalizedTempPath);

      try {
        await Directory(postersDirPath).create(recursive: true);
        await tempFile.writeAsBytes(encoded, flush: true);
        await tempFile.rename(targetPath);
      } catch (_) {
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
        rethrow;
      } finally {
        _inFlightTempPaths.remove(normalizedTempPath);
      }
    });

    return filename;
  }

  Future<T> _withWriteLock<T>(String targetPath, Future<T> Function() action) {
    final previous = _pendingWrites[targetPath] ?? Future<void>.value();
    final current = previous.catchError((Object _) {}).then((_) => action());
    final tracked = current.then<void>((_) {}, onError: (Object _) {});
    _pendingWrites[targetPath] = tracked;
    tracked.whenComplete(() {
      if (identical(_pendingWrites[targetPath], tracked)) {
        _pendingWrites.remove(targetPath);
      }
    });
    return current;
  }

  static void _validateEntryId(String entryId) {
    if (entryId.trim().isEmpty ||
        entryId == '.' ||
        entryId == '..' ||
        entryId.contains('/') ||
        entryId.contains(r'\') ||
        p.basename(entryId) != entryId) {
      throw ArgumentError.value(
        entryId,
        'entryId',
        'Entry ID must be a valid single path segment without directory separators.',
      );
    }
  }
}
