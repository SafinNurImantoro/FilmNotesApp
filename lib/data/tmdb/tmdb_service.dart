import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../db/models/media_entry.dart';
import 'tmdb_genre_map.dart';
import 'tmdb_models.dart';

class TmdbService {
  TmdbService({
    required String apiKey,
    http.Client? client,
    this.requestTimeout = defaultRequestTimeout,
    this.imageTimeout = defaultImageTimeout,
  })  : _apiKey = apiKey.trim(),
        _ownsClient = client == null,
        _client = client ?? http.Client();

  static const Duration defaultRequestTimeout = Duration(seconds: 15);
  static const Duration defaultImageTimeout = Duration(seconds: 15);
  static const String _baseUrl = 'https://api.themoviedb.org/3';
  static const String _posterBaseUrl = 'https://image.tmdb.org/t/p/w500';
  static const String _backdropBaseUrl = 'https://image.tmdb.org/t/p/w780';
  static final RegExp _apiKeyParamPattern = RegExp(
    r'api_key=[^&\s\)\]]*',
    caseSensitive: false,
  );

  final String _apiKey;
  final bool _ownsClient;
  final http.Client _client;
  final Duration requestTimeout;
  final Duration imageTimeout;

  bool get isConfigured => _apiKey.isNotEmpty;

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }

  Future<List<TmdbSearchItem>> searchMulti(
    String query, {
    required String localeCode,
  }) async {
    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) {
      return const <TmdbSearchItem>[];
    }

    _ensureConfigured();

    final uri = Uri.parse('$_baseUrl/search/multi').replace(
      queryParameters: <String, String>{
        'api_key': _apiKey,
        'language': _mapLocale(localeCode),
        'query': trimmedQuery,
      },
    );

    final payload = await _getJsonObject(uri, context: 'TMDB search');
    final rawResults = payload['results'];
    if (rawResults == null) {
      return const <TmdbSearchItem>[];
    }
    if (rawResults is! List<Object?>) {
      throw const TmdbException('Invalid TMDB search response format.');
    }

    final items = <TmdbSearchItem>[];
    for (final rawItem in rawResults) {
      if (rawItem is! Map<String, Object?>) continue;

      final mediaType = _parseMediaType(rawItem['media_type']);
      if (mediaType == null) continue;

      final tmdbId = _parseInt(rawItem['id']);
      if (tmdbId == null) continue;

      final isMovie = mediaType == MediaType.movie;
      final originalTitle = _normalizeOptionalString(
        isMovie ? rawItem['original_title'] : rawItem['original_name'],
      );
      final title = _normalizeOptionalString(
            isMovie ? rawItem['title'] : rawItem['name'],
          ) ??
          originalTitle ??
          '';

      items.add(
        TmdbSearchItem(
          tmdbId: tmdbId,
          mediaType: mediaType,
          title: title,
          originalTitle: originalTitle,
          releaseYear: _parseReleaseYear(
            isMovie ? rawItem['release_date'] : rawItem['first_air_date'],
          ),
          posterUrl: _buildImageUrl(_posterBaseUrl, rawItem['poster_path']),
          tmdbRating: _parseRating(rawItem['vote_average']),
        ),
      );
    }

    return List<TmdbSearchItem>.unmodifiable(items);
  }

  Future<TmdbDetails> fetchDetails(
    int tmdbId,
    MediaType type, {
    required String localeCode,
  }) async {
    _ensureConfigured();

    final isMovie = type == MediaType.movie;
    final endpoint = isMovie ? 'movie' : 'tv';
    final primaryLanguage = _mapLocale(localeCode);

    final primaryUri = Uri.parse('$_baseUrl/$endpoint/$tmdbId').replace(
      queryParameters: <String, String>{
        'api_key': _apiKey,
        'language': primaryLanguage,
      },
    );

    final payload = await _getJsonObject(primaryUri, context: 'TMDB details');

    var synopsis = _normalizeOptionalString(payload['overview']);
    if (synopsis == null && primaryLanguage == 'id-ID') {
      synopsis = await _fetchFallbackOverview(endpoint: endpoint, tmdbId: tmdbId);
    }

    final originalTitle = _normalizeOptionalString(
      isMovie ? payload['original_title'] : payload['original_name'],
    );
    final title = _normalizeOptionalString(
          isMovie ? payload['title'] : payload['name'],
        ) ??
        originalTitle ??
        '';

    final genreIds = _parseGenreIds(payload['genres']);
    final originCountries = _parseOriginCountries(payload);

    final rawReleaseDate = _normalizeOptionalString(
      isMovie ? payload['release_date'] : payload['first_air_date'],
    );

    return TmdbDetails(
      tmdbId: _parseInt(payload['id']) ?? tmdbId,
      mediaType: type,
      title: title,
      originalTitle: originalTitle,
      releaseYear: _parseReleaseYear(rawReleaseDate),
      releaseDate: rawReleaseDate,
      runtimeMinutes: _parseRuntimeMinutes(payload, isMovie: isMovie),
      synopsis: synopsis,
      tmdbRating: _parseRating(payload['vote_average']),
      posterUrl: _buildImageUrl(_posterBaseUrl, payload['poster_path']),
      backdropUrl: _buildImageUrl(_backdropBaseUrl, payload['backdrop_path']),
      canonicalTags: TmdbGenreMap.mapGenres(
        mediaType: type,
        genreIds: genreIds,
        originCountries: originCountries,
      ),
    );
  }

  Future<Uint8List?> downloadImage(String url) async {
    final trimmedUrl = url.trim();
    if (trimmedUrl.isEmpty) {
      return null;
    }

    final uri = Uri.tryParse(trimmedUrl);
    if (uri == null) {
      return null;
    }

    try {
      final response = await _client.get(uri).timeout(imageTimeout);
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        return null;
      }
      return response.bodyBytes;
    } catch (_) {
      return null;
    }
  }

  void _ensureConfigured() {
    if (!isConfigured) {
      throw const TmdbException('TMDB API key is not configured.');
    }
  }

  Future<String?> _fetchFallbackOverview({
    required String endpoint,
    required int tmdbId,
  }) async {
    final fallbackUri = Uri.parse('$_baseUrl/$endpoint/$tmdbId').replace(
      queryParameters: <String, String>{
        'api_key': _apiKey,
        'language': 'en-US',
      },
    );

    try {
      final fallbackPayload = await _getJsonObject(
        fallbackUri,
        context: 'TMDB fallback details',
      );
      return _normalizeOptionalString(fallbackPayload['overview']);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Object?>> _getJsonObject(
    Uri uri, {
    required String context,
  }) async {
    final http.Response response;
    try {
      response = await _client.get(uri).timeout(requestTimeout);
    } catch (error) {
      throw TmdbException('$context request failed: ${_sanitizeError(error)}');
    }

    if (response.statusCode != 200) {
      throw TmdbException(
        '$context failed with status ${response.statusCode}.',
        statusCode: response.statusCode,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (error) {
      throw TmdbException(
        '$context returned invalid JSON: ${_sanitizeError(error)}',
      );
    }

    if (decoded is! Map<String, Object?>) {
      throw TmdbException('$context returned an unexpected JSON payload.');
    }

    return decoded;
  }

  String _sanitizeError(Object error) {
    final raw = error is http.ClientException ? error.message : error.toString();
    var sanitized = raw.replaceAll(_apiKeyParamPattern, '[REDACTED]');
    if (_apiKey.isNotEmpty) {
      sanitized = sanitized.replaceAll(_apiKey, '[REDACTED]');
      final encodedKey = Uri.encodeQueryComponent(_apiKey);
      if (encodedKey != _apiKey) {
        sanitized = sanitized.replaceAll(encodedKey, '[REDACTED]');
      }
    }
    return sanitized;
  }

  static String _mapLocale(String localeCode) {
    return localeCode.toLowerCase().startsWith('id') ? 'id-ID' : 'en-US';
  }

  static MediaType? _parseMediaType(Object? value) {
    return switch (value) {
      'movie' => MediaType.movie,
      'tv' => MediaType.series,
      _ => null,
    };
  }

  static int? _parseInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return null;
  }

  static int? _parseReleaseYear(Object? rawDate) {
    if (rawDate is! String) return null;
    final trimmed = rawDate.trim();
    if (trimmed.length < 4) return null;
    return int.tryParse(trimmed.substring(0, 4));
  }

  static double? _parseRating(Object? rawRating) {
    if (rawRating is! num) return null;
    final rating = rawRating.toDouble();
    return rating > 0 ? rating : null;
  }

  static int? _parseRuntimeMinutes(
    Map<String, Object?> payload, {
    required bool isMovie,
  }) {
    if (isMovie) {
      final runtime = _parseInt(payload['runtime']);
      return runtime != null && runtime > 0 ? runtime : null;
    }

    final rawEpisodeRunTimes = payload['episode_run_time'];
    if (rawEpisodeRunTimes is! List<Object?>) return null;

    for (final item in rawEpisodeRunTimes) {
      final minutes = _parseInt(item);
      if (minutes != null && minutes > 0) {
        return minutes;
      }
    }
    return null;
  }

  static List<int> _parseGenreIds(Object? rawGenres) {
    if (rawGenres is! List<Object?>) return const <int>[];

    final genreIds = <int>[];
    for (final entry in rawGenres) {
      if (entry is! Map<String, Object?>) continue;
      final id = _parseInt(entry['id']);
      if (id != null) {
        genreIds.add(id);
      }
    }
    return genreIds;
  }

  static List<String> _parseOriginCountries(Map<String, Object?> payload) {
    final countries = <String>[];

    final rawOrigin = payload['origin_country'];
    if (rawOrigin is List<Object?>) {
      for (final item in rawOrigin) {
        if (item is String && item.trim().isNotEmpty) {
          countries.add(item);
        }
      }
    }

    final rawProduction = payload['production_countries'];
    if (rawProduction is List<Object?>) {
      for (final item in rawProduction) {
        if (item is! Map<String, Object?>) continue;
        final iso = item['iso_3166_1'];
        if (iso is String && iso.trim().isNotEmpty) {
          countries.add(iso);
        }
      }
    }

    return countries;
  }

  static String? _buildImageUrl(String baseUrl, Object? rawPath) {
    final path = _normalizeOptionalString(rawPath);
    if (path == null) return null;
    if (path.startsWith('/')) {
      return '$baseUrl$path';
    }
    return '$baseUrl/$path';
  }

  static String? _normalizeOptionalString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
