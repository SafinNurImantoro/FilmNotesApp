import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import 'manage_tags_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({
    super.key,
    this.onConnectDrive,
    this.onBackupNow,
    this.onRestoreDrive,
    this.onExportZip,
    this.onImportZip,
  });

  final VoidCallback? onConnectDrive;
  final VoidCallback? onBackupNow;
  final VoidCallback? onRestoreDrive;
  final VoidCallback? onExportZip;
  final VoidCallback? onImportZip;

  void _showComingSoon(BuildContext context, AppLocalizations l10n) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(l10n.settingsBackupComingSoon)),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final autoBackup = ref.watch(driveAutoBackupPrefProvider);
    final wifiOnly = ref.watch(driveWifiOnlyPrefProvider);
    final localeOverride = ref.watch(localeOverrideProvider);
    final appVersion = ref
        .watch(appVersionProvider)
        .maybeWhen(data: (version) => version, orElse: () => '1.0.0');

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          l10n.navSettings,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _SettingsSectionCard(
                title: l10n.settingsDriveBackup,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.cloud_off_rounded,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.settingsDriveDisconnected,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: AppColors.primary,
                      title: Text(
                        l10n.settingsDriveAutoBackup,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      value: autoBackup,
                      onChanged: (value) {
                        ref
                            .read(driveAutoBackupPrefProvider.notifier)
                            .setValue(value);
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: AppColors.primary,
                      title: Text(
                        l10n.settingsDriveWifiOnly,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      value: wifiOnly,
                      onChanged: (value) {
                        ref
                            .read(driveWifiOnlyPrefProvider.notifier)
                            .setValue(value);
                      },
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: onConnectDrive ??
                          () => _showComingSoon(context, l10n),
                      icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                      label: Text(l10n.settingsDriveConnect),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: onBackupNow,
                      child: Text(l10n.settingsDriveBackupNow),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: onRestoreDrive,
                      child: Text(l10n.settingsDriveRestore),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SettingsSectionCard(
                title: l10n.settingsLocalBackup,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed:
                          onExportZip ?? () => _showComingSoon(context, l10n),
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: Text(l10n.settingsExportZip),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed:
                          onImportZip ?? () => _showComingSoon(context, l10n),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: Text(l10n.settingsImportZip),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Material(
                color: AppColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    ListTile(
                      leading: const Icon(
                        Icons.label_outline_rounded,
                        color: AppColors.primary,
                      ),
                      title: Text(
                        l10n.settingsManageTags,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary,
                      ),
                      onTap: () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const ManageTagsScreen(),
                          ),
                        );
                      },
                    ),
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                      child: Row(
                        children: <Widget>[
                          const Icon(
                            Icons.language_rounded,
                            size: 20,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            l10n.settingsLanguage,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _LanguageOptionTile(
                      label: l10n.settingsLanguageSystem,
                      selected: localeOverride == null,
                      onTap: () => ref
                          .read(localeOverrideProvider.notifier)
                          .setLocale(null),
                    ),
                    _LanguageOptionTile(
                      label: l10n.settingsLanguageId,
                      selected: localeOverride?.languageCode == 'id',
                      onTap: () => ref
                          .read(localeOverrideProvider.notifier)
                          .setLocale(const Locale('id')),
                    ),
                    _LanguageOptionTile(
                      label: l10n.settingsLanguageEn,
                      selected: localeOverride?.languageCode == 'en',
                      onTap: () => ref
                          .read(localeOverrideProvider.notifier)
                          .setLocale(const Locale('en')),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SettingsSectionCard(
                title: l10n.aboutTitle,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.appName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.aboutVersion(appVersion),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 12),
                    Text(
                      l10n.tmdbAttribution,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _LanguageOptionTile extends StatelessWidget {
  const _LanguageOptionTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: Icon(
        selected
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_unchecked_rounded,
        size: 20,
        color: selected ? AppColors.primary : AppColors.textSecondary,
      ),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: AppColors.textPrimary,
        ),
      ),
      onTap: onTap,
    );
  }
}
