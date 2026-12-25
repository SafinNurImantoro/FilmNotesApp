// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Indonesian (`id`).
class AppLocalizationsId extends AppLocalizations {
  AppLocalizationsId([String locale = 'id']) : super(locale);

  @override
  String get appName => 'Scenema';

  @override
  String get appTagline =>
      'Your Personal Cinema Journal — Watch. Write. Remember.';

  @override
  String get welcomeTitle => 'SCENEMA.';

  @override
  String get welcomeStartWithoutAccount => 'Mulai Sekarang (Tanpa Akun)';

  @override
  String get welcomeConnectDrive => 'Hubungkan Google Drive';

  @override
  String get welcomeRestoreFoundTitle => 'Backup Ditemukan';

  @override
  String welcomeRestoreFoundBody(int count) {
    return 'Backup Google Drive dengan $count entri ditemukan. Pulihkan sekarang?';
  }

  @override
  String get navHome => 'Home';

  @override
  String get navStats => 'Stats';

  @override
  String get navSettings => 'Settings';

  @override
  String get navTags => 'Tag';

  @override
  String get homeSubtitle => 'Watch. Write. Remember.';

  @override
  String get homeFilterSortTitle => 'Filter & Urutkan';

  @override
  String get homeLongPressHint =>
      'Tahan poster untuk Edit, Favorit, atau Hapus.';

  @override
  String entryDeletedSnack(String title) {
    return '\"$title\" dihapus';
  }

  @override
  String get actionUndo => 'Urungkan';

  @override
  String get tutorialStep1Title => 'Tambah Film & Series';

  @override
  String get tutorialStep1Body =>
      'Ketuk tombol + ini untuk mencari judul otomatis dari TMDB atau mengisi secara manual.';

  @override
  String get tutorialStep2Title => 'Filter & Segera Tayang';

  @override
  String get tutorialStep2Body =>
      'Saring koleksi berdasarkan tipe, favorit, Segera Tayang, atau tag. Ketuk ikon Filter & Urutkan di kanan atas untuk mengurutkan & melihat arti 4 ikon status.';

  @override
  String get tutorialStep3Title => 'Status & Aksi Cepat Poster';

  @override
  String get tutorialStep3Body =>
      'Tahan poster untuk Edit, Favorit, atau Hapus — salah hapus bisa langsung di-Urungkan. Buka detail untuk memberi rating & membaca Review.';

  @override
  String get tutorialStep4Title => 'Statistik, Tag & Pengaturan';

  @override
  String get tutorialStep4Body =>
      'Cek ringkasan tontonan di Stats, kelola genre di Tag, serta ubah tema warna, bahasa, & backup Google Drive di Settings.';

  @override
  String get tutorialNext => 'Lanjut';

  @override
  String get tutorialBack => 'Kembali';

  @override
  String get tutorialDone => 'Selesai';

  @override
  String get tutorialSkip => 'Lewati';

  @override
  String get settingsReplayTutorial => 'Ulangi Panduan';

  @override
  String get searchHint => 'Cari judul atau review...';

  @override
  String get filterAll => 'Semua';

  @override
  String get filterMovie => 'Film';

  @override
  String get filterSeries => 'Series';

  @override
  String get filterFavorites => 'Favorit';

  @override
  String get statusAll => 'Semua Status';

  @override
  String get statusWatched => 'Selesai';

  @override
  String get statusWatching => 'Lagi Nonton';

  @override
  String get statusWantToWatch => 'Mau Ditonton';

  @override
  String get statusUpcoming => 'Segera Tayang';

  @override
  String get sortLabel => 'Urutkan';

  @override
  String get sortNewest => 'Terbaru';

  @override
  String get sortHighestRated => 'Rating Tertinggi';

  @override
  String get sortTitleAsc => 'Judul A–Z';

  @override
  String get sortYear => 'Tahun Rilis';

  @override
  String get homeAddEntry => 'Tambah Tontonan';

  @override
  String get homeEmptyTitle => 'Belum ada tontonan';

  @override
  String get homeEmptySubtitle =>
      'Mulai catat film dan series yang kamu tonton, beri rating, dan simpan kesannya.';

  @override
  String get actionEdit => 'Edit';

  @override
  String get actionFavorite => 'Favorit';

  @override
  String get actionUnfavorite => 'Hapus Favorit';

  @override
  String get actionDelete => 'Hapus';

  @override
  String get actionCancel => 'Batal';

  @override
  String get actionSave => 'Simpan';

  @override
  String get actionConfirm => 'Konfirmasi';

  @override
  String get actionRetry => 'Coba Lagi';

  @override
  String detailMinutes(int minutes) {
    return '$minutes mnt';
  }

  @override
  String get detailReadMore => 'Selengkapnya';

  @override
  String get detailShowLess => 'Ringkas';

  @override
  String get detailNotRated => 'Belum dirating';

  @override
  String get detailDeleteTitle => 'Hapus Tontonan?';

  @override
  String detailDeleteBody(String title) {
    return 'Ini akan menghapus \"$title\" beserta review-nya dari perangkat.';
  }

  @override
  String get notesTitle => 'Review';

