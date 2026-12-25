import 'dart:async';

import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/config/app_image_cache.dart';
import 'core/providers/app_providers.dart';
import 'core/theme/app_theme.dart';
import 'data/db/database_helper.dart';
import 'data/storage/poster_storage_service.dart';
import 'features/onboarding/welcome_screen.dart';
import 'features/shell/main_shell.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  PaintingBinding.instance.imageCache.maximumSizeBytes =
      AppImageCache.maxCacheBytes;
  PaintingBinding.instance.imageCache.maximumSize =
      AppImageCache.maxCacheEntries;

  final prefs = await SharedPreferences.getInstance();
  final appDocDir = await getApplicationDocumentsDirectory();
  final dbHelper = DatabaseHelper(
    dbPath: p.join(appDocDir.path, 'scenema.db'),
  );
  final posterStorage = PosterStorageService(
    postersDirPath: p.join(appDocDir.path, 'posters'),
  );
  unawaited(posterStorage.warmFileCache());

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseHelperProvider.overrideWithValue(dbHelper),
        posterStorageServiceProvider.overrideWithValue(posterStorage),
      ],
      child: const ScenemaApp(),
    ),
  );
}

class ScenemaApp extends ConsumerWidget {
  const ScenemaApp({super.key, this.onConnectDrive});

  final VoidCallback? onConnectDrive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localeOverride = ref.watch(localeOverrideProvider);
    final onboardingComplete = ref.watch(onboardingCompleteProvider);
    final themeMode = ref.watch(themeModeProvider);
    final seedColor = ref.watch(themeSeedColorProvider);

    return MaterialApp(
      title: 'Scenema',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(seedColor: seedColor),
      darkTheme: AppTheme.dark(seedColor: seedColor),
      themeMode: themeMode,
      locale: localeOverride,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        ...AppLocalizations.localizationsDelegates,
        FlutterQuillLocalizations.delegate,
      ],
      supportedLocales: const <Locale>[Locale('en'), Locale('id')],
      localeResolutionCallback: (locale, supportedLocales) {
        if (locale?.languageCode == 'id') {
          return const Locale('id');
        }
        return const Locale('en');
      },
      home: onboardingComplete
          ? const MainShell()
          : WelcomeScreen(onConnectDrive: onConnectDrive),
    );
  }
}
