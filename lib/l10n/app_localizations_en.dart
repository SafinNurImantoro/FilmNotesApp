// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Scenema';

  @override
  String get appTagline =>
      'Your Personal Cinema Journal — Watch. Write. Remember.';

  @override
  String get welcomeTitle => 'SCENEMA.';

  @override
  String get welcomeStartWithoutAccount => 'Get Started (No Account)';

  @override
  String get welcomeConnectDrive => 'Connect Google Drive';

  @override
  String get welcomeRestoreFoundTitle => 'Backup Found';

  @override
  String welcomeRestoreFoundBody(int count) {
    return 'We found a Google Drive backup with $count entries. Restore it now?';
  }

  @override
  String get navHome => 'Home';

  @override
  String get navStats => 'Stats';

  @override
  String get navSettings => 'Settings';

  @override
  String get navTags => 'Tags';

  @override
  String get homeSubtitle => 'Watch. Write. Remember.';

  @override
  String get homeFilterSortTitle => 'Filter & Sort';

  @override
  String get homeLongPressHint =>
      'Long-press a poster to Edit, Favorite, or Delete.';

  @override
  String entryDeletedSnack(String title) {
    return 'Deleted \"$title\"';
  }

  @override
  String get actionUndo => 'Undo';

  @override
  String get tutorialStep1Title => 'Add Movies & Series';

  @override
  String get tutorialStep1Body =>
      'Tap this + button to search titles on TMDB automatically or add them manually.';

  @override
  String get tutorialStep2Title => 'Filters & Upcoming';

  @override
  String get tutorialStep2Body =>
      'Filter by type, favorites, Upcoming, or tag. Tap Filter & Sort at the top right to sort and see the 4 status icons.';

  @override
  String get tutorialStep3Title => 'Status Icons & Poster Actions';

  @override
  String get tutorialStep3Body =>
      'Long-press any poster to Edit, Favorite, or Delete — accidental deletes can be Undone. Open details to rate and read Reviews.';

  @override
  String get tutorialStep4Title => 'Stats, Tags & Settings';

  @override
  String get tutorialStep4Body =>
      'Track watch habits in Stats, organize genres in Tags, and customize theme colors, language, & Google Drive backup in Settings.';

  @override
  String get tutorialNext => 'Next';

  @override
  String get tutorialBack => 'Back';

  @override
  String get tutorialDone => 'Got it';

  @override
  String get tutorialSkip => 'Skip';

  @override
  String get settingsReplayTutorial => 'Replay Tutorial';

  @override
  String get searchHint => 'Search titles or reviews...';

  @override
  String get filterAll => 'All';

  @override
  String get filterMovie => 'Movies';

  @override
  String get filterSeries => 'Series';

  @override
  String get filterFavorites => 'Favorites';

  @override
  String get statusAll => 'All Status';

  @override
  String get statusWatched => 'Watched';

  @override
  String get statusWatching => 'Watching';

  @override
  String get statusWantToWatch => 'Want to Watch';

  @override
  String get statusUpcoming => 'Upcoming';

  @override
  String get sortLabel => 'Sort';

  @override
  String get sortNewest => 'Newest';

  @override
  String get sortHighestRated => 'Highest Rated';

  @override
  String get sortTitleAsc => 'Title A–Z';

  @override
  String get sortYear => 'Release Year';

  @override
  String get homeAddEntry => 'Add Entry';

  @override
  String get homeEmptyTitle => 'No entries yet';

  @override
  String get homeEmptySubtitle =>
      'Start logging the movies and series you watch, rate, and remember.';

  @override
  String get actionEdit => 'Edit';

  @override
  String get actionFavorite => 'Favorite';

  @override
  String get actionUnfavorite => 'Remove Favorite';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionSave => 'Save';

  @override
  String get actionConfirm => 'Confirm';

  @override
  String get actionRetry => 'Retry';

  @override
  String detailMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get detailReadMore => 'Read more';

  @override
  String get detailShowLess => 'Show less';

  @override
  String get detailNotRated => 'Not rated';

  @override
  String get detailDeleteTitle => 'Delete Entry?';

  @override
  String detailDeleteBody(String title) {
    return 'This will remove \"$title\" and its review from your device.';
  }

  @override
  String get notesTitle => 'Review';

  @override
  String notesLastEdited(String time) {
    return 'Last edited: $time';
  }

  @override
  String get notesHint => 'Write your review, favorite scenes, or quotes...';

  @override
  String get notesEmpty => 'No review yet';

  @override
  String get entryNewTitle => 'Add Entry';

  @override
  String get entryEditTitle => 'Edit Entry';

  @override
  String get entrySearchTmdbHint => 'Search movie or series on TMDB...';

  @override
  String get entryAddManual => 'Add Manually';

  @override
  String get entryAlreadyInCollection => 'Already in collection';

  @override
  String get entryFieldTitle => 'Title';

  @override
  String get entryFieldTitleRequired => 'Title is required';

  @override
  String get entryFieldType => 'Type';

  @override
  String get entryFieldStatus => 'Status';

  @override
  String get entryFieldRating => 'Personal Rating';

  @override
  String get entryFieldWatchedDate => 'Watched Date';

  @override
  String get entryFieldReleaseYear => 'Release Year';

  @override
  String get entryFieldRuntime => 'Runtime (minutes)';

  @override
  String get entryFieldTags => 'Genres / Tags';

  @override
  String get entryFieldSynopsis => 'Synopsis';

  @override
  String get entryAddTag => 'Add Tag';

  @override
  String get entryPickPoster => 'Choose Poster';

  @override
  String get entryRemovePoster => 'Remove Poster';

  @override
  String get entryTmdbNotConfigured =>
      'TMDB API key is not configured. You can still add entries manually.';

  @override
  String get entryOfflineBanner =>
      'You are offline. You can still add entries manually.';

  @override
  String get entrySearchEmpty => 'No results found on TMDB.';

  @override
  String get entrySearchPrompt =>
      'Type a title to search TMDB, or add manually.';

  @override
  String get entrySearchError =>
      'Failed to search TMDB. Please try again or add manually.';

  @override
  String get entryDetailsError => 'Failed to load details from TMDB.';

  @override
  String get entryImageDownloadFailed =>
      'Entry saved, but poster/backdrop could not be downloaded.';

  @override
  String get entryPosterSaveFailed =>
      'Entry saved, but the selected poster could not be processed.';

  @override
  String get entryTagNameHint => 'New tag name';

  @override
  String get entryInvalidYear => 'Enter a valid 4-digit year';

  @override
  String get entryInvalidRuntime => 'Enter a positive number of minutes';

  @override
  String get entryDuplicateExists =>
      'This TMDB title is already in your collection.';

  @override
  String get entryClearDate => 'Clear date';

  @override
  String get statsTotalWatched => 'Total Watched';

  @override
  String get statsAverageRating => 'Average Rating';

  @override
  String get statsTotalFavorites => 'Favorites';

  @override
  String get statsTotalWithNotes => 'With Reviews';

  @override
  String get statsStatusDistribution => 'Status Distribution';

  @override
  String get statsTopGenres => 'Top 5 Genres / Tags';

  @override
  String get statsTopGenresAllFallback =>
      'Based on all entries (no watched entries yet)';

  @override
  String get statsMonthlyActivity => 'Monthly Activity';

  @override
  String get statsNoData => 'Not enough data yet';

  @override
  String get statsMonths6 => '6M';

  @override
  String get statsMonths12 => '12M';

  @override
  String statsMovieSeriesSplit(int movies, int series) {
    return '$movies Movies • $series Series';
  }

  @override
  String get statsNoMonthlyData => 'No watched activity in this period';

  @override
  String get statsNoTagsYet => 'No tags assigned yet';

  @override
  String get manageTagsEmpty => 'No tags yet. Tap + to add one.';

  @override
  String get manageTagsRenameTitle => 'Rename Tag';

  @override
  String get manageTagsDeleteTitle => 'Delete Tag?';

  @override
  String manageTagsDeleteBody(String name) {
    return 'Remove \"$name\" from all entries? This cannot be undone.';
  }

  @override
  String get manageTagsDuplicateError => 'A tag with this name already exists.';

  @override
  String get manageTagsEmptyError => 'Tag name cannot be empty.';

  @override
  String get manageTagsSaveError => 'Could not save tag. Please try again.';

  @override
  String get manageTagsDeleteError => 'Could not delete tag. Please try again.';

  @override
  String get manageTagsDefaultBadge => 'Default';

  @override
  String get settingsBackupComingSoon =>
      'Backup feature will be available soon.';

  @override
  String get settingsDriveBackup => 'Google Drive Backup';

  @override
  String get settingsDriveConnected => 'Connected';

  @override
  String get settingsDriveDisconnected => 'Not connected';

  @override
  String get settingsDriveReconnectNeeded =>
      'Session expired — reconnect to continue backup';

  @override
  String get settingsDriveAutoBackup => 'Auto-Backup';

  @override
  String get settingsDriveWifiOnly => 'Wi-Fi Only';

  @override
  String get settingsDriveBackupNow => 'Backup Now';

  @override
  String get settingsDriveRestore => 'Restore from Google Drive';

  @override
  String get settingsDriveConnect => 'Connect Account';

  @override
  String get settingsDriveDisconnect => 'Disconnect';

  @override
  String settingsDriveLastBackup(String time, int count) {
    return 'Last backup: $time ($count entries)';
  }

  @override
  String get settingsDrivePrevAvailable => 'Previous safety backup available';

  @override
  String get settingsDriveReconnect => 'Reconnect';

  @override
  String get settingsDriveBackupSuccess => 'Backup uploaded to Google Drive';

  @override
  String get settingsDriveBackupFailed => 'Backup failed. Marked as pending.';

  @override
  String get settingsDriveNoBackupFound => 'No backup found in Google Drive.';

  @override
  String get settingsDriveConnectFailed => 'Could not connect to Google Drive.';

  @override
  String get settingsDriveDeferredNote =>
      'Auto-backup paused after local import. Tap Backup Now to resume.';

  @override
  String get settingsLocalBackup => 'Local Backup (Offline)';

  @override
  String get settingsExportZip => 'Export Backup (.zip)';

  @override
  String get settingsImportZip => 'Import Backup (.zip)';

  @override
  String get settingsExportFailed => 'Failed to export backup.';

  @override
  String get settingsImportInvalid => 'Invalid or incompatible backup archive.';

  @override
  String get settingsManageTags => 'Manage Tags';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsThemeMode => 'Theme Mode';

  @override
  String get settingsThemeSystem => 'Follow Device';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsThemeColor => 'Theme Color';

  @override
  String get settingsThemeCustomColor => 'Custom';

  @override
  String get settingsThemeCustomPickerTitle => 'Custom Theme Color';

  @override
  String get settingsThemeHue => 'Hue';

  @override
  String get settingsThemeSaturation => 'Saturation';

  @override
  String get settingsThemeLightness => 'Brightness';

  @override
  String get settingsThemeReset => 'Reset Default';

  @override
  String get settingsThemePreview => 'Live Preview';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageSystem => 'Follow Device';

  @override
  String get settingsLanguageId => 'Bahasa Indonesia';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get backupConflictTitle => 'Backup Conflict Detected';

  @override
  String get backupConflictBody =>
      'Both your device and Google Drive already have data. Choose which version to keep.';

  @override
  String backupConflictLocalCount(int count) {
    return 'On this device: $count entries';
  }

  @override
  String backupConflictRemoteCount(int count, String date) {
    return 'In Google Drive: $count entries ($date)';
  }

  @override
  String get backupConflictRestoreDrive => 'Restore from Drive';

  @override
  String get backupConflictKeepLocal => 'Backup Local Data to Drive';

  @override
  String get backupPostImportTitle => 'Sync Imported Data?';

  @override
  String get backupPostImportBody =>
      'Your local data was restored from a .zip file. Upload it to Google Drive now, or pause auto-backup until you back up manually?';

  @override
  String get backupPostImportUploadNow => 'Upload Now';

  @override
  String get backupPostImportPauseAuto => 'Pause Auto-Backup';

  @override
  String get backupRestoreConfirmTitle => 'Restore Backup?';

  @override
  String backupRestoreConfirmBody(String date, int count) {
    return 'This will replace local data with backup from $date ($count entries).';
  }

  @override
  String get backupRestoreSuccess => 'Backup restored successfully';

  @override
  String get backupRestoreFailed =>
      'Failed to restore backup. Previous data has been preserved.';

  @override
  String get backupPending => 'Pending backup';

  @override
  String get aboutTitle => 'About';

  @override
  String aboutVersion(String version) {
    return 'Version $version';
  }

  @override
  String get tmdbAttribution =>
      'This product uses the TMDB API but is not endorsed or certified by TMDB.';
}
