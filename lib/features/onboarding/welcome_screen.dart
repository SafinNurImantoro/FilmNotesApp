import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/backup/backup_coordinator.dart';
import '../../l10n/app_localizations.dart';
import '../settings/widgets/drive_conflict_dialog.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key, this.onConnectDrive});

  final VoidCallback? onConnectDrive;

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _isConnecting = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;

    return Scaffold(
      backgroundColor: colors.background,
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.35),
                  radius: 0.95,
                  colors: <Color>[
                    colors.primary.withValues(alpha: 0.14),
                    colors.background,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 32,
                        ),
                        child: Column(
                          children: <Widget>[
                            const Spacer(flex: 2),
                            Container(
                              width: 88,
                              height: 88,
                              decoration: BoxDecoration(
                                color: colors.elevatedSurface,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: colors.border,
                                ),
                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: colors.primary.withValues(
                                      alpha: 0.22,
                                    ),
                                    blurRadius: 32,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: Icon(
                                Icons.movie_creation_outlined,
                                size: 42,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(height: 28),
                            Text(
                              l10n.welcomeTitle,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 36,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2.0,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 320),
                              child: Text(
                                l10n.appTagline,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  height: 1.5,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                            const Spacer(flex: 3),
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: ElevatedButton(
                                onPressed: _isConnecting
                                    ? null
                                    : () {
                                        ref
                                            .read(
                                              onboardingCompleteProvider
                                                  .notifier,
                                            )
                                            .completeOnboarding();
                                      },
                                child: Text(l10n.welcomeStartWithoutAccount),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: OutlinedButton.icon(
                                onPressed: _isConnecting
                                    ? null
                                    : () => _handleConnectDrive(context, l10n),
                                icon: _isConnecting
                                    ? SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: colors.primary,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.cloud_outlined,
                                        size: 20,
                                      ),
                                label: Text(l10n.welcomeConnectDrive),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showSnack(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleConnectDrive(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    if (widget.onConnectDrive != null) {
      widget.onConnectDrive!();
      return;
    }

    setState(() => _isConnecting = true);
    try {
      final coordinator = ref.read(backupCoordinatorProvider.notifier);
      final outcome = await coordinator.connectAccount();
      if (!mounted) {
        return;
      }

      switch (outcome) {
        case DriveConnectOutcome.connectedAndUploaded:
          await ref
              .read(onboardingCompleteProvider.notifier)
              .completeOnboarding();
        case DriveConnectOutcome.remoteAvailableForEmptyLocal:
          if (mounted) {
            setState(() => _isConnecting = false);
          }
          final remote = coordinator.pendingRemoteBackup;
          if (remote == null) {
            await coordinator.cancelPendingConnect();
            return;
          }
          final formattedDate = formatBackupDate(this.context, remote.createdAtMs);
          final dialogColors = this.context.scenemaColors;
          final shouldRestore = await showDialog<bool>(
            context: this.context,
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
            return;
          }
          setState(() => _isConnecting = true);
          final ok = await coordinator.resolveConflictUseDrive();
          if (!mounted) {
            return;
          }
          _showSnack(
            ok ? l10n.backupRestoreSuccess : l10n.backupRestoreFailed,
          );
          if (ok) {
            await ref
                .read(onboardingCompleteProvider.notifier)
                .completeOnboarding();
          }
        case DriveConnectOutcome.conflictNeedsChoice:
          if (mounted) {
            setState(() => _isConnecting = false);
          }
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
            this.context,
            localCount: localCount,
            remoteInfo: remote,
          );
          if (!mounted) {
            return;
          }
          if (choice == DriveConflictChoice.restoreFromDrive) {
            setState(() => _isConnecting = true);
            final ok = await coordinator.resolveConflictUseDrive();
            if (!mounted) {
              return;
            }
            _showSnack(
              ok ? l10n.backupRestoreSuccess : l10n.backupRestoreFailed,
            );
            if (ok) {
              await ref
                  .read(onboardingCompleteProvider.notifier)
                  .completeOnboarding();
            }
          } else if (choice == DriveConflictChoice.keepLocalToDrive) {
            setState(() => _isConnecting = true);
            final ok = await coordinator.resolveConflictUseLocal();
            if (!mounted) {
              return;
            }
            _showSnack(
              ok
                  ? l10n.settingsDriveBackupSuccess
                  : l10n.settingsDriveBackupFailed,
            );
            await ref
                .read(onboardingCompleteProvider.notifier)
                .completeOnboarding();
          } else {
            await coordinator.cancelPendingConnect();
          }
        case DriveConnectOutcome.cancelled:
          _showSnack(l10n.settingsDriveDisconnected);
        case DriveConnectOutcome.authFailed:
          _showSnack(l10n.settingsDriveConnectFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _isConnecting = false);
      }
    }
  }
}
