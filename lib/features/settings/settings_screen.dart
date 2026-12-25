import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_image_cache.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/backup/backup_coordinator.dart';
import '../../data/backup/backup_models.dart';
import '../../data/backup/cloud_backup_client.dart';
import '../../l10n/app_localizations.dart';
import 'manage_tags_screen.dart';
import 'widgets/appearance_section.dart';
import 'widgets/drive_conflict_dialog.dart';

class SettingsScreen extends ConsumerStatefulWidget {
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

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  void _showSnack(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirmRestoreDialog({
    required AppLocalizations l10n,
    required int createdAtMs,
    required int entryCount,
  }) async {
    final date = formatBackupDate(context, createdAtMs);
    final colors = context.scenemaColors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.border),
        ),
        title: Text(l10n.backupRestoreConfirmTitle),
        content: Text(l10n.backupRestoreConfirmBody(date, entryCount)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.actionCancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.actionConfirm),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _handleConnectDrive(AppLocalizations l10n) async {
    if (widget.onConnectDrive != null) {
      widget.onConnectDrive!();
      return;
    }

    final coordinator = ref.read(backupCoordinatorProvider.notifier);
    final outcome = await coordinator.connectAccount();
    if (!mounted) {
      return;
    }

    switch (outcome) {
      case DriveConnectOutcome.connectedAndUploaded:
        final driveState = ref.read(backupCoordinatorProvider);
        if (driveState.needsReconnect) {
          _showSnack(l10n.settingsDriveReconnectNeeded);
        } else if (driveState.lastError != null) {
          _showSnack(l10n.settingsDriveBackupFailed);
        } else if (driveState.pendingBackup) {
          _showSnack(l10n.backupPending);
        } else {
          _showSnack(l10n.settingsDriveConnected);
        }
      case DriveConnectOutcome.remoteAvailableForEmptyLocal:
        final remote = coordinator.pendingRemoteBackup;
        if (remote == null) {
          await coordinator.cancelPendingConnect();
          return;
        }
        final formattedDate = formatBackupDate(context, remote.createdAtMs);
        final dialogColors = context.scenemaColors;
        final shouldRestore = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: dialogColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: dialogColors.border),
            ),
            title: Text(l10n.welcomeRestoreFoundTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(l10n.welcomeRestoreFoundBody(remote.entryCount)),
                const SizedBox(height: 8),
                Text(
                  formattedDate,
                  style: TextStyle(
                    fontSize: 12,
                    color: dialogColors.textSecondary,
                  ),
                ),
              ],
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.actionCancel),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(l10n.backupConflictRestoreDrive),
              ),
            ],
          ),
        );
        if (!mounted) {
          return;
        }
        if (shouldRestore != true) {
          await coordinator.cancelPendingConnect();
          if (mounted) {
            _showSnack(l10n.settingsDriveDisconnected);
          }
          return;
        }
        final ok = await coordinator.resolveConflictUseDrive();
        if (!mounted) {
          return;
        }
        _showSnack(ok ? l10n.backupRestoreSuccess : l10n.backupRestoreFailed);
      case DriveConnectOutcome.conflictNeedsChoice:
        final remote = coordinator.pendingRemoteBackup;
        if (remote == null) {
          await coordinator.cancelPendingConnect();
          return;
        }
        final localCount = await ref
            .read(mediaRepositoryProvider)
            .countEntries();
        if (!mounted) {
          return;
        }
        final choice = await DriveConflictDialog.show(
          context,
          localCount: localCount,
          remoteInfo: remote,
        );
        if (!mounted) {
          return;
        }
        if (choice == DriveConflictChoice.restoreFromDrive) {
          final ok = await coordinator.resolveConflictUseDrive();
          if (!mounted) {
            return;
          }
          _showSnack(ok ? l10n.backupRestoreSuccess : l10n.backupRestoreFailed);
        } else if (choice == DriveConflictChoice.keepLocalToDrive) {
          final ok = await coordinator.resolveConflictUseLocal();
          if (!mounted) {
            return;
          }
          _showSnack(
            ok
                ? l10n.settingsDriveBackupSuccess
                : l10n.settingsDriveBackupFailed,
          );
        } else {
          await coordinator.cancelPendingConnect();
        }
      case DriveConnectOutcome.cancelled:
        _showSnack(l10n.settingsDriveDisconnected);
      case DriveConnectOutcome.authFailed:
        _showSnack(l10n.settingsDriveConnectFailed);
    }
  }

  Future<void> _handleBackupNow(AppLocalizations l10n) async {
    final ok = await ref.read(backupCoordinatorProvider.notifier).backupNow();
    if (!mounted) {
      return;
    }
    if (ok) {
      _showSnack(l10n.settingsDriveBackupSuccess);
    } else if (ref.read(backupCoordinatorProvider).needsReconnect) {
      _showSnack(l10n.settingsDriveReconnectNeeded);
    } else {
      _showSnack(l10n.settingsDriveBackupFailed);
    }
  }

  Future<void> _handleRestoreDrive(AppLocalizations l10n) async {
    final coordinator = ref.read(backupCoordinatorProvider.notifier);
    final archiveService = ref.read(backupArchiveServiceProvider);
    StagedBackup? staged;
    try {
      staged = await coordinator.downloadAndStageDriveBackup();
      if (!mounted) {
        if (staged != null) {
          await archiveService.cleanupStaging(staged);
        }
        return;
      }
      if (staged == null) {
        _showSnack(l10n.settingsDriveNoBackupFound);
        return;
      }

      final confirmed = await _confirmRestoreDialog(
        l10n: l10n,
        createdAtMs: staged.manifest.createdAtMs,
        entryCount: staged.manifest.entryCount,
      );
      if (!mounted) {
        await archiveService.cleanupStaging(staged);
        return;
      }
      if (!confirmed) {
        await archiveService.cleanupStaging(staged);
        return;
      }
      await coordinator.commitDriveRestore(staged);
      staged = null;
      if (!mounted) {
        return;
      }
      _showSnack(l10n.backupRestoreSuccess);
    } on AuthExpiredException {
      if (staged != null) {
        await archiveService.cleanupStaging(staged);
      }
      if (mounted) {
        _showSnack(l10n.settingsDriveReconnectNeeded);
      }
    } catch (_) {
      if (staged != null) {
        await archiveService.cleanupStaging(staged);
      }
      if (mounted) {
        _showSnack(l10n.backupRestoreFailed);
      }
    }
  }

  Future<void> _handleExportZip(AppLocalizations l10n) async {
    try {
      final appVersion = ref
          .read(appVersionProvider)
          .maybeWhen(data: (version) => version, orElse: () => '1.0.0');
      await ref.read(localBackupControllerProvider).exportAndShare(appVersion);
    } catch (_) {
      if (mounted) {
        _showSnack(l10n.settingsExportFailed);
      }
    }
  }

  Future<void> _handleImportZip(AppLocalizations l10n) async {
    final localController = ref.read(localBackupControllerProvider);
    final archiveService = ref.read(backupArchiveServiceProvider);
    final coordinator = ref.read(backupCoordinatorProvider.notifier);
    StagedBackup? staged;
    try {
      staged = await localController.pickAndStageZip();
    } on RestoreException {
      if (mounted) {
        _showSnack(l10n.settingsImportInvalid);
      }
      return;
    } catch (_) {
      if (mounted) {
        _showSnack(l10n.backupRestoreFailed);
      }
      return;
    }

    if (staged == null) {
      return;
    }
    if (!mounted) {
      await archiveService.cleanupStaging(staged);
      return;
    }

    final confirmed = await _confirmRestoreDialog(
      l10n: l10n,
      createdAtMs: staged.manifest.createdAtMs,
      entryCount: staged.manifest.entryCount,
    );
    if (!mounted) {
      await archiveService.cleanupStaging(staged);
      return;
    }
    if (!confirmed) {
      await archiveService.cleanupStaging(staged);
      return;
    }

    try {
      await coordinator.restoreFromLocalZip(staged);
      staged = null;
    } catch (_) {
      if (staged != null) {
        await archiveService.cleanupStaging(staged);
      }
      if (mounted) {
        _showSnack(l10n.backupRestoreFailed);
      }
      return;
    }

    if (!mounted) {
      return;
    }
    _showSnack(l10n.backupRestoreSuccess);

    if (!ref.read(backupCoordinatorProvider).isConnected) {
      return;
    }

    final dialogColors = context.scenemaColors;
    final uploadNow = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: dialogColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: dialogColors.border),
        ),
        title: Text(l10n.backupPostImportTitle),
        content: Text(l10n.backupPostImportBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.backupPostImportPauseAuto),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.backupPostImportUploadNow),
          ),
        ],
      ),
    );
    if (!mounted || uploadNow != true) {
      return;
    }
    await _handleBackupNow(l10n);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;
    final driveState = ref.watch(backupCoordinatorProvider);
    final coordinator = ref.read(backupCoordinatorProvider.notifier);
    final autoBackup = ref.watch(driveAutoBackupPrefProvider);
    final wifiOnly = ref.watch(driveWifiOnlyPrefProvider);
    final localeOverride = ref.watch(localeOverrideProvider);
    final appVersion = ref
        .watch(appVersionProvider)
        .maybeWhen(data: (version) => version, orElse: () => '1.0.0');
    final lastRemote = driveState.lastRemoteBackup;
    final hasAccount = driveState.accountEmail != null;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(
          l10n.navSettings,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 44),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _SettingsSectionCard(
                title: l10n.settingsDriveBackup,
                backgroundColor: colors.highlightContainer,
                borderColor: colors.primary.withValues(alpha: 0.25),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 48,
                          height: 48,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.border),
                          ),
                          child: ClipOval(
                            child: Image.asset(
                              'assets/images/mascots/lumi_clapperboard.png',
                              fit: BoxFit.contain,
                              cacheWidth: AppImageCache.mascotAvatarWidth,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                driveState.accountEmail ??
                                    l10n.settingsDriveDisconnected,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: hasAccount
                                      ? colors.textPrimary
                                      : colors.textSecondary,
                                ),
                              ),
                              if (driveState.isConnected) ...<Widget>[
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.statusWatchedBg,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        Icons.check_circle_rounded,
                                        size: 13,
                                        color: colors.statusWatchedFg,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          l10n.settingsDriveConnected,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: colors.statusWatchedFg,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (driveState.needsReconnect) ...<Widget>[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.statusWatchingBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colors.statusWatching.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Icon(
                                  Icons.warning_amber_rounded,
                                  size: 18,
                                  color: colors.statusWatchingFg,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    l10n.settingsDriveReconnectNeeded,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: colors.statusWatchingFg,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: driveState.isBusy
                                    ? null
                                    : () => _handleConnectDrive(l10n),
                                child: Text(l10n.settingsDriveReconnect),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (lastRemote != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        l10n.settingsDriveLastBackup(
                          formatBackupDate(context, lastRemote.createdAtMs),
                          lastRemote.entryCount,
                        ),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                    if ((lastRemote?.hasPrevBackup ?? false) ||
                        driveState.pendingBackup) ...<Widget>[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          if (lastRemote?.hasPrevBackup ?? false)
                            _StatusBadge(
                              icon: Icons.history_rounded,
                              label: l10n.settingsDrivePrevAvailable,
                            ),
                          if (driveState.pendingBackup)
                            _StatusBadge(
                              icon: Icons.schedule_rounded,
                              label: l10n.backupPending,
                              accentColor: colors.statusWatchingFg,
                            ),
                        ],
                      ),
                    ],
                    if (hasAccount && driveState.isAutoBackupDeferred) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        l10n.settingsDriveDeferredNote,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                    if (driveState.isBusy) ...<Widget>[
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        color: colors.primary,
                        backgroundColor: colors.elevatedSurface,
                      ),
                    ],
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        l10n.settingsDriveAutoBackup,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: colors.textPrimary,
                        ),
                      ),
                      value: autoBackup,
                      onChanged: (value) {
                        ref
                            .read(driveAutoBackupPrefProvider.notifier)
                            .setValue(value);
                        coordinator.setAutoBackup(value);
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        l10n.settingsDriveWifiOnly,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: colors.textPrimary,
                        ),
                      ),
                      value: wifiOnly,
                      onChanged: (value) {
                        ref
                            .read(driveWifiOnlyPrefProvider.notifier)
                            .setValue(value);
                        coordinator.setWifiOnly(value);
                      },
                    ),
                    const SizedBox(height: 8),
                    if (!hasAccount)
                      ElevatedButton.icon(
                        onPressed: driveState.isBusy
                            ? null
                            : (widget.onConnectDrive ??
                                  () => _handleConnectDrive(l10n)),
                        icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                        label: Text(l10n.settingsDriveConnect),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      style: driveState.isConnected
                          ? OutlinedButton.styleFrom(
                              backgroundColor: colors.primary,
                              foregroundColor: colors.onPrimary,
                              side: BorderSide(color: colors.primary),
                            )
                          : OutlinedButton.styleFrom(
                              backgroundColor: colors.surface,
                            ),
                      onPressed:
                          widget.onBackupNow ??
                          (driveState.isConnected && !driveState.isBusy
                              ? () => _handleBackupNow(l10n)
                              : null),
                      child: Text(l10n.settingsDriveBackupNow),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: colors.surface,
                      ),
                      onPressed:
                          widget.onRestoreDrive ??
                          (driveState.isConnected && !driveState.isBusy
                              ? () => _handleRestoreDrive(l10n)
                              : null),
                      child: Text(l10n.settingsDriveRestore),
                    ),
                    if (hasAccount) ...<Widget>[
                      const SizedBox(height: 4),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: colors.danger,
                        ),
                        onPressed: driveState.isBusy
                            ? null
                            : () => coordinator.disconnect(),
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: Text(l10n.settingsDriveDisconnect),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SettingsSectionCard(
                title: l10n.settingsLocalBackup,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final textScale =
                        MediaQuery.textScalerOf(context).scale(14) / 14;
                    final stackVertically =
                        constraints.maxWidth < 340 || textScale >= 1.3;
                    final exportButton = OutlinedButton.icon(
                      onPressed:
                          widget.onExportZip ??
                          (!driveState.isBusy
                              ? () => _handleExportZip(l10n)
                              : null),
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: Text(
                        l10n.settingsExportZip,
                        textAlign: TextAlign.center,
                      ),
                    );
                    final importButton = OutlinedButton.icon(
                      onPressed:
                          widget.onImportZip ??
                          (!driveState.isBusy
                              ? () => _handleImportZip(l10n)
                              : null),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: Text(
                        l10n.settingsImportZip,
                        textAlign: TextAlign.center,
                      ),
                    );
                    if (stackVertically) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          exportButton,
                          const SizedBox(height: 8),
                          importButton,
                        ],
                      );
                    }
                    return Row(
                      children: <Widget>[
                        Expanded(child: exportButton),
                        const SizedBox(width: 10),
                        Expanded(child: importButton),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              const AppearanceSection(),
              const SizedBox(height: 16),
              Material(
                color: colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: colors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    ListTile(
                      leading: Icon(
                        Icons.label_outline_rounded,
                        color: colors.primary,
                      ),
                      title: Text(
                        l10n.settingsManageTags,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: colors.textSecondary,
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
                    ListTile(
                      key: const Key('settings_replay_tutorial'),
                      leading: Icon(
                        Icons.help_outline_rounded,
                        color: colors.primary,
                      ),
                      title: Text(
                        l10n.settingsReplayTutorial,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: colors.textSecondary,
                      ),
                      onTap: () {
                        ref
                            .read(tutorialReplayCounterProvider.notifier)
                            .state++;
                      },
                    ),
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.language_rounded,
                            size: 20,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              l10n.settingsLanguage,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: colors.textPrimary,
                              ),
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
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.aboutVersion(appVersion),
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 12),
                    Text(
                      l10n.tmdbAttribution,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textSecondary,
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
    this.backgroundColor,
    this.borderColor,
  });

  final String title;
  final Widget child;
  final Color? backgroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Material(
      color: backgroundColor ?? colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor ?? colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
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

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.icon,
    required this.label,
    this.accentColor,
  });

  final IconData icon;
  final String label;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    final resolvedAccent = accentColor ?? colors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.elevatedSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: resolvedAccent),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: resolvedAccent,
              ),
            ),
          ),
        ],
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
    final colors = context.scenemaColors;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: Icon(
        selected
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_unchecked_rounded,
        size: 20,
        color: selected ? colors.primary : colors.textSecondary,
      ),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: colors.textPrimary,
        ),
      ),
      onTap: onTap,
    );
  }
}
