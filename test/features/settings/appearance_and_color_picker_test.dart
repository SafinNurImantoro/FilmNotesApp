import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scenema/core/providers/app_providers.dart';
import 'package:scenema/core/theme/app_theme.dart';
import 'package:scenema/features/settings/widgets/appearance_section.dart';
import 'package:scenema/features/settings/widgets/color_picker_sheet.dart';
import 'package:scenema/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Theme providers persistence', () {
    test('defaults to ThemeMode.system and Lumi Lavender and persists changes',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      final container1 = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container1.dispose);

      expect(container1.read(themeModeProvider), ThemeMode.system);
      expect(
        container1.read(themeSeedColorProvider).toARGB32(),
        ScenemaThemeConfig.defaultSeedColor.toARGB32(),
      );

      await container1
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.light);
      const custom = Color(0xFF2E8B57);
      await container1
          .read(themeSeedColorProvider.notifier)
          .setSeedColor(custom);

      final container2 = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container2.dispose);

      expect(container2.read(themeModeProvider), ThemeMode.light);
      expect(
        container2.read(themeSeedColorProvider).toARGB32(),
        custom.toARGB32(),
      );

      await container2.read(themeSeedColorProvider.notifier).resetToDefault();
      expect(
        container2.read(themeSeedColorProvider).toARGB32(),
        ScenemaThemeConfig.defaultSeedColor.toARGB32(),
      );
    });
  });

  group('AppearanceSection & ColorPickerSheet', () {
    Widget buildApp(SharedPreferences prefs, {Locale locale = const Locale('id')}) {
      return ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: Consumer(
          builder: (context, ref, _) {
            final mode = ref.watch(themeModeProvider);
            final seed = ref.watch(themeSeedColorProvider);
            return MaterialApp(
              locale: locale,
              theme: AppTheme.light(seedColor: seed),
              darkTheme: AppTheme.dark(seedColor: seed),
              themeMode: mode,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.all(16),
                  child: AppearanceSection(),
                ),
              ),
            );
          },
        ),
      );
    }

    testWidgets(
      'switches theme mode, selects preset, and saves custom color',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();

        await tester.pumpWidget(buildApp(prefs));
        await tester.pumpAndSettle();

        expect(find.text('Tampilan'), findsOneWidget);

        await tester.tap(find.byKey(const Key('theme_mode_light')));
        await tester.pumpAndSettle();
        expect(prefs.getString(ThemeModeNotifier.prefsKey), 'light');

        await tester.tap(find.byKey(const Key('theme_mode_dark')));
        await tester.pumpAndSettle();
        expect(prefs.getString(ThemeModeNotifier.prefsKey), 'dark');

        await tester.tap(find.byKey(const Key('theme_mode_system')));
        await tester.pumpAndSettle();
        expect(prefs.getString(ThemeModeNotifier.prefsKey), 'system');

        await tester.tap(find.byKey(const Key('theme_preset_matcha_sage')));
        await tester.pumpAndSettle();
        expect(
          prefs.getInt(ThemeSeedColorNotifier.prefsKey),
          const Color(0xFF2E8B57).toARGB32(),
        );
        expect(find.text('Matcha'), findsOneWidget);

        await tester.tap(find.byKey(const Key('theme_color_custom_button')));
        await tester.pumpAndSettle();
        expect(find.byType(ColorPickerSheet), findsOneWidget);

        final hueSlider = find.byKey(const Key('color_picker_hue_slider'));
        await tester.drag(hueSlider, const Offset(80, 0));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('color_picker_save_button')));
        await tester.pumpAndSettle();
        expect(find.byType(ColorPickerSheet), findsNothing);
        expect(
          prefs.getInt(ThemeSeedColorNotifier.prefsKey),
          isNot(const Color(0xFF2E8B57).toARGB32()),
        );

        await tester.tap(find.byKey(const Key('theme_color_custom_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('color_picker_reset_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('color_picker_save_button')));
        await tester.pumpAndSettle();

        expect(
          prefs.getInt(ThemeSeedColorNotifier.prefsKey),
          ScenemaThemeConfig.defaultSeedColor.toARGB32(),
        );
      },
    );

    testWidgets(
      'ColorPickerSheet renders cleanly at 360x640 with 2.0x text scale',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(360, 640);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(2.0),
            ),
            child: MaterialApp(
              locale: const Locale('id'),
              theme: AppTheme.light(),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(
                body: ColorPickerSheet(
                  initialColor: ScenemaThemeConfig.defaultSeedColor,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pilih Warna Tema'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ColorPickerSheet preserves exact preset RGB when saved without dragging',
      (tester) async {
        const slateInk = Color(0xFF475569);
        Color? result;

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('id'),
            theme: AppTheme.light(seedColor: slateInk),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    result = await ColorPickerSheet.show(
                      context,
                      initialColor: slateInk,
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('color_picker_save_button')));
        await tester.pumpAndSettle();

        expect(result?.toARGB32(), slateInk.toARGB32());
      },
    );
  });
}
