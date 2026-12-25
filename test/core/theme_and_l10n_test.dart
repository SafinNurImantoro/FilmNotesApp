import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scenema/core/config/app_config.dart';
import 'package:scenema/core/theme/app_theme.dart';
import 'package:scenema/l10n/app_localizations.dart';

void main() {
  group('AppConfig', () {
    test('tmdbApiKey defaults to empty and hasTmdbKey is false', () {
      expect(AppConfig.tmdbApiKey, isEmpty);
      expect(AppConfig.hasTmdbKey, isFalse);
    });

    test(
      'googleWebClientId defaults to empty and hasGoogleWebClientId is false',
      () {
        expect(AppConfig.googleWebClientId, isEmpty);
        expect(AppConfig.hasGoogleWebClientId, isFalse);
      },
    );
  });

  group('ScenemaColors & AppTheme', () {
    test('exposes exact HCI Soft Lavender default light tokens', () {
      final colors = ScenemaColors.light();

      expect(colors.background, const Color(0xFFECEBFF));
      expect(colors.surface, const Color(0xFFFFFFFF));
      expect(colors.highlightContainer, const Color(0xFFCFCBFF));
      expect(colors.primary, const Color(0xFF5B4FE0));
      expect(colors.onPrimary, const Color(0xFFFFFFFF));
      expect(colors.textPrimary, const Color(0xFF1E1B3A));
      expect(colors.textSecondary, const Color(0xFF3E3863));
      expect(colors.ratingPillBg, const Color(0xFFFFD166));
    });

    test('AppTheme.light() and AppTheme.dark() configure font and extension', () {
      final light = AppTheme.light();
      final dark = AppTheme.dark();

      expect(light.brightness, Brightness.light);
      expect(light.scaffoldBackgroundColor, const Color(0xFFECEBFF));
      expect(light.colorScheme.primary, const Color(0xFF5B4FE0));
      expect(light.textTheme.bodyMedium?.fontFamily, 'PlusJakartaSans');
      expect(light.extension<ScenemaColors>(), isNotNull);

      expect(dark.brightness, Brightness.dark);
      expect(dark.textTheme.bodyMedium?.fontFamily, 'PlusJakartaSans');
      expect(dark.extension<ScenemaColors>(), isNotNull);
    });

    test('meets WCAG AA contrast across all 8 presets and extreme seeds', () {
      final seeds = <Color>[
        for (final preset in ScenemaThemeConfig.presets) preset.seedColor,
        const Color(0xFFFFFF00),
        const Color(0xFFFFFFFF),
        const Color(0xFF000000),
        const Color(0xFF00FFFF),
      ];

      for (final seed in seeds) {
        final hex = ScenemaThemeConfig.toHexRgb(seed);
        for (final (label, c) in <(String, ScenemaColors)>[
          ('light', ScenemaColors.light(seedColor: seed)),
          ('dark', ScenemaColors.dark(seedColor: seed)),
        ]) {
          expect(
            ScenemaThemeConfig.contrastRatio(c.textPrimary, c.background),
            greaterThanOrEqualTo(4.5),
            reason: '$label textPrimary vs background for $hex',
          );
          expect(
            ScenemaThemeConfig.contrastRatio(c.textPrimary, c.surface),
            greaterThanOrEqualTo(4.5),
            reason: '$label textPrimary vs surface for $hex',
          );
          expect(
            ScenemaThemeConfig.contrastRatio(c.textSecondary, c.surface),
            greaterThanOrEqualTo(4.5),
            reason: '$label textSecondary vs surface for $hex',
          );
          expect(
            ScenemaThemeConfig.contrastRatio(
              c.textSecondary,
              c.highlightContainer,
            ),
            greaterThanOrEqualTo(4.5),
            reason: '$label textSecondary vs highlightContainer for $hex',
          );
          expect(
            ScenemaThemeConfig.contrastRatio(c.onPrimary, c.primary),
            greaterThanOrEqualTo(4.5),
            reason: '$label onPrimary vs primary for $hex',
          );
          expect(
            ScenemaThemeConfig.contrastRatio(c.ratingStar, c.surface),
            greaterThanOrEqualTo(4.5),
            reason: '$label ratingStar vs surface for $hex',
          );
          expect(
            ScenemaThemeConfig.contrastRatio(c.ratingStar, c.elevatedSurface),
            greaterThanOrEqualTo(4.5),
            reason: '$label ratingStar vs elevatedSurface for $hex',
          );
          expect(
            ScenemaThemeConfig.contrastRatio(c.primary, c.background),
            greaterThanOrEqualTo(4.5),
            reason: '$label primary vs background for $hex',
          );
          expect(
            ScenemaThemeConfig.contrastRatio(c.primary, c.elevatedSurface),
            greaterThanOrEqualTo(4.5),
            reason: '$label primary vs elevatedSurface for $hex',
          );
        }
      }
    });

    testWidgets(
      'ChoiceChip and FilterChip selected label color resolves to onPrimary',
      (tester) async {
        for (final (label, theme) in <(String, ThemeData)>[
          ('light', AppTheme.light()),
          ('dark', AppTheme.dark()),
        ]) {
          final colors = theme.extension<ScenemaColors>()!;
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: Wrap(
                  children: <Widget>[
                    ChoiceChip(
                      label: const Text('Choice'),
                      selected: true,
                      onSelected: (_) {},
                    ),
                    FilterChip(
                      label: const Text('Filter'),
                      selected: true,
                      onSelected: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final choiceStyle = DefaultTextStyle.of(
            tester.element(find.text('Choice')),
          ).style;
          final filterStyle = DefaultTextStyle.of(
            tester.element(find.text('Filter')),
          ).style;
          expect(choiceStyle.color, colors.onPrimary, reason: '$label choice');
          expect(filterStyle.color, colors.onPrimary, reason: '$label filter');
          expect(theme.chipTheme.checkmarkColor, colors.onPrimary);
        }
      },
    );
  });

  group('AppLocalizations', () {
    const expectedAttribution =
        'This product uses the TMDB API but is not endorsed or certified by TMDB.';

    testWidgets('resolves English strings, Review rename, and TMDB attribution',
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
      expect(l10n.navTags, 'Tags');
      expect(l10n.navSettings, 'Settings');
      expect(l10n.actionDelete, 'Delete');
      expect(l10n.statusWatched, 'Watched');
      expect(l10n.notesTitle, 'Review');
      expect(l10n.notesEmpty, 'No review yet');
      expect(l10n.statsTotalWithNotes, 'With Reviews');
      expect(l10n.tmdbAttribution, expectedAttribution);
    });

    testWidgets(
      'resolves Indonesian strings, Review rename, and TMDB attribution',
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
        expect(l10n.navTags, 'Tag');
        expect(l10n.navSettings, 'Settings');
        expect(l10n.actionDelete, 'Hapus');
        expect(l10n.statusWatched, 'Selesai');
        expect(l10n.notesTitle, 'Review');
        expect(l10n.notesEmpty, 'Belum ada review');
        expect(l10n.statsTotalWithNotes, 'Dengan Review');
        expect(l10n.tmdbAttribution, expectedAttribution);
      },
    );
  });
}
