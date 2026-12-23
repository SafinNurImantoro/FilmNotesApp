class AppConfig {
  const AppConfig._();

  static const String tmdbApiKey = String.fromEnvironment('TMDB_API_KEY');
  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
  );

  static bool get hasTmdbKey => tmdbApiKey.trim().isNotEmpty;
  static bool get hasGoogleWebClientId => googleWebClientId.trim().isNotEmpty;
}
