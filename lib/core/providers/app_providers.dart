import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/backup/backup_archive_service.dart';
import '../../data/backup/backup_coordinator.dart';
import '../../data/backup/cloud_backup_client.dart';
import '../../data/backup/google_drive_backup_service.dart';
import '../../data/backup/local_backup_controller.dart';
import '../../data/db/database_helper.dart';
import '../../data/db/repositories/media_repository.dart';
import '../../data/db/repositories/stats_repository.dart';
import '../../data/db/repositories/tag_repository.dart';
import '../../data/storage/poster_storage_service.dart';
import '../../data/tmdb/tmdb_service.dart';
import '../../features/home/home_providers.dart';
import '../config/app_config.dart';
import '../theme/scenema_theme_config.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden.');
});

final databaseHelperProvider = Provider<DatabaseHelper>((ref) {
  throw UnimplementedError('databaseHelperProvider must be overridden.');
});

final posterStorageServiceProvider = Provider<PosterStorageService>((ref) {
  throw UnimplementedError('posterStorageServiceProvider must be overridden.');
});

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  return MediaRepository(ref.watch(databaseHelperProvider));
});

final tagRepositoryProvider = Provider<TagRepository>((ref) {
  return TagRepository(ref.watch(databaseHelperProvider));
});

final statsRepositoryProvider = Provider<StatsRepository>((ref) {
  return StatsRepository(ref.watch(databaseHelperProvider));
});

final tempDirectoryProvider = Provider<Future<Directory> Function()>((ref) {
  return getTemporaryDirectory;
});

final backupArchiveServiceProvider = Provider<BackupArchiveService>((ref) {
  return BackupArchiveService(
    databaseHelper: ref.watch(databaseHelperProvider),
    mediaRepository: ref.watch(mediaRepositoryProvider),
    posterStorageService: ref.watch(posterStorageServiceProvider),
    getTempDir: ref.watch(tempDirectoryProvider),
  );
});

final localBackupControllerProvider = Provider<LocalBackupController>((ref) {
  return LocalBackupController(
    archiveService: ref.watch(backupArchiveServiceProvider),
    getTempDir: ref.watch(tempDirectoryProvider),
  );
});

final cloudBackupClientProvider = Provider<CloudBackupClient>((ref) {
  return GoogleDriveBackupService(
    serverClientId: AppConfig.googleWebClientId,
  );
});

final backupCoordinatorProvider =
    StateNotifierProvider<BackupCoordinator, DriveBackupState>((ref) {
      final prefs = ref.watch(sharedPreferencesProvider);
      final cloudClient = ref.watch(cloudBackupClientProvider);
      final archiveService = ref.watch(backupArchiveServiceProvider);
      final mediaRepo = ref.watch(mediaRepositoryProvider);
      final tagRepo = ref.watch(tagRepositoryProvider);
      final posterStorage = ref.watch(posterStorageServiceProvider);
      final getTempDir = ref.watch(tempDirectoryProvider);

      Stream<List<ConnectivityResult>>? connectivityStream;
      try {
        connectivityStream = Connectivity().onConnectivityChanged;
      } catch (_) {
        connectivityStream = null;
      }

      return BackupCoordinator(
        cloudClient: cloudClient,
        archiveService: archiveService,
        mediaRepository: mediaRepo,
        prefs: prefs,
        connectivityStream: connectivityStream,
        getTempDir: getTempDir,
        getAppVersion: () => ref.read(appVersionProvider.future),
        onDataRestored: () async {
          posterStorage.invalidateFileCache();
          unawaited(posterStorage.warmFileCache());
          try {
            PaintingBinding.instance.imageCache.clear();
            PaintingBinding.instance.imageCache.clearLiveImages();
          } catch (_) {
            // Image cache may be unavailable in pure unit tests.
          }
          try {
            final selectedTagId = ref.read(entryFilterProvider).tagId;
            if (selectedTagId != null) {
              final tags = await tagRepo.getAllTags();
              final stillExists = tags.any((tag) => tag.id == selectedTagId);
              if (!stillExists) {
                ref.read(entryFilterProvider.notifier).clearTag();
              }
            }
          } on StateError {
            // ProviderScope may already be disposed in teardown.
          } catch (_) {}
          try {
            ref.read(dataVersionProvider.notifier).state++;
          } on StateError {
            // ProviderScope may already be disposed in teardown.
          }
        },
      );
    });

final appVersionProvider = FutureProvider<String>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    final version = info.version.trim();
    return version.isEmpty ? '1.0.0' : version;
  } catch (_) {
    return '1.0.0';
  }
});

final tmdbServiceProvider = Provider<TmdbService>((ref) {
  final service = TmdbService(apiKey: AppConfig.tmdbApiKey);
  ref.onDispose(service.dispose);
  return service;
});

final connectivityCheckerProvider = Provider<Future<bool> Function()>((ref) {
  return () async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((result) => result != ConnectivityResult.none);
    } catch (_) {
      return true;
    }
  };
});

class LocaleOverrideNotifier extends StateNotifier<Locale?> {
  LocaleOverrideNotifier(this._prefs) : super(_readInitialLocale(_prefs));

