import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/platform/media_store_channel.dart';
import '../../../core/theme/nyro_tokens.dart';
import '../../../shared/widgets/nyro_emblem.dart';
import '../../../shared/widgets/nyro_feedback.dart';
import '../../library/data/scan_coordinator.dart';
import '../../library/presentation/library_controller.dart';
import '../../library/presentation/widgets/filtered_tracks_sheet.dart';
import 'widgets/settings_components.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final permissionAsync = ref.watch(permissionControllerProvider);
    final permissionStatus = permissionAsync.value;
    final scanProgress =
        ref.watch(scanProgressProvider).value ?? const ScanProgressState();
    final libraryController = ref.read(libraryControllerProvider.notifier);
    final permissionController = ref.read(
      permissionControllerProvider.notifier,
    );

    final perm = switch (permissionStatus) {
      null => (
        label: permissionAsync.isLoading ? 'Checking…' : 'Unavailable',
        icon: Icons.lock_outline_rounded,
        iconColor: tokens.inkSecondary,
        tintColor: tokens.surfaceHighlight,
        trailing: null as Widget?,
      ),
      AudioPermissionStatus.granted => (
        label: 'Granted',
        icon: Icons.verified_user_outlined,
        iconColor: tokens.success,
        tintColor: tokens.successTint,
        trailing: TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: NyroSpacing.sm),
            minimumSize: const Size(
              NyroLayout.minTouchTarget,
              NyroLayout.compactTouchTarget,
            ),
          ),
          onPressed: permissionController.openSettings,
          child: const Text('Manage'),
        ) as Widget?,
      ),
      AudioPermissionStatus.permanentlyDenied => (
        label: 'Blocked in Android Settings',
        icon: Icons.lock_outline_rounded,
        iconColor: tokens.error,
        tintColor: tokens.errorTint,
        trailing: FilledButton(
          onPressed: permissionController.openSettings,
          child: const Text('Open settings'),
        ) as Widget?,
      ),
      AudioPermissionStatus.notDetermined || AudioPermissionStatus.denied => (
        label: permissionStatus == AudioPermissionStatus.notDetermined
            ? 'Not requested yet'
            : 'Denied',
        icon: Icons.lock_outline_rounded,
        iconColor: tokens.error,
        tintColor: tokens.errorTint,
        trailing: FilledButton(
          onPressed: permissionController.requestPermission,
          child: const Text('Grant'),
        ) as Widget?,
      ),
    };

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        titleSpacing: NyroSpacing.md,
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          NyroSpacing.md,
          NyroSpacing.xs,
          NyroSpacing.md,
          NyroLayout.listBottomClearance,
        ),
        children: [
          const SettingsSectionHeader(title: 'Library and permissions'),
          SettingsGroup(
            children: [
              SettingsTile(
                endPadding: NyroSpacing.sm,
                leading: SettingsIconBadge.icon(
                  icon: perm.icon,
                  iconColor: perm.iconColor,
                  tintColor: perm.tintColor,
                ),
                title: 'Android audio permission',
                subtitle: perm.label,
                trailing: perm.trailing,
              ),
              SettingsTile(
                leading: SettingsIconBadge.icon(
                  icon: Icons.filter_alt_outlined,
                  iconColor: tokens.accentSoft,
                  tintColor: tokens.accentTint,
                ),
                title: 'Filtered tracks',
                subtitle:
                    'Below ${AppConstants.minAutoIncludeDurationMinutes} minutes or removed from library',
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left_rounded
                      : Icons.chevron_right_rounded,
                  color: tokens.inkMuted,
                ),
                onTap: () => showFilteredTracksSheet(context),
              ),
              SettingsTile(
                leading: scanProgress.isScanning
                    ? SettingsIconBadge(
                        tintColor: tokens.surfaceHighlight,
                        child: const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : SettingsIconBadge.icon(
                        icon: Icons.refresh_rounded,
                        iconColor: tokens.inkPrimary,
                        tintColor: tokens.surfaceHighlight,
                      ),
                title: 'Rescan music',
                subtitle: scanProgress.isScanning
                    ? 'Scanning (${scanProgress.scannedCount} found)…'
                    : 'Updates metadata and appends newly added audio files',
                tabularSubtitle: scanProgress.isScanning,
                onTap: scanProgress.isScanning
                    ? null
                    : libraryController.triggerRescan,
              ),
            ],
          ),
          const SizedBox(height: NyroSpacing.lg),
          const SettingsSectionHeader(title: 'About NYRO'),
          SettingsGroup(
            children: [
              SettingsTile(
                verticalPadding: NyroSpacing.xs,
                leading: SettingsIconBadge(
                  tintColor: tokens.accentTint,
                  child: const NyroEmblem(size: 20),
                ),
                title: 'NYRO',
                subtitle:
                    'Version ${AppConstants.appVersion} · Offline personal Android music player',
              ),
              SettingsTile(
                leading: SettingsIconBadge.icon(
                  icon: Icons.offline_pin_outlined,
                  iconColor: tokens.inkSecondary,
                  tintColor: tokens.surfaceHighlight,
                ),
                title: 'Local-only storage',
                subtitle: 'No account, no internet requirement, and no modification of original audio files on your phone.',
              ),
              SettingsTile(
                leading: SettingsIconBadge.icon(
                  icon: Icons.graphic_eq_rounded,
                  iconColor: tokens.inkSecondary,
                  tintColor: tokens.surfaceHighlight,
                ),
                title: 'Audio formats',
                subtitle: 'Supports device-backed MP3, M4A/AAC, WAV, FLAC, OGG, and OPUS; AMR is best-effort based on Android codecs.',
              ),
            ],
          ),
          const SizedBox(height: NyroSpacing.lg),
          const SettingsSectionHeader(title: 'Created by'),
          CreatorCard(
            onOpenLink: (link) => _openCreatorLink(context, ref, link),
            onCopyLink: (link) => _copyCreatorLink(context, link),
          ),
        ],
      ),
    );
  }

  Future<void> _openCreatorLink(
    BuildContext context,
    WidgetRef ref,
    CreatorLink link,
  ) async {
    final opened = await ref
        .read(mediaStoreClientProvider)
        .openExternalUrl(link.url);
    if (!opened && context.mounted) {
      await _copyCreatorLink(context, link);
    }
  }

  Future<void> _copyCreatorLink(BuildContext context, CreatorLink link) async {
    await Clipboard.setData(ClipboardData(text: link.copyValue));
    if (context.mounted) {
      showNyroSnackBar(context, '${link.label} copied to clipboard');
    }
  }
}
