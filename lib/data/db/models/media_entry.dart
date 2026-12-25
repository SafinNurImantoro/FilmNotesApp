import 'tag.dart';

const Object _unset = Object();

enum MediaType {
  movie('movie'),
  series('series');

  const MediaType(this.dbValue);

  final String dbValue;

  static MediaType fromDbValue(String value) {
    return MediaType.values.firstWhere(
      (type) => type.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Unknown MediaType DB value.',
      ),
    );
  }
}

enum WatchStatus {
  wantToWatch('want_to_watch'),
  watching('watching'),
  watched('watched'),
  upcoming('upcoming');

  const WatchStatus(this.dbValue);

  final String dbValue;

  static WatchStatus fromDbValue(String value) {
    return WatchStatus.values.firstWhere(
      (status) => status.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Unknown WatchStatus DB value.',
      ),
    );
  }
}

enum SortOrder {
  newest,
  highestRating,
  titleAsc,
  yearDesc,
}

class MediaEntry {
  const MediaEntry({
    required this.id,
    this.tmdbId,
    required this.mediaType,
    required this.title,
    this.originalTitle,
    this.releaseYear,
    this.runtimeMinutes,
    this.synopsis,
    this.posterPath,
    this.backdropPath,
    this.tmdbRating,
    this.userRating,
    this.watchStatus = WatchStatus.watched,
    this.isFavorite = false,
    this.watchedDate,
    this.notesDeltaJson,
    this.notesPlainText,
    this.notesUpdatedAt,
    required this.createdAt,
    required this.updatedAt,
    this.tags = const <Tag>[],
  });

  final String id;
  final int? tmdbId;
  final MediaType mediaType;
  final String title;
  final String? originalTitle;
  final int? releaseYear;
  final int? runtimeMinutes;
  final String? synopsis;
  final String? posterPath;
  final String? backdropPath;
  final double? tmdbRating;
  final double? userRating;
  final WatchStatus watchStatus;
  final bool isFavorite;
  final String? watchedDate;
  final String? notesDeltaJson;
  final String? notesPlainText;
  final int? notesUpdatedAt;
  final int createdAt;
  final int updatedAt;
  final List<Tag> tags;

