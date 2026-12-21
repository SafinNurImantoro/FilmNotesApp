class AppConfig {
  const AppConfig._();

  static const String tmdbApiKey = String.fromEnvironment('TMDB_API_KEY');

  static bool get hasTmdbKey => tmdbApiKey.trim().isNotEmpty;
}
