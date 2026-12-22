import '../db/models/media_entry.dart';

class TmdbGenreMap {
  const TmdbGenreMap._();

  static const int _animationGenreId = 16;

  static const Map<int, String> _genreNames = <int, String>{
    28: 'Action',
    12: 'Adventure',
    16: 'Animation',
    35: 'Comedy',
    80: 'Crime',
    99: 'Documentary',
    18: 'Drama',
    10751: 'Family',
    14: 'Fantasy',
    36: 'History',
    27: 'Horror',
    10402: 'Music',
    9648: 'Mystery',
    10749: 'Romance',
    878: 'Sci-Fi',
    10770: 'TV Movie',
    53: 'Thriller',
    10752: 'War',
    37: 'Western',
    10759: 'Action',
    10762: 'Kids',
    10763: 'News',
    10764: 'Reality',
    10765: 'Sci-Fi',
    10766: 'Drama',
    10767: 'Talk',
    10768: 'War',
  };

  static List<String> mapGenres({
    required MediaType mediaType,
    required List<int> genreIds,
    required List<String> originCountries,
  }) {
    final countries = originCountries
        .map((code) => code.trim().toUpperCase())
        .where((code) => code.isNotEmpty)
        .toSet();

    final tags = <String>{};
    for (final id in genreIds) {
      final name = _genreNames[id];
      if (name != null) {
        tags.add(name);
      }
    }

    if (mediaType == MediaType.series && countries.contains('KR')) {
      tags.add('K-Drama');
    }

    if (genreIds.contains(_animationGenreId) && countries.contains('JP')) {
      tags.add('Anime');
    }

    return List<String>.unmodifiable(tags);
  }
}