  static const String _prefsKey = 'locale_override';

  final SharedPreferences _prefs;

  static Locale? _readInitialLocale(SharedPreferences prefs) {
    final code = prefs.getString(_prefsKey);
    return switch (code) {
      'id' => const Locale('id'),
      'en' => const Locale('en'),
      _ => null,
    };
  }

  Future<void> setLocale(Locale? locale) {
    return setLocaleCode(locale?.languageCode);
  }

  Future<void> setLocaleCode(String? code) async {
    if (code == null) {
      state = null;
      await _prefs.remove(_prefsKey);
      return;
    }
    if (code != 'id' && code != 'en') {
      throw ArgumentError.value(
        code,
        'code',
        'Supported locale codes are "id", "en", or null.',
      );
    }
    state = Locale(code);
    await _prefs.setString(_prefsKey, code);
  }
}

final localeOverrideProvider =
    StateNotifierProvider<LocaleOverrideNotifier, Locale?>((ref) {
      return LocaleOverrideNotifier(ref.watch(sharedPreferencesProvider));
    });

class OnboardingNotifier extends StateNotifier<bool> {
  OnboardingNotifier(this._prefs)
    : super(_prefs.getBool(_prefsKey) ?? false);

  static const String _prefsKey = 'onboarding_complete';

  final SharedPreferences _prefs;

  Future<void> completeOnboarding() async {
    state = true;
    await _prefs.setBool(_prefsKey, true);
  }
}

final onboardingCompleteProvider =
    StateNotifierProvider<OnboardingNotifier, bool>((ref) {
      return OnboardingNotifier(ref.watch(sharedPreferencesProvider));
    });

final tutorialCompletedProvider =
    StateNotifierProvider<BoolPrefNotifier, bool>((ref) {
      return BoolPrefNotifier(
        ref.watch(sharedPreferencesProvider),
        prefsKey: 'tutorial_completed',
        defaultValue: false,
      );
    });

final tutorialReplayCounterProvider = StateProvider<int>((ref) => 0);

class BoolPrefNotifier extends StateNotifier<bool> {
  BoolPrefNotifier(
    this._prefs, {
    required this.prefsKey,
    required bool defaultValue,
  }) : super(_prefs.getBool(prefsKey) ?? defaultValue);

  final SharedPreferences _prefs;
  final String prefsKey;

  Future<void> setValue(bool value) async {
    state = value;
    await _prefs.setBool(prefsKey, value);
  }
}

final driveAutoBackupPrefProvider =
    StateNotifierProvider<BoolPrefNotifier, bool>((ref) {
      return BoolPrefNotifier(
        ref.watch(sharedPreferencesProvider),
        prefsKey: 'drive_auto_backup',
        defaultValue: true,
      );
    });

final driveWifiOnlyPrefProvider =
    StateNotifierProvider<BoolPrefNotifier, bool>((ref) {
      return BoolPrefNotifier(
        ref.watch(sharedPreferencesProvider),
        prefsKey: 'drive_wifi_only',
        defaultValue: true,
      );
    });

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier(this._prefs) : super(_readInitial(_prefs));

  static const String prefsKey = 'theme_mode';

  final SharedPreferences _prefs;

  static ThemeMode _readInitial(SharedPreferences prefs) {
    return switch (prefs.getString(prefsKey)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final serialized = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _prefs.setString(prefsKey, serialized);
  }
}

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
      return ThemeModeNotifier(ref.watch(sharedPreferencesProvider));
    });

class ThemeSeedColorNotifier extends StateNotifier<Color> {
  ThemeSeedColorNotifier(this._prefs) : super(_readInitial(_prefs));

  static const String prefsKey = 'theme_seed_color';

  final SharedPreferences _prefs;

  static Color _readInitial(SharedPreferences prefs) {
    final stored = prefs.getInt(prefsKey);
    if (stored == null) {
      return ScenemaThemeConfig.defaultSeedColor;
    }
    return Color(stored);
  }

  Future<void> setSeedColor(Color color) async {
    final opaque = Color(color.toARGB32() | 0xFF000000);
    state = opaque;
    await _prefs.setInt(prefsKey, opaque.toARGB32());
  }

  Future<void> resetToDefault() =>
      setSeedColor(ScenemaThemeConfig.defaultSeedColor);
}

final themeSeedColorProvider =
    StateNotifierProvider<ThemeSeedColorNotifier, Color>((ref) {
      return ThemeSeedColorNotifier(ref.watch(sharedPreferencesProvider));
    });

final dataVersionProvider = StateProvider<int>((ref) => 0);

void bumpDataVersion(ProviderContainer container) {
  try {
    container.read(dataVersionProvider.notifier).state++;
  } on StateError {
    // ProviderScope may already be disposed in teardown.
  }
}

void recordLocalDataMutation(ProviderContainer container) {
  bumpDataVersion(container);
  try {
    container.read(backupCoordinatorProvider.notifier).notifyDataChanged();
  } on StateError {
    // ProviderScope may already be disposed in teardown.
  }
}
