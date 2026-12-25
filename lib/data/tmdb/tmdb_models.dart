import '../db/models/media_entry.dart';

class TmdbException implements Exception {
  const TmdbException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() {
    if (statusCode == null) {
      return 'TmdbException: $message';
    }
    return 'TmdbException($statusCode): $message';
  }
}

class TmdbSearchItem {
  const TmdbSearchItem({
    required this.tmdbId,
    required this.mediaType,
    required this.title,
    this.originalTitle,
    this.releaseYear,
    this.posterUrl,
    this.tmdbRating,
  });

  final int tmdbId;
  final MediaType mediaType;
  final String title;
  final String? originalTitle;
  final int? releaseYear;
  final String? posterUrl;
  final double? tmdbRating;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TmdbSearchItem &&
        other.tmdbId == tmdbId &&
        other.mediaType == mediaType &&
        other.title == title &&
        other.originalTitle == originalTitle &&
        other.releaseYear == releaseYear &&
        other.posterUrl == posterUrl &&
        other.tmdbRating == tmdbRating;
  }

  @override
  int get hashCode => Object.hash(
        tmdbId,
        mediaType,
        title,
        originalTitle,
        releaseYear,
        posterUrl,
        tmdbRating,
      );

  @override
  String toString() {
    return 'TmdbSearchItem(tmdbId: $tmdbId, mediaType: $mediaType, '
        'title: $title, originalTitle: $originalTitle, '
        'releaseYear: $releaseYear, posterUrl: $posterUrl, '
        'tmdbRating: $tmdbRating)';
  }
}

class TmdbDetails {
  const TmdbDetails({
    required this.tmdbId,
    required this.mediaType,
    required this.title,
    this.originalTitle,
    this.releaseYear,
    this.releaseDate,
    this.runtimeMinutes,
    this.synopsis,
    this.tmdbRating,
    this.posterUrl,
    this.backdropUrl,
    required this.canonicalTags,
  });

  static final RegExp _isoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  final int tmdbId;
  final MediaType mediaType;
  final String title;
  final String? originalTitle;
  final int? releaseYear;
  final String? releaseDate;
  final int? runtimeMinutes;
  final String? synopsis;
  final double? tmdbRating;
  final String? posterUrl;
  final String? backdropUrl;
  final List<String> canonicalTags;

  /// Returns true only when [releaseDate] is a valid calendar date strictly
  /// after [now] (compared by local calendar date, ignoring time of day).
  bool isUpcomingRelease({DateTime? now}) {
    final raw = releaseDate?.trim();
    if (raw == null || raw.isEmpty) return false;
    final match = _isoDatePattern.firstMatch(raw);
    if (match == null) return false;
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) return false;
    final release = DateTime(year, month, day);
    if (release.year != year || release.month != month || release.day != day) {
      return false;
    }
    final clock = now ?? DateTime.now();
    final today = DateTime(clock.year, clock.month, clock.day);
    return release.isAfter(today);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TmdbDetails &&
        other.tmdbId == tmdbId &&
        other.mediaType == mediaType &&
        other.title == title &&
        other.originalTitle == originalTitle &&
        other.releaseYear == releaseYear &&
        other.releaseDate == releaseDate &&
        other.runtimeMinutes == runtimeMinutes &&
        other.synopsis == synopsis &&
        other.tmdbRating == tmdbRating &&
        other.posterUrl == posterUrl &&
        other.backdropUrl == backdropUrl &&
        _stringListsEqual(other.canonicalTags, canonicalTags);
  }

  @override
  int get hashCode => Object.hash(
        tmdbId,
        mediaType,
        title,
        originalTitle,
        releaseYear,
        releaseDate,
        runtimeMinutes,
        synopsis,
        tmdbRating,
        posterUrl,
        backdropUrl,
        Object.hashAll(canonicalTags),
      );

  @override
  String toString() {
    return 'TmdbDetails(tmdbId: $tmdbId, mediaType: $mediaType, '
        'title: $title, originalTitle: $originalTitle, '
        'releaseYear: $releaseYear, releaseDate: $releaseDate, '
        'runtimeMinutes: $runtimeMinutes, synopsis: $synopsis, '
        'tmdbRating: $tmdbRating, posterUrl: $posterUrl, '
        'backdropUrl: $backdropUrl, canonicalTags: $canonicalTags)';
  }
}

bool _stringListsEqual(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
