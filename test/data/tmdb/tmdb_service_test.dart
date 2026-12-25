import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scenema/data/db/models/media_entry.dart';
import 'package:scenema/data/tmdb/tmdb_genre_map.dart';
import 'package:scenema/data/tmdb/tmdb_models.dart';
import 'package:scenema/data/tmdb/tmdb_service.dart';

void main() {
  group('TmdbGenreMap', () {
    test(
      'genre_map_converts_numeric_ids_to_canonical_english_and_auto_tags_kdrama_anime',
      () {
        final movieTags = TmdbGenreMap.mapGenres(
          mediaType: MediaType.movie,
          genreIds: const <int>[28, 878, 10765, 10759, 999999],
          originCountries: const <String>['us'],
        );
        expect(movieTags, const <String>['Action', 'Sci-Fi']);

        final kdramaTags = TmdbGenreMap.mapGenres(
          mediaType: MediaType.series,
          genreIds: const <int>[18, 10766, 10749],
          originCountries: const <String>[' kr '],
        );
        expect(kdramaTags, const <String>['Drama', 'Romance', 'K-Drama']);

        final animeSeriesTags = TmdbGenreMap.mapGenres(
          mediaType: MediaType.series,
          genreIds: const <int>[16, 10759, 10765],
          originCountries: const <String>['jp'],
        );
        expect(
          animeSeriesTags,
          const <String>['Animation', 'Action', 'Sci-Fi', 'Anime'],
        );

        final nonAnimeSeriesTags = TmdbGenreMap.mapGenres(
          mediaType: MediaType.series,
          genreIds: const <int>[18],
          originCountries: const <String>['JP'],
        );
        expect(nonAnimeSeriesTags, const <String>['Drama']);

        final koreanMovieTags = TmdbGenreMap.mapGenres(
          mediaType: MediaType.movie,
          genreIds: const <int>[18, 53],
          originCountries: const <String>['KR'],
        );
        expect(koreanMovieTags, const <String>['Drama', 'Thriller']);
      },
    );

    test('maps all 27 standard TMDB movie and TV numeric genre IDs', () {
      const expectedById = <int, String>{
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

      expectedById.forEach((id, expectedName) {
        expect(
          TmdbGenreMap.mapGenres(
            mediaType: MediaType.movie,
            genreIds: <int>[id],
            originCountries: const <String>[],
          ),
          <String>[expectedName],
          reason: 'Expected TMDB genre ID $id to map to $expectedName',
        );
      });
    });

    test('ignores unknown genre IDs and handles blank origin countries', () {
      final tags = TmdbGenreMap.mapGenres(
        mediaType: MediaType.series,
        genreIds: const <int>[-1, 0, 123456],
        originCountries: const <String>['', '   '],
      );
      expect(tags, isEmpty);
    });
  });

  group('TmdbService', () {
    test('searchMulti_filters_out_person_and_keeps_movie_and_tv', () async {
      Uri? capturedUri;
      final client = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(
          jsonEncode(<String, Object?>{
            'results': <Map<String, Object?>>[
              <String, Object?>{
                'id': 157336,
                'media_type': 'movie',
                'title': 'Interstellar',
                'original_title': 'Interstellar',
                'release_date': '2014-11-05',
                'poster_path': '/gEU2QniE6E77NI6lCU6MxlNBvIx.jpg',
                'vote_average': 8.4,
              },
              <String, Object?>{
                'id': 525,
                'media_type': 'person',
                'name': 'Christopher Nolan',
              },
              <String, Object?>{
                'id': 1396,
                'media_type': 'tv',
                'name': 'Breaking Bad',
                'original_name': 'Breaking Bad',
                'first_air_date': '2008-01-20',
                'poster_path': 'ggFHVNu6YYI5L9pCfOacjizRGt.jpg',
                'vote_average': 0,
              },
              <String, Object?>{
                'id': 999,
                'media_type': 'collection',
                'name': 'Ignored',
              },
            ],
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });

      final service = TmdbService(apiKey: 'test-key', client: client);
      final results = await service.searchMulti('stellar', localeCode: 'en');

      expect(capturedUri, isNotNull);
      expect(capturedUri!.scheme, 'https');
      expect(capturedUri!.host, 'api.themoviedb.org');
      expect(capturedUri!.path, '/3/search/multi');
      expect(capturedUri!.queryParameters['api_key'], 'test-key');
      expect(capturedUri!.queryParameters['language'], 'en-US');
      expect(capturedUri!.queryParameters['query'], 'stellar');

      expect(results, hasLength(2));
      expect(
        results[0],
        const TmdbSearchItem(
          tmdbId: 157336,
          mediaType: MediaType.movie,
          title: 'Interstellar',
          originalTitle: 'Interstellar',
          releaseYear: 2014,
          posterUrl:
              'https://image.tmdb.org/t/p/w500/gEU2QniE6E77NI6lCU6MxlNBvIx.jpg',
          tmdbRating: 8.4,
        ),
      );
      expect(
        results[1],
        const TmdbSearchItem(
          tmdbId: 1396,
          mediaType: MediaType.series,
          title: 'Breaking Bad',
          originalTitle: 'Breaking Bad',
          releaseYear: 2008,
          posterUrl:
              'https://image.tmdb.org/t/p/w500/ggFHVNu6YYI5L9pCfOacjizRGt.jpg',
          tmdbRating: null,
        ),
      );
    });

    test('searchMulti skips HTTP call when query is blank', () async {
      var callCount = 0;
      final client = MockClient((request) async {
        callCount++;
        return http.Response('{}', 200);
      });

      final service = TmdbService(apiKey: '', client: client);
      final results = await service.searchMulti('   ', localeCode: 'id');

      expect(results, isEmpty);
      expect(callCount, 0);
    });

    test('searchMulti maps id locale to id-ID', () async {
      Uri? capturedUri;
      final client = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(jsonEncode(<String, Object?>{'results': []}), 200);
      });

      final service = TmdbService(apiKey: 'test-key', client: client);
      await service.searchMulti('dune', localeCode: 'id');

      expect(capturedUri?.queryParameters['language'], 'id-ID');
    });

    test(
      'fetchDetails_requests_id_ID_and_falls_back_to_en_US_when_overview_empty',
      () async {
        final requestedLanguages = <String?>[];
        final client = MockClient((request) async {
          requestedLanguages.add(request.url.queryParameters['language']);
          expect(request.url.path, '/3/movie/129');
          if (request.url.queryParameters['language'] == 'id-ID') {
            return http.Response(
              jsonEncode(<String, Object?>{
                'id': 129,
                'title': 'Spirited Away',
                'original_title': '千と千尋の神隠し',
                'release_date': '2001-07-20',
                'runtime': 125,
                'overview': '   ',
                'vote_average': 8.5,
                'poster_path': '/poster.jpg',
                'backdrop_path': '/backdrop.jpg',
                'genres': <Map<String, Object?>>[
                  <String, Object?>{'id': 16, 'name': 'Animasi'},
                  <String, Object?>{'id': 14, 'name': 'Fantasi'},
                ],
                'production_countries': <Map<String, Object?>>[
                  <String, Object?>{'iso_3166_1': 'JP', 'name': 'Japan'},
                ],
              }),
              200,
              headers: const <String, String>{
                'content-type': 'application/json',
              },
            );
          }

          return http.Response(
            jsonEncode(<String, Object?>{
              'id': 129,
              'overview': 'A young girl enters a world of spirits.',
            }),
            200,
            headers: const <String, String>{
              'content-type': 'application/json',
            },
          );
        });

        final service = TmdbService(apiKey: 'test-key', client: client);
        final details = await service.fetchDetails(
          129,
          MediaType.movie,
          localeCode: 'id',
        );

        expect(requestedLanguages, const <String?>['id-ID', 'en-US']);
        expect(
          details,
          const TmdbDetails(
            tmdbId: 129,
            mediaType: MediaType.movie,
            title: 'Spirited Away',
            originalTitle: '千と千尋の神隠し',
            releaseYear: 2001,
            releaseDate: '2001-07-20',
            runtimeMinutes: 125,
            synopsis: 'A young girl enters a world of spirits.',
            tmdbRating: 8.5,
            posterUrl: 'https://image.tmdb.org/t/p/w500/poster.jpg',
            backdropUrl: 'https://image.tmdb.org/t/p/w780/backdrop.jpg',
            canonicalTags: <String>['Animation', 'Fantasy', 'Anime'],
          ),
        );
      },
    );

    test(
      'fetchDetails for TV parses episode_run_time and auto-tags K-Drama',
      () async {
        final requestedPaths = <String>[];
        final client = MockClient((request) async {
          requestedPaths.add(request.url.path);
          return http.Response(
            jsonEncode(<String, Object?>{
              'id': 93405,
              'name': 'Squid Game',
              'original_name': '오징어 게임',
              'first_air_date': '2021-09-17',
              'episode_run_time': <int>[0, 55, 60],
              'overview': 'Contestants compete in deadly children games.',
              'vote_average': 7.8,
              'poster_path': '/squid.jpg',
              'backdrop_path': null,
              'origin_country': <String>['KR'],
              'genres': <Map<String, Object?>>[
                <String, Object?>{'id': 10759, 'name': 'Action & Adventure'},
                <String, Object?>{'id': 9648, 'name': 'Mystery'},
                <String, Object?>{'id': 18, 'name': 'Drama'},
              ],
            }),
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        });

        final service = TmdbService(apiKey: 'test-key', client: client);
        final details = await service.fetchDetails(
          93405,
          MediaType.series,
          localeCode: 'id',
        );

        expect(requestedPaths, const <String>['/3/tv/93405']);
        expect(details.runtimeMinutes, 55);
        expect(details.backdropUrl, isNull);
        expect(
          details.canonicalTags,
          const <String>['Action', 'Mystery', 'Drama', 'K-Drama'],
        );
      },
    );

    test(
      'fetchDetails swallows en-US fallback error and keeps primary details',
      () async {
        final client = MockClient((request) async {
          if (request.url.queryParameters['language'] == 'id-ID') {
            return http.Response(
              jsonEncode(<String, Object?>{
                'id': 10,
                'title': 'Sample Movie',
                'overview': '',
                'vote_average': 0,
                'genres': <Map<String, Object?>>[
                  <String, Object?>{'id': 28, 'name': 'Aksi'},
                ],
              }),
              200,
            );
          }
          throw http.ClientException('Fallback network error');
        });

        final service = TmdbService(apiKey: 'test-key', client: client);
        final details = await service.fetchDetails(
          10,
          MediaType.movie,
          localeCode: 'id',
        );

        expect(details.synopsis, isNull);
        expect(details.tmdbRating, isNull);
        expect(details.canonicalTags, const <String>['Action']);
      },
    );

    test('throws TmdbException when API key is not configured', () async {
      final client = MockClient((request) async => http.Response('{}', 200));
      final service = TmdbService(apiKey: '   ', client: client);

      expect(service.isConfigured, isFalse);
      await expectLater(
        service.searchMulti('matrix', localeCode: 'en'),
        throwsA(isA<TmdbException>()),
      );
      await expectLater(
        service.fetchDetails(603, MediaType.movie, localeCode: 'en'),
        throwsA(isA<TmdbException>()),
      );
    });

    test('throws TmdbException on non-200 status code', () async {
      final client = MockClient(
        (request) async => http.Response('Unauthorized', 401),
      );
      final service = TmdbService(apiKey: 'bad-key', client: client);

      await expectLater(
        service.searchMulti('matrix', localeCode: 'en'),
        throwsA(
          isA<TmdbException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
      await expectLater(
        service.fetchDetails(603, MediaType.movie, localeCode: 'en'),
        throwsA(
          isA<TmdbException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
    });

    test('throws TmdbException without leaking API key on ClientException', () async {
      const secretApiKey = 'super-secret-tmdb-key-12345';
      final client = MockClient(
        (request) async => throw http.ClientException('boom', request.url),
      );
      final service = TmdbService(apiKey: secretApiKey, client: client);

      await expectLater(
        service.searchMulti('matrix', localeCode: 'en'),
        throwsA(
          isA<TmdbException>()
              .having(
                (e) => e.message,
                'message',
                allOf(
                  isNot(contains(secretApiKey)),
                  isNot(contains('api_key=')),
                ),
              )
              .having(
                (e) => e.toString(),
                'toString',
                isNot(contains(secretApiKey)),
              ),
        ),
      );
      await expectLater(
        service.fetchDetails(603, MediaType.movie, localeCode: 'en'),
        throwsA(
          isA<TmdbException>()
              .having(
                (e) => e.message,
                'message',
                allOf(
                  isNot(contains(secretApiKey)),
                  isNot(contains('api_key=')),
                ),
              )
              .having(
                (e) => e.toString(),
                'toString',
                isNot(contains(secretApiKey)),
              ),
        ),
      );
    });

    test('downloadImage_returns_null_on_network_error_without_throwing', () async {
      final failingClient = MockClient(
        (request) async => throw http.ClientException('No internet'),
      );
      final failingService = TmdbService(
        apiKey: 'test-key',
        client: failingClient,
      );

      final result = await failingService.downloadImage(
        'https://image.tmdb.org/t/p/w500/poster.jpg',
      );
      expect(result, isNull);
    });

    test('TmdbDetails isUpcomingRelease strictly checks future YYYY-MM-DD', () {
      final now = DateTime(2026, 12, 25, 14, 0);
      TmdbDetails build(String? date) => TmdbDetails(
        tmdbId: 1,
        mediaType: MediaType.movie,
        title: 'Test',
        releaseDate: date,
        canonicalTags: const <String>[],
      );

      expect(build('2026-12-26').isUpcomingRelease(now: now), isTrue);
      expect(build('2027-05-01').isUpcomingRelease(now: now), isTrue);
      expect(build('2026-12-25').isUpcomingRelease(now: now), isFalse);
      expect(build('2026-12-24').isUpcomingRelease(now: now), isFalse);
      expect(build(null).isUpcomingRelease(now: now), isFalse);
      expect(build('2027').isUpcomingRelease(now: now), isFalse);
      expect(build('2027-02-30').isUpcomingRelease(now: now), isFalse);
    });

    test('downloadImage returns bytes on 200 and null on blank or non-200', () async {
      final expectedBytes = Uint8List.fromList(<int>[137, 80, 78, 71]);
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/ok.png')) {
          return http.Response.bytes(expectedBytes, 200);
        }
        if (request.url.path.endsWith('/empty.png')) {
          return http.Response.bytes(Uint8List(0), 200);
        }
        return http.Response('Not found', 404);
      });

      final service = TmdbService(apiKey: 'test-key', client: client);

      expect(await service.downloadImage('   '), isNull);
      expect(
        await service.downloadImage('https://image.tmdb.org/t/p/w500/missing.png'),
        isNull,
      );
      expect(
        await service.downloadImage('https://image.tmdb.org/t/p/w500/empty.png'),
        isNull,
      );
      expect(
        await service.downloadImage('https://image.tmdb.org/t/p/w500/ok.png'),
        expectedBytes,
      );
    });

    test(
      'searchMulti and fetchDetails throw TmdbException without leaking API key on timeout',
      () async {
        const secretApiKey = 'timeout-secret-key-98765';
        final hangingClient = MockClient((request) {
          return Completer<http.Response>().future;
        });
        final service = TmdbService(
          apiKey: secretApiKey,
          client: hangingClient,
          requestTimeout: const Duration(milliseconds: 50),
        );

        await expectLater(
          service.searchMulti('matrix', localeCode: 'en'),
          throwsA(
            isA<TmdbException>()
                .having(
                  (e) => e.message,
                  'message',
                  allOf(
                    contains('request failed'),
                    isNot(contains(secretApiKey)),
                    isNot(contains('api_key=')),
                  ),
                ),
          ),
        );
        await expectLater(
          service.fetchDetails(603, MediaType.movie, localeCode: 'en'),
          throwsA(
            isA<TmdbException>()
                .having(
                  (e) => e.message,
                  'message',
                  allOf(
                    contains('request failed'),
                    isNot(contains(secretApiKey)),
                    isNot(contains('api_key=')),
                  ),
                ),
          ),
        );
      },
    );

    test('downloadImage returns null on timeout without throwing', () async {
      final hangingClient = MockClient((request) {
        return Completer<http.Response>().future;
      });
      final service = TmdbService(
        apiKey: 'test-key',
        client: hangingClient,
        imageTimeout: const Duration(milliseconds: 50),
      );

      final result = await service.downloadImage(
        'https://image.tmdb.org/t/p/w500/slow.jpg',
      );
      expect(result, isNull);
    });
  });
}