  @override
  String notesLastEdited(String time) {
    return 'Terakhir diubah: $time';
  }

  @override
  String get notesHint => 'Tulis review, adegan favorit, atau kutipan...';

  @override
  String get notesEmpty => 'Belum ada review';

  @override
  String get entryNewTitle => 'Tambah Tontonan';

  @override
  String get entryEditTitle => 'Edit Tontonan';

  @override
  String get entrySearchTmdbHint => 'Cari film atau series di TMDB...';

  @override
  String get entryAddManual => 'Tambah Manual';

  @override
  String get entryAlreadyInCollection => 'Sudah ada di koleksi';

  @override
  String get entryFieldTitle => 'Judul';

  @override
  String get entryFieldTitleRequired => 'Judul wajib diisi';

  @override
  String get entryFieldType => 'Tipe';

  @override
  String get entryFieldStatus => 'Status';

  @override
  String get entryFieldRating => 'Rating Pribadi';

  @override
  String get entryFieldWatchedDate => 'Tanggal Nonton';

  @override
  String get entryFieldReleaseYear => 'Tahun Rilis';

  @override
  String get entryFieldRuntime => 'Durasi (menit)';

  @override
  String get entryFieldTags => 'Genre / Tag';

  @override
  String get entryFieldSynopsis => 'Sinopsis';

  @override
  String get entryAddTag => 'Tambah Tag';

  @override
  String get entryPickPoster => 'Pilih Poster';

  @override
  String get entryRemovePoster => 'Hapus Poster';

  @override
  String get entryTmdbNotConfigured =>
      'API key TMDB belum diatur. Kamu tetap bisa menambah tontonan secara manual.';

  @override
  String get entryOfflineBanner =>
      'Kamu sedang offline. Kamu tetap bisa menambah tontonan secara manual.';

  @override
  String get entrySearchEmpty => 'Tidak ada hasil ditemukan di TMDB.';

  @override
  String get entrySearchPrompt =>
      'Ketik judul untuk mencari di TMDB, atau tambah manual.';

  @override
  String get entrySearchError =>
      'Gagal mencari di TMDB. Coba lagi atau tambah manual.';

  @override
  String get entryDetailsError => 'Gagal memuat detail dari TMDB.';

  @override
  String get entryImageDownloadFailed =>
      'Tontonan tersimpan, namun poster/backdrop gagal diunduh.';

  @override
  String get entryPosterSaveFailed =>
      'Tontonan tersimpan, namun poster yang dipilih gagal diproses.';

  @override
  String get entryTagNameHint => 'Nama tag baru';

  @override
  String get entryInvalidYear => 'Masukkan tahun 4 digit yang valid';

  @override
  String get entryInvalidRuntime => 'Masukkan durasi positif (menit)';

  @override
  String get entryDuplicateExists => 'Judul TMDB ini sudah ada di koleksi.';

  @override
  String get entryClearDate => 'Hapus tanggal';

  @override
  String get statsTotalWatched => 'Total Ditonton';

  @override
  String get statsAverageRating => 'Rata-rata Rating';

  @override
  String get statsTotalFavorites => 'Total Favorit';

  @override
  String get statsTotalWithNotes => 'Dengan Review';

  @override
  String get statsStatusDistribution => 'Distribusi Status';

  @override
  String get statsTopGenres => 'Top 5 Genre / Tag';

  @override
  String get statsTopGenresAllFallback =>
      'Dihitung dari seluruh koleksi (belum ada entri selesai)';

  @override
  String get statsMonthlyActivity => 'Aktivitas Bulanan';

  @override
  String get statsNoData => 'Data belum cukup';

  @override
  String get statsMonths6 => '6 Bln';

  @override
  String get statsMonths12 => '12 Bln';

  @override
  String statsMovieSeriesSplit(int movies, int series) {
    return '$movies Film • $series Series';
  }

  @override
  String get statsNoMonthlyData =>
      'Belum ada aktivitas menonton di periode ini';

  @override
  String get statsNoTagsYet => 'Belum ada tag yang dipakai';

  @override
  String get manageTagsEmpty => 'Belum ada tag. Ketuk + untuk menambah.';

  @override
  String get manageTagsRenameTitle => 'Ubah Nama Tag';

  @override
  String get manageTagsDeleteTitle => 'Hapus Tag?';

  @override
  String manageTagsDeleteBody(String name) {
    return 'Hapus \"$name\" dari semua tontonan? Tindakan ini tidak dapat dibatalkan.';
  }

  @override
  String get manageTagsDuplicateError => 'Tag dengan nama ini sudah ada.';

  @override
  String get manageTagsEmptyError => 'Nama tag tidak boleh kosong.';

  @override
  String get manageTagsSaveError => 'Gagal menyimpan tag. Coba lagi.';

  @override
  String get manageTagsDeleteError => 'Gagal menghapus tag. Coba lagi.';

  @override
  String get manageTagsDefaultBadge => 'Bawaan';

  @override
  String get settingsBackupComingSoon => 'Fitur backup akan segera tersedia.';

  @override
  String get settingsDriveBackup => 'Google Drive Backup';

