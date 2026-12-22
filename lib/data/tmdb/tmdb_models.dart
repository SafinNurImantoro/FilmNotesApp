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
    this.runtimeMinutes,
    this.synopsis,
    this.tmdbRating,
    this.posterUrl,
    this.backdropUrl,
    required this.canonicalTags,
  });

  final int tmdbId;
  final MediaType mediaType;
  final String title;
  final String? originalTitle;
  final int? releaseYear;
  final int? runtimeMinutes;
  final String? synopsis;
  final double? tmdbRating;
  final String? posterUrl;
  final String? backdropUrl;
  final List<String> canonicalTags;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TmdbDetails &&
        other.tmdbId == tmdbId &&
        other.mediaType == mediaType &&
        other.title == title &&
        other.originalTitle == originalTitle &&
        other.releaseYear == releaseYear &&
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
        'releaseYear: $releaseYear, runtimeMinutes: $runtimeMinutes, '
        'synopsis: $synopsis, tmdbRating: $tmdbRating, '
        'posterUrl: $posterUrl, backdropUrl: $backdropUrl, '
        'canonicalTags: $canonicalTags)';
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
