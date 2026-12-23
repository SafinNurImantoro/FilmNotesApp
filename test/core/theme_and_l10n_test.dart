import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scenema/core/config/app_config.dart';
import 'package:scenema/core/theme/app_theme.dart';
import 'package:scenema/l10n/app_localizations.dart';

void main() {
  group('AppConfig', () {
    test('tmdbApiKey defaults to empty and hasTmdbKey is false', () {
      expect(AppConfig.tmdbApiKey, isEmpty);
      expect(AppConfig.hasTmdbKey, isFalse);
    });

    test('googleWebClientId defaults to empty and hasGoogleWebClientId is false',
        () {
      expect(AppConfig.googleWebClientId, isEmpty);
      expect(AppConfig.hasGoogleWebClientId, isFalse);
    });
  });

  group('AppColors & AppTheme', () {
    test('exposes exact obsidian-purple hex color tokens', () {
      expect(AppColors.background, const Color(0xFF0D0B14));
      expect(AppColors.surface, const Color(0xFF161322));
      expect(AppColors.elevatedSurface, const Color(0xFF1E1A2E));
      expect(AppColors.border, const Color(0xFF2C2640));
      expect(AppColors.primary, const Color(0xFF6C5CE7));
      expect(AppColors.ratingStar, const Color(0xFFF5C518));
      expect(AppColors.textPrimary, const Color(0xFFF4F3F8));
      expect(AppColors.textSecondary, const Color(0xFF9E99B5));
    });

    test('AppTheme.dark() configures dark colors and PlusJakartaSans font', () {
      final theme = AppTheme.dark();

      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, const Color(0xFF0D0B14));
      expect(theme.colorScheme.primary, const Color(0xFF6C5CE7));
      expect(theme.textTheme.bodyMedium?.fontFamily, 'PlusJakartaSans');
    });
  });

  group('AppLocalizations', () {
    const expectedAttribution =
        'This product uses the TMDB API but is not endorsed or certified by TMDB.';

    testWidgets('resolves English strings and verbatim TMDB attribution',
        (tester) async {
      late AppLocalizations l10n;

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(l10n.localeName, 'en');
      expect(l10n.navHome, 'Home');
      expect(l10n.navStats, 'Stats');
      expect(l10n.navSettings, 'Settings');
      expect(l10n.actionDelete, 'Delete');
      expect(l10n.statusWatched, 'Watched');
      expect(l10n.tmdbAttribution, expectedAttribution);
    });

    testWidgets('resolves Indonesian strings and verbatim TMDB attribution',
        (tester) async {
      late AppLocalizations l10n;

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('id'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(l10n.localeName, 'id');
      expect(l10n.navHome, 'Home');
      expect(l10n.navStats, 'Stats');
      expect(l10n.navSettings, 'Settings');
      expect(l10n.actionDelete, 'Hapus');
      expect(l10n.statusWatched, 'Selesai');
      expect(l10n.tmdbAttribution, expectedAttribution);
    });
  });
}