  @override
  String get settingsDriveConnected => 'Terhubung';

  @override
  String get settingsDriveDisconnected => 'Belum terhubung';

  @override
  String get settingsDriveReconnectNeeded =>
      'Sesi kedaluwarsa — hubungkan ulang untuk lanjut backup';

  @override
  String get settingsDriveAutoBackup => 'Auto-Backup';

  @override
  String get settingsDriveWifiOnly => 'Hanya Wi-Fi';

  @override
  String get settingsDriveBackupNow => 'Backup Sekarang';

  @override
  String get settingsDriveRestore => 'Restore dari Google Drive';

  @override
  String get settingsDriveConnect => 'Hubungkan Akun';

  @override
  String get settingsDriveDisconnect => 'Putuskan Akun';

  @override
  String settingsDriveLastBackup(String time, int count) {
    return 'Backup terakhir: $time ($count entri)';
  }

  @override
  String get settingsDrivePrevAvailable =>
      'Backup pengaman sebelumnya tersedia';

  @override
  String get settingsDriveReconnect => 'Hubungkan Ulang';

  @override
  String get settingsDriveBackupSuccess =>
      'Backup berhasil diunggah ke Google Drive';

  @override
  String get settingsDriveBackupFailed =>
      'Backup gagal. Ditandai menunggu backup.';

  @override
  String get settingsDriveNoBackupFound =>
      'Tidak ada backup ditemukan di Google Drive.';

  @override
  String get settingsDriveConnectFailed =>
      'Gagal menghubungkan ke Google Drive.';

  @override
  String get settingsDriveDeferredNote =>
      'Auto-backup ditunda setelah impor lokal. Ketuk Backup Sekarang untuk melanjutkan.';

  @override
  String get settingsLocalBackup => 'Backup Lokal (Offline)';

  @override
  String get settingsExportZip => 'Export Backup (.zip)';

  @override
  String get settingsImportZip => 'Import Backup (.zip)';

  @override
  String get settingsExportFailed => 'Gagal mengekspor backup.';

  @override
  String get settingsImportInvalid =>
      'Arsip backup tidak valid atau tidak kompatibel.';

  @override
  String get settingsManageTags => 'Kelola Tag';

  @override
  String get settingsAppearance => 'Tampilan';

  @override
  String get settingsThemeMode => 'Mode Tema';

  @override
  String get settingsThemeSystem => 'Ikuti Perangkat';

  @override
  String get settingsThemeLight => 'Terang';

  @override
  String get settingsThemeDark => 'Gelap';

  @override
  String get settingsThemeColor => 'Warna Tema';

  @override
  String get settingsThemeCustomColor => 'Kustom';

  @override
  String get settingsThemeCustomPickerTitle => 'Pilih Warna Tema';

  @override
  String get settingsThemeHue => 'Warna';

  @override
  String get settingsThemeSaturation => 'Saturasi';

  @override
  String get settingsThemeLightness => 'Kecerahan';

  @override
  String get settingsThemeReset => 'Reset Default';

  @override
  String get settingsThemePreview => 'Pratinjau';

  @override
  String get settingsLanguage => 'Bahasa';

  @override
  String get settingsLanguageSystem => 'Ikuti Perangkat';

  @override
  String get settingsLanguageId => 'Bahasa Indonesia';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get backupConflictTitle => 'Konflik Backup Ditemukan';

  @override
  String get backupConflictBody =>
      'Data lokal dan backup Google Drive sama-sama tersedia. Pilih versi yang ingin dipertahankan.';

  @override
  String backupConflictLocalCount(int count) {
    return 'Di perangkat ini: $count entri';
  }

  @override
  String backupConflictRemoteCount(int count, String date) {
    return 'Di Google Drive: $count entri ($date)';
  }

  @override
  String get backupConflictRestoreDrive => 'Pulihkan dari Drive';

  @override
  String get backupConflictKeepLocal => 'Simpan Data Lokal ke Drive';

  @override
  String get backupPostImportTitle => 'Sinkronkan Data Impor?';

  @override
  String get backupPostImportBody =>
      'Data lokal berhasil dipulihkan dari file .zip. Unggah ke Google Drive sekarang, atau tunda auto-backup sampai kamu backup manual?';

  @override
  String get backupPostImportUploadNow => 'Unggah Sekarang';

  @override
  String get backupPostImportPauseAuto => 'Tunda Auto-Backup';

  @override
  String get backupRestoreConfirmTitle => 'Pulihkan Backup?';

  @override
  String backupRestoreConfirmBody(String date, int count) {
    return 'Data lokal akan diganti dengan backup tanggal $date ($count entri).';
  }

  @override
  String get backupRestoreSuccess => 'Backup berhasil dipulihkan';

  @override
  String get backupRestoreFailed =>
      'Gagal memulihkan backup. Data sebelumnya tetap aman.';

  @override
  String get backupPending => 'Menunggu backup';

  @override
  String get aboutTitle => 'About';

  @override
  String aboutVersion(String version) {
    return 'Versi $version';
  }

  @override
  String get tmdbAttribution =>
      'This product uses the TMDB API but is not endorsed or certified by TMDB.';
}