  factory MediaEntry.fromMap(
    Map<String, Object?> map, {
    List<Tag> tags = const <Tag>[],
  }) {
    return MediaEntry(
      id: map['id']! as String,
      tmdbId: map['tmdb_id'] as int?,
      mediaType: MediaType.fromDbValue(map['media_type']! as String),
      title: map['title']! as String,
      originalTitle: map['original_title'] as String?,
      releaseYear: map['release_year'] as int?,
      runtimeMinutes: map['runtime_minutes'] as int?,
      synopsis: map['synopsis'] as String?,
      posterPath: map['poster_path'] as String?,
      backdropPath: map['backdrop_path'] as String?,
      tmdbRating: (map['tmdb_rating'] as num?)?.toDouble(),
      userRating: (map['user_rating'] as num?)?.toDouble(),
      watchStatus: WatchStatus.fromDbValue(map['watch_status']! as String),
      isFavorite: (map['is_favorite'] as int? ?? 0) != 0,
      watchedDate: map['watched_date'] as String?,
      notesDeltaJson: map['notes_delta_json'] as String?,
      notesPlainText: map['notes_plain_text'] as String?,
      notesUpdatedAt: map['notes_updated_at'] as int?,
      createdAt: map['created_at']! as int,
      updatedAt: map['updated_at']! as int,
      tags: List<Tag>.unmodifiable(tags),
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'tmdb_id': tmdbId,
      'media_type': mediaType.dbValue,
      'title': title,
      'original_title': originalTitle,
      'release_year': releaseYear,
      'runtime_minutes': runtimeMinutes,
      'synopsis': synopsis,
      'poster_path': posterPath,
      'backdrop_path': backdropPath,
      'tmdb_rating': tmdbRating,
      'user_rating': userRating,
      'watch_status': watchStatus.dbValue,
      'is_favorite': isFavorite ? 1 : 0,
      'watched_date': watchedDate,
      'notes_delta_json': notesDeltaJson,
      'notes_plain_text': notesPlainText,
      'notes_updated_at': notesUpdatedAt,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  MediaEntry copyWith({
    String? id,
    Object? tmdbId = _unset,
    MediaType? mediaType,
    String? title,
    Object? originalTitle = _unset,
    Object? releaseYear = _unset,
    Object? runtimeMinutes = _unset,
    Object? synopsis = _unset,
    Object? posterPath = _unset,
    Object? backdropPath = _unset,
    Object? tmdbRating = _unset,
    Object? userRating = _unset,
    WatchStatus? watchStatus,
    bool? isFavorite,
    Object? watchedDate = _unset,
    Object? notesDeltaJson = _unset,
    Object? notesPlainText = _unset,
    Object? notesUpdatedAt = _unset,
    int? createdAt,
    int? updatedAt,
    List<Tag>? tags,
  }) {
    return MediaEntry(
      id: id ?? this.id,
      tmdbId: identical(tmdbId, _unset) ? this.tmdbId : tmdbId as int?,
      mediaType: mediaType ?? this.mediaType,
      title: title ?? this.title,
      originalTitle: identical(originalTitle, _unset)
          ? this.originalTitle
          : originalTitle as String?,
      releaseYear: identical(releaseYear, _unset)
          ? this.releaseYear
          : releaseYear as int?,
      runtimeMinutes: identical(runtimeMinutes, _unset)
          ? this.runtimeMinutes
          : runtimeMinutes as int?,
      synopsis:
          identical(synopsis, _unset) ? this.synopsis : synopsis as String?,
      posterPath: identical(posterPath, _unset)
          ? this.posterPath
          : posterPath as String?,
      backdropPath: identical(backdropPath, _unset)
          ? this.backdropPath
          : backdropPath as String?,
      tmdbRating: identical(tmdbRating, _unset)
          ? this.tmdbRating
          : tmdbRating as double?,
      userRating: identical(userRating, _unset)
          ? this.userRating
          : userRating as double?,
      watchStatus: watchStatus ?? this.watchStatus,
      isFavorite: isFavorite ?? this.isFavorite,
      watchedDate: identical(watchedDate, _unset)
          ? this.watchedDate
          : watchedDate as String?,
      notesDeltaJson: identical(notesDeltaJson, _unset)
          ? this.notesDeltaJson
          : notesDeltaJson as String?,
      notesPlainText: identical(notesPlainText, _unset)
          ? this.notesPlainText
          : notesPlainText as String?,
      notesUpdatedAt: identical(notesUpdatedAt, _unset)
          ? this.notesUpdatedAt
          : notesUpdatedAt as int?,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      tags: tags ?? this.tags,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MediaEntry &&
        other.id == id &&
        other.tmdbId == tmdbId &&
        other.mediaType == mediaType &&
        other.title == title &&
        other.originalTitle == originalTitle &&
        other.releaseYear == releaseYear &&
        other.runtimeMinutes == runtimeMinutes &&
        other.synopsis == synopsis &&
        other.posterPath == posterPath &&
        other.backdropPath == backdropPath &&
        other.tmdbRating == tmdbRating &&
        other.userRating == userRating &&
        other.watchStatus == watchStatus &&
        other.isFavorite == isFavorite &&
        other.watchedDate == watchedDate &&
        other.notesDeltaJson == notesDeltaJson &&
        other.notesPlainText == notesPlainText &&
        other.notesUpdatedAt == notesUpdatedAt &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt &&
        _tagListsEqual(other.tags, tags);
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
        id,
        tmdbId,
        mediaType,
        title,
        originalTitle,
        releaseYear,
        runtimeMinutes,
        synopsis,
        posterPath,
        backdropPath,
        tmdbRating,
        userRating,
        watchStatus,
        isFavorite,
        watchedDate,
        notesDeltaJson,
        notesPlainText,
        notesUpdatedAt,
        createdAt,
        updatedAt,
        Object.hashAll(tags),
      ]);
}

class EntryFilter {
  const EntryFilter({
    this.query = '',
    this.mediaType,
    this.favoriteOnly = false,
    this.status,
    this.tagId,
    this.sortOrder = SortOrder.newest,
  });

  final String query;
  final MediaType? mediaType;
  final bool favoriteOnly;
  final WatchStatus? status;
  final int? tagId;
  final SortOrder sortOrder;

  EntryFilter copyWith({
    String? query,
    Object? mediaType = _unset,
    bool? favoriteOnly,
    Object? status = _unset,
    Object? tagId = _unset,
    SortOrder? sortOrder,
  }) {
    return EntryFilter(
      query: query ?? this.query,
      mediaType: identical(mediaType, _unset)
          ? this.mediaType
          : mediaType as MediaType?,
      favoriteOnly: favoriteOnly ?? this.favoriteOnly,
      status: identical(status, _unset) ? this.status : status as WatchStatus?,
      tagId: identical(tagId, _unset) ? this.tagId : tagId as int?,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EntryFilter &&
        other.query == query &&
        other.mediaType == mediaType &&
        other.favoriteOnly == favoriteOnly &&
        other.status == status &&
        other.tagId == tagId &&
        other.sortOrder == sortOrder;
  }

  @override
  int get hashCode => Object.hash(
        query,
        mediaType,
        favoriteOnly,
        status,
        tagId,
        sortOrder,
      );
}

bool _tagListsEqual(List<Tag> a, List<Tag> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
