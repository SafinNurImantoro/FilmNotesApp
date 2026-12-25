import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_id.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('id'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Scenema'**
  String get appName;

  /// No description provided for @appTagline.
  ///
  /// In en, this message translates to:
  /// **'Your Personal Cinema Journal — Watch. Write. Remember.'**
  String get appTagline;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'SCENEMA.'**
  String get welcomeTitle;

  /// No description provided for @welcomeStartWithoutAccount.
  ///
  /// In en, this message translates to:
  /// **'Get Started (No Account)'**
  String get welcomeStartWithoutAccount;

  /// No description provided for @welcomeConnectDrive.
  ///
  /// In en, this message translates to:
  /// **'Connect Google Drive'**
  String get welcomeConnectDrive;

  /// No description provided for @welcomeRestoreFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'Backup Found'**
  String get welcomeRestoreFoundTitle;

  /// No description provided for @welcomeRestoreFoundBody.
  ///
  /// In en, this message translates to:
  /// **'We found a Google Drive backup with {count} entries. Restore it now?'**
  String welcomeRestoreFoundBody(int count);

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navStats.
  ///
  /// In en, this message translates to:
  /// **'Stats'**
  String get navStats;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @navTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get navTags;

  /// No description provided for @homeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Watch. Write. Remember.'**
  String get homeSubtitle;

  /// No description provided for @homeFilterSortTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter & Sort'**
  String get homeFilterSortTitle;

  /// No description provided for @homeLongPressHint.
  ///
  /// In en, this message translates to:
  /// **'Long-press a poster to Edit, Favorite, or Delete.'**
  String get homeLongPressHint;

  /// No description provided for @entryDeletedSnack.
  ///
  /// In en, this message translates to:
  /// **'Deleted \"{title}\"'**
  String entryDeletedSnack(String title);

  /// No description provided for @actionUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get actionUndo;

  /// No description provided for @tutorialStep1Title.
  ///
  /// In en, this message translates to:
  /// **'Add Movies & Series'**
  String get tutorialStep1Title;

  /// No description provided for @tutorialStep1Body.
  ///
  /// In en, this message translates to:
  /// **'Tap this + button to search titles on TMDB automatically or add them manually.'**
  String get tutorialStep1Body;

  /// No description provided for @tutorialStep2Title.
  ///
  /// In en, this message translates to:
  /// **'Filters & Upcoming'**
  String get tutorialStep2Title;

  /// No description provided for @tutorialStep2Body.
  ///
  /// In en, this message translates to:
  /// **'Filter by type, favorites, Upcoming, or tag. Tap Filter & Sort at the top right to sort and see the 4 status icons.'**
  String get tutorialStep2Body;

  /// No description provided for @tutorialStep3Title.
  ///
  /// In en, this message translates to:
  /// **'Status Icons & Poster Actions'**
  String get tutorialStep3Title;

  /// No description provided for @tutorialStep3Body.
  ///
  /// In en, this message translates to:
  /// **'Long-press any poster to Edit, Favorite, or Delete — accidental deletes can be Undone. Open details to rate and read Reviews.'**
  String get tutorialStep3Body;

  /// No description provided for @tutorialStep4Title.
  ///
  /// In en, this message translates to:
  /// **'Stats, Tags & Settings'**
  String get tutorialStep4Title;

  /// No description provided for @tutorialStep4Body.
  ///
  /// In en, this message translates to:
  /// **'Track watch habits in Stats, organize genres in Tags, and customize theme colors, language, & Google Drive backup in Settings.'**
  String get tutorialStep4Body;

  /// No description provided for @tutorialNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get tutorialNext;

  /// No description provided for @tutorialBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get tutorialBack;

  /// No description provided for @tutorialDone.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get tutorialDone;

  /// No description provided for @tutorialSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get tutorialSkip;

  /// No description provided for @settingsReplayTutorial.
  ///
  /// In en, this message translates to:
  /// **'Replay Tutorial'**
  String get settingsReplayTutorial;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search titles or reviews...'**
  String get searchHint;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterMovie.
  ///
  /// In en, this message translates to:
  /// **'Movies'**
  String get filterMovie;

  /// No description provided for @filterSeries.
  ///
  /// In en, this message translates to:
  /// **'Series'**
  String get filterSeries;

  /// No description provided for @filterFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get filterFavorites;

  /// No description provided for @statusAll.
  ///
  /// In en, this message translates to:
  /// **'All Status'**
  String get statusAll;

  /// No description provided for @statusWatched.
  ///
  /// In en, this message translates to:
  /// **'Watched'**
  String get statusWatched;

  /// No description provided for @statusWatching.
  ///
  /// In en, this message translates to:
  /// **'Watching'**
  String get statusWatching;

  /// No description provided for @statusWantToWatch.
  ///
  /// In en, this message translates to:
  /// **'Want to Watch'**
  String get statusWantToWatch;

  /// No description provided for @statusUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get statusUpcoming;

  /// No description provided for @sortLabel.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get sortLabel;

  /// No description provided for @sortNewest.
  ///
  /// In en, this message translates to:
  /// **'Newest'**
  String get sortNewest;

  /// No description provided for @sortHighestRated.
  ///
  /// In en, this message translates to:
  /// **'Highest Rated'**
  String get sortHighestRated;

  /// No description provided for @sortTitleAsc.
  ///
  /// In en, this message translates to:
  /// **'Title A–Z'**
  String get sortTitleAsc;

  /// No description provided for @sortYear.
  ///
  /// In en, this message translates to:
  /// **'Release Year'**
  String get sortYear;

  /// No description provided for @homeAddEntry.
  ///
  /// In en, this message translates to:
  /// **'Add Entry'**
  String get homeAddEntry;

  /// No description provided for @homeEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No entries yet'**
  String get homeEmptyTitle;

  /// No description provided for @homeEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Start logging the movies and series you watch, rate, and remember.'**
  String get homeEmptySubtitle;

  /// No description provided for @actionEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get actionEdit;

  /// No description provided for @actionFavorite.
  ///
  /// In en, this message translates to:
  /// **'Favorite'**
  String get actionFavorite;

  /// No description provided for @actionUnfavorite.
  ///
  /// In en, this message translates to:
  /// **'Remove Favorite'**
  String get actionUnfavorite;

  /// No description provided for @actionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @actionSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// No description provided for @actionConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get actionConfirm;

  /// No description provided for @actionRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get actionRetry;

  /// No description provided for @detailMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String detailMinutes(int minutes);

  /// No description provided for @detailReadMore.
  ///
  /// In en, this message translates to:
  /// **'Read more'**
  String get detailReadMore;

  /// No description provided for @detailShowLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get detailShowLess;

  /// No description provided for @detailNotRated.
  ///
  /// In en, this message translates to:
  /// **'Not rated'**
  String get detailNotRated;

  /// No description provided for @detailDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Entry?'**
  String get detailDeleteTitle;

  /// No description provided for @detailDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This will remove \"{title}\" and its review from your device.'**
  String detailDeleteBody(String title);

  /// No description provided for @notesTitle.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get notesTitle;

  /// No description provided for @notesLastEdited.
  ///
  /// In en, this message translates to:
  /// **'Last edited: {time}'**
  String notesLastEdited(String time);

  /// No description provided for @notesHint.
  ///
  /// In en, this message translates to:
  /// **'Write your review, favorite scenes, or quotes...'**
  String get notesHint;

  /// No description provided for @notesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No review yet'**
  String get notesEmpty;

  /// No description provided for @entryNewTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Entry'**
  String get entryNewTitle;

  /// No description provided for @entryEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Entry'**
  String get entryEditTitle;

  /// No description provided for @entrySearchTmdbHint.
  ///
  /// In en, this message translates to:
  /// **'Search movie or series on TMDB...'**
  String get entrySearchTmdbHint;

  /// No description provided for @entryAddManual.
  ///
  /// In en, this message translates to:
  /// **'Add Manually'**
  String get entryAddManual;

  /// No description provided for @entryAlreadyInCollection.
  ///
  /// In en, this message translates to:
  /// **'Already in collection'**
  String get entryAlreadyInCollection;

  /// No description provided for @entryFieldTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get entryFieldTitle;

  /// No description provided for @entryFieldTitleRequired.
  ///
  /// In en, this message translates to:
  /// **'Title is required'**
  String get entryFieldTitleRequired;

  /// No description provided for @entryFieldType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get entryFieldType;

  /// No description provided for @entryFieldStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get entryFieldStatus;

  /// No description provided for @entryFieldRating.
  ///
  /// In en, this message translates to:
  /// **'Personal Rating'**
  String get entryFieldRating;

  /// No description provided for @entryFieldWatchedDate.
  ///
  /// In en, this message translates to:
  /// **'Watched Date'**
  String get entryFieldWatchedDate;

  /// No description provided for @entryFieldReleaseYear.
  ///
  /// In en, this message translates to:
  /// **'Release Year'**
  String get entryFieldReleaseYear;

  /// No description provided for @entryFieldRuntime.
  ///
  /// In en, this message translates to:
  /// **'Runtime (minutes)'**
  String get entryFieldRuntime;

  /// No description provided for @entryFieldTags.
  ///
  /// In en, this message translates to:
  /// **'Genres / Tags'**
  String get entryFieldTags;

  /// No description provided for @entryFieldSynopsis.
  ///
  /// In en, this message translates to:
  /// **'Synopsis'**
  String get entryFieldSynopsis;

  /// No description provided for @entryAddTag.
  ///
  /// In en, this message translates to:
  /// **'Add Tag'**
  String get entryAddTag;

  /// No description provided for @entryPickPoster.
  ///
  /// In en, this message translates to:
  /// **'Choose Poster'**
  String get entryPickPoster;

  /// No description provided for @entryRemovePoster.
  ///
  /// In en, this message translates to:
  /// **'Remove Poster'**
  String get entryRemovePoster;

  /// No description provided for @entryTmdbNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'TMDB API key is not configured. You can still add entries manually.'**
  String get entryTmdbNotConfigured;

  /// No description provided for @entryOfflineBanner.
  ///
  /// In en, this message translates to:
  /// **'You are offline. You can still add entries manually.'**
  String get entryOfflineBanner;

  /// No description provided for @entrySearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No results found on TMDB.'**
  String get entrySearchEmpty;

  /// No description provided for @entrySearchPrompt.
  ///
  /// In en, this message translates to:
  /// **'Type a title to search TMDB, or add manually.'**
  String get entrySearchPrompt;

  /// No description provided for @entrySearchError.
  ///
  /// In en, this message translates to:
  /// **'Failed to search TMDB. Please try again or add manually.'**
  String get entrySearchError;

  /// No description provided for @entryDetailsError.
  ///
  /// In en, this message translates to:
  /// **'Failed to load details from TMDB.'**
  String get entryDetailsError;

  /// No description provided for @entryImageDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Entry saved, but poster/backdrop could not be downloaded.'**
  String get entryImageDownloadFailed;

  /// No description provided for @entryPosterSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Entry saved, but the selected poster could not be processed.'**
  String get entryPosterSaveFailed;

  /// No description provided for @entryTagNameHint.
  ///
  /// In en, this message translates to:
  /// **'New tag name'**
  String get entryTagNameHint;

  /// No description provided for @entryInvalidYear.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid 4-digit year'**
  String get entryInvalidYear;

  /// No description provided for @entryInvalidRuntime.
  ///
  /// In en, this message translates to:
  /// **'Enter a positive number of minutes'**
  String get entryInvalidRuntime;

  /// No description provided for @entryDuplicateExists.
  ///
  /// In en, this message translates to:
  /// **'This TMDB title is already in your collection.'**
  String get entryDuplicateExists;

  /// No description provided for @entryClearDate.
  ///
  /// In en, this message translates to:
  /// **'Clear date'**
  String get entryClearDate;

  /// No description provided for @statsTotalWatched.
  ///
  /// In en, this message translates to:
  /// **'Total Watched'**
  String get statsTotalWatched;

  /// No description provided for @statsAverageRating.
  ///
  /// In en, this message translates to:
  /// **'Average Rating'**
  String get statsAverageRating;

  /// No description provided for @statsTotalFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get statsTotalFavorites;

  /// No description provided for @statsTotalWithNotes.
  ///
  /// In en, this message translates to:
  /// **'With Reviews'**
  String get statsTotalWithNotes;

  /// No description provided for @statsStatusDistribution.
  ///
  /// In en, this message translates to:
  /// **'Status Distribution'**
  String get statsStatusDistribution;

  /// No description provided for @statsTopGenres.
  ///
  /// In en, this message translates to:
  /// **'Top 5 Genres / Tags'**
  String get statsTopGenres;

  /// No description provided for @statsTopGenresAllFallback.
  ///
  /// In en, this message translates to:
  /// **'Based on all entries (no watched entries yet)'**
  String get statsTopGenresAllFallback;

  /// No description provided for @statsMonthlyActivity.
  ///
  /// In en, this message translates to:
  /// **'Monthly Activity'**
  String get statsMonthlyActivity;

  /// No description provided for @statsNoData.
  ///
  /// In en, this message translates to:
  /// **'Not enough data yet'**
  String get statsNoData;

  /// No description provided for @statsMonths6.
  ///
  /// In en, this message translates to:
  /// **'6M'**
  String get statsMonths6;

  /// No description provided for @statsMonths12.
  ///
  /// In en, this message translates to:
  /// **'12M'**
  String get statsMonths12;

  /// No description provided for @statsMovieSeriesSplit.
  ///
  /// In en, this message translates to:
  /// **'{movies} Movies • {series} Series'**
  String statsMovieSeriesSplit(int movies, int series);

  /// No description provided for @statsNoMonthlyData.
  ///
  /// In en, this message translates to:
  /// **'No watched activity in this period'**
  String get statsNoMonthlyData;

  /// No description provided for @statsNoTagsYet.
  ///
  /// In en, this message translates to:
  /// **'No tags assigned yet'**
  String get statsNoTagsYet;

  /// No description provided for @manageTagsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No tags yet. Tap + to add one.'**
  String get manageTagsEmpty;

  /// No description provided for @manageTagsRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename Tag'**
  String get manageTagsRenameTitle;

  /// No description provided for @manageTagsDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Tag?'**
  String get manageTagsDeleteTitle;

  /// No description provided for @manageTagsDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{name}\" from all entries? This cannot be undone.'**
  String manageTagsDeleteBody(String name);

  /// No description provided for @manageTagsDuplicateError.
  ///
  /// In en, this message translates to:
  /// **'A tag with this name already exists.'**
  String get manageTagsDuplicateError;

  /// No description provided for @manageTagsEmptyError.
  ///
  /// In en, this message translates to:
  /// **'Tag name cannot be empty.'**
  String get manageTagsEmptyError;

  /// No description provided for @manageTagsSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save tag. Please try again.'**
  String get manageTagsSaveError;

  /// No description provided for @manageTagsDeleteError.
  ///
  /// In en, this message translates to:
  /// **'Could not delete tag. Please try again.'**
  String get manageTagsDeleteError;

  /// No description provided for @manageTagsDefaultBadge.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get manageTagsDefaultBadge;

  /// No description provided for @settingsBackupComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Backup feature will be available soon.'**
  String get settingsBackupComingSoon;

  /// No description provided for @settingsDriveBackup.
  ///
  /// In en, this message translates to:
  /// **'Google Drive Backup'**
  String get settingsDriveBackup;

  /// No description provided for @settingsDriveConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get settingsDriveConnected;

  /// No description provided for @settingsDriveDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get settingsDriveDisconnected;

  /// No description provided for @settingsDriveReconnectNeeded.
  ///
  /// In en, this message translates to:
  /// **'Session expired — reconnect to continue backup'**
  String get settingsDriveReconnectNeeded;

  /// No description provided for @settingsDriveAutoBackup.
  ///
  /// In en, this message translates to:
  /// **'Auto-Backup'**
  String get settingsDriveAutoBackup;

  /// No description provided for @settingsDriveWifiOnly.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi Only'**
  String get settingsDriveWifiOnly;

  /// No description provided for @settingsDriveBackupNow.
  ///
  /// In en, this message translates to:
  /// **'Backup Now'**
  String get settingsDriveBackupNow;

  /// No description provided for @settingsDriveRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore from Google Drive'**
  String get settingsDriveRestore;

  /// No description provided for @settingsDriveConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect Account'**
  String get settingsDriveConnect;

  /// No description provided for @settingsDriveDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get settingsDriveDisconnect;

  /// No description provided for @settingsDriveLastBackup.
  ///
  /// In en, this message translates to:
  /// **'Last backup: {time} ({count} entries)'**
  String settingsDriveLastBackup(String time, int count);

  /// No description provided for @settingsDrivePrevAvailable.
  ///
  /// In en, this message translates to:
  /// **'Previous safety backup available'**
  String get settingsDrivePrevAvailable;

  /// No description provided for @settingsDriveReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get settingsDriveReconnect;

  /// No description provided for @settingsDriveBackupSuccess.
  ///
  /// In en, this message translates to:
  /// **'Backup uploaded to Google Drive'**
  String get settingsDriveBackupSuccess;

  /// No description provided for @settingsDriveBackupFailed.
  ///
  /// In en, this message translates to:
  /// **'Backup failed. Marked as pending.'**
  String get settingsDriveBackupFailed;

  /// No description provided for @settingsDriveNoBackupFound.
  ///
  /// In en, this message translates to:
  /// **'No backup found in Google Drive.'**
  String get settingsDriveNoBackupFound;

  /// No description provided for @settingsDriveConnectFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to Google Drive.'**
  String get settingsDriveConnectFailed;

  /// No description provided for @settingsDriveDeferredNote.
  ///
  /// In en, this message translates to:
  /// **'Auto-backup paused after local import. Tap Backup Now to resume.'**
  String get settingsDriveDeferredNote;

  /// No description provided for @settingsLocalBackup.
  ///
  /// In en, this message translates to:
  /// **'Local Backup (Offline)'**
  String get settingsLocalBackup;

  /// No description provided for @settingsExportZip.
  ///
  /// In en, this message translates to:
  /// **'Export Backup (.zip)'**
  String get settingsExportZip;

  /// No description provided for @settingsImportZip.
  ///
  /// In en, this message translates to:
  /// **'Import Backup (.zip)'**
  String get settingsImportZip;

  /// No description provided for @settingsExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to export backup.'**
  String get settingsExportFailed;

  /// No description provided for @settingsImportInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid or incompatible backup archive.'**
  String get settingsImportInvalid;

  /// No description provided for @settingsManageTags.
  ///
  /// In en, this message translates to:
  /// **'Manage Tags'**
  String get settingsManageTags;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsThemeMode.
  ///
  /// In en, this message translates to:
  /// **'Theme Mode'**
  String get settingsThemeMode;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow Device'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsThemeColor.
  ///
  /// In en, this message translates to:
  /// **'Theme Color'**
  String get settingsThemeColor;

  /// No description provided for @settingsThemeCustomColor.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get settingsThemeCustomColor;

  /// No description provided for @settingsThemeCustomPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom Theme Color'**
  String get settingsThemeCustomPickerTitle;

  /// No description provided for @settingsThemeHue.
  ///
  /// In en, this message translates to:
  /// **'Hue'**
  String get settingsThemeHue;

  /// No description provided for @settingsThemeSaturation.
  ///
  /// In en, this message translates to:
  /// **'Saturation'**
  String get settingsThemeSaturation;

  /// No description provided for @settingsThemeLightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get settingsThemeLightness;

  /// No description provided for @settingsThemeReset.
  ///
  /// In en, this message translates to:
  /// **'Reset Default'**
  String get settingsThemeReset;

  /// No description provided for @settingsThemePreview.
  ///
  /// In en, this message translates to:
  /// **'Live Preview'**
  String get settingsThemePreview;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow Device'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsLanguageId.
  ///
  /// In en, this message translates to:
  /// **'Bahasa Indonesia'**
  String get settingsLanguageId;

  /// No description provided for @settingsLanguageEn.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settingsLanguageEn;

  /// No description provided for @backupConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Backup Conflict Detected'**
  String get backupConflictTitle;

  /// No description provided for @backupConflictBody.
  ///
  /// In en, this message translates to:
  /// **'Both your device and Google Drive already have data. Choose which version to keep.'**
  String get backupConflictBody;

  /// No description provided for @backupConflictLocalCount.
  ///
  /// In en, this message translates to:
  /// **'On this device: {count} entries'**
  String backupConflictLocalCount(int count);

  /// No description provided for @backupConflictRemoteCount.
  ///
  /// In en, this message translates to:
  /// **'In Google Drive: {count} entries ({date})'**
  String backupConflictRemoteCount(int count, String date);

  /// No description provided for @backupConflictRestoreDrive.
  ///
  /// In en, this message translates to:
  /// **'Restore from Drive'**
  String get backupConflictRestoreDrive;

  /// No description provided for @backupConflictKeepLocal.
  ///
  /// In en, this message translates to:
  /// **'Backup Local Data to Drive'**
  String get backupConflictKeepLocal;

  /// No description provided for @backupPostImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Sync Imported Data?'**
  String get backupPostImportTitle;

  /// No description provided for @backupPostImportBody.
  ///
  /// In en, this message translates to:
  /// **'Your local data was restored from a .zip file. Upload it to Google Drive now, or pause auto-backup until you back up manually?'**
  String get backupPostImportBody;

  /// No description provided for @backupPostImportUploadNow.
  ///
  /// In en, this message translates to:
  /// **'Upload Now'**
  String get backupPostImportUploadNow;

  /// No description provided for @backupPostImportPauseAuto.
  ///
  /// In en, this message translates to:
  /// **'Pause Auto-Backup'**
  String get backupPostImportPauseAuto;

  /// No description provided for @backupRestoreConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore Backup?'**
  String get backupRestoreConfirmTitle;

  /// No description provided for @backupRestoreConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This will replace local data with backup from {date} ({count} entries).'**
  String backupRestoreConfirmBody(String date, int count);

  /// No description provided for @backupRestoreSuccess.
  ///
  /// In en, this message translates to:
  /// **'Backup restored successfully'**
  String get backupRestoreSuccess;

  /// No description provided for @backupRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to restore backup. Previous data has been preserved.'**
  String get backupRestoreFailed;

  /// No description provided for @backupPending.
  ///
  /// In en, this message translates to:
  /// **'Pending backup'**
  String get backupPending;

  /// No description provided for @aboutTitle.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutTitle;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String aboutVersion(String version);

  /// No description provided for @tmdbAttribution.
  ///
  /// In en, this message translates to:
  /// **'This product uses the TMDB API but is not endorsed or certified by TMDB.'**
  String get tmdbAttribution;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'id'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'id':
      return AppLocalizationsId();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
