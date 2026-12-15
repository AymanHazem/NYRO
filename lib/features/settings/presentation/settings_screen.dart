import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/platform/media_store_channel.dart';
import '../../../core/theme/nyro_tokens.dart';
import '../../../shared/widgets/nyro_emblem.dart';
import '../../library/data/scan_coordinator.dart';
import '../../library/presentation/library_controller.dart';
import '../../library/presentation/widgets/filtered_tracks_sheet.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final permissionStatus =
        ref.watch(permissionControllerProvider).value ??
        AudioPermissionStatus.notDetermined;
    final scanProgress =
        ref.watch(scanProgressProvider).value ?? const ScanProgressState();
    final libraryController = ref.read(libraryControllerProvider.notifier);
    final permissionController = ref.read(
      permissionControllerProvider.notifier,
    );

    final permissionLabel = switch (permissionStatus) {
      AudioPermissionStatus.granted => 'Granted',
      AudioPermissionStatus.notDetermined => 'Not requested yet',
      AudioPermissionStatus.denied => 'Denied',
      AudioPermissionStatus.permanentlyDenied => 'Blocked in Android Settings',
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
          const _SectionHeader(title: 'Library and permissions'),
          _SettingsGroup(
            children: [
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  NyroSpacing.md,
                  NyroSpacing.xxs,
                  NyroSpacing.sm,
                  NyroSpacing.xxs,
                ),
                leading: _LeadingIconBadge(
                  icon: permissionStatus.isGranted
                      ? Icons.verified_user_outlined
                      : Icons.lock_outline_rounded,
                  iconColor: permissionStatus.isGranted
                      ? tokens.success
                      : tokens.error,
                  tintColor: permissionStatus.isGranted
                      ? tokens.successTint
                      : tokens.errorTint,
                ),
                title: const Text('Android audio permission'),
                subtitle: Text(permissionLabel),
                trailing: permissionStatus.isGranted
                    ? TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: NyroSpacing.sm,
                          ),
                          minimumSize: const Size(
                            NyroLayout.minTouchTarget,
                            NyroLayout.compactTouchTarget,
                          ),
                        ),
                        onPressed: permissionController.openSettings,
                        child: const Text('Manage'),
                      )
                    : FilledButton(
                        onPressed:
                            permissionStatus ==
                                AudioPermissionStatus.permanentlyDenied
                            ? permissionController.openSettings
                            : permissionController.requestPermission,
                        child: Text(
                          permissionStatus ==
                                  AudioPermissionStatus.permanentlyDenied
                              ? 'Settings'
                              : 'Grant',
                        ),
                      ),
              ),
              Divider(indent: 68, color: tokens.hairlineFaint),
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  NyroSpacing.md,
                  NyroSpacing.xxs,
                  NyroSpacing.md,
                  NyroSpacing.xxs,
                ),
                leading: _LeadingIconBadge(
                  icon: Icons.filter_alt_outlined,
                  iconColor: tokens.accentSoft,
                  tintColor: tokens.accentTint,
                ),
                title: const Text('Filtered tracks'),
                subtitle: const Text('Below 2 minutes or removed from library'),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left_rounded
                      : Icons.chevron_right_rounded,
                  color: tokens.inkMuted,
                ),
                onTap: () => showFilteredTracksSheet(context),
              ),
              Divider(indent: 68, color: tokens.hairlineFaint),
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  NyroSpacing.md,
                  NyroSpacing.xxs,
                  NyroSpacing.md,
                  NyroSpacing.xxs,
                ),
                leading: _LeadingIconBadge(
                  icon: Icons.refresh_rounded,
                  iconColor: tokens.inkPrimary,
                  tintColor: tokens.surfaceHighlight,
                  child: scanProgress.isScanning
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                ),
                title: const Text('Rescan music'),
                subtitle: Text(
                  scanProgress.isScanning
                      ? 'Scanning (${scanProgress.scannedCount} found)...'
                      : 'Updates metadata and appends newly added audio files',
                ),
                onTap: scanProgress.isScanning
                    ? null
                    : libraryController.triggerRescan,
              ),
            ],
          ),
          const SizedBox(height: NyroSpacing.lg),
          const _SectionHeader(title: 'About NYRO'),
          _SettingsGroup(
            children: [
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  NyroSpacing.md,
                  NyroSpacing.xs,
                  NyroSpacing.md,
                  NyroSpacing.xs,
                ),
                leading: _LeadingIconBadge(
                  icon: Icons.headphones_rounded,
                  iconColor: tokens.inkPrimary,
                  tintColor: tokens.accentTint,
                  child: const NyroEmblem(size: 20),
                ),
                title: const Text('NYRO'),
                subtitle: const Text(
                  'Version ${AppConstants.appVersion} · Offline personal Android music player',
                ),
              ),
              Divider(indent: 68, color: tokens.hairlineFaint),
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  NyroSpacing.md,
                  NyroSpacing.xxs,
                  NyroSpacing.md,
                  NyroSpacing.xxs,
                ),
                leading: _LeadingIconBadge(
                  icon: Icons.offline_pin_outlined,
                  iconColor: tokens.inkSecondary,
                  tintColor: tokens.surfaceHighlight,
                ),
                title: const Text('Local-only storage'),
                subtitle: const Text(
                  'No account, no internet requirement, and no modification of original audio files on your phone.',
                ),
              ),
              Divider(indent: 68, color: tokens.hairlineFaint),
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  NyroSpacing.md,
                  NyroSpacing.xxs,
                  NyroSpacing.md,
                  NyroSpacing.xxs,
                ),
                leading: _LeadingIconBadge(
                  icon: Icons.graphic_eq_rounded,
                  iconColor: tokens.inkSecondary,
                  tintColor: tokens.surfaceHighlight,
                ),
                title: const Text('Audio formats'),
                subtitle: const Text(
                  'Supports device-backed MP3, M4A/AAC, WAV, FLAC, OGG, and OPUS; AMR is best-effort based on Android codecs.',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: NyroSpacing.xxs,
        bottom: NyroSpacing.xs,
      ),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: tokens.accentSoft),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Material(
      color: tokens.deck,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _LeadingIconBadge extends StatelessWidget {
  const _LeadingIconBadge({
    required this.icon,
    required this.iconColor,
    required this.tintColor,
    this.child,
  });

  final IconData icon;
  final Color iconColor;
  final Color tintColor;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: tintColor,
        borderRadius: BorderRadius.circular(NyroRadius.sm),
      ),
      child: Center(child: child ?? Icon(icon, size: 19, color: iconColor)),
    );
  }
}
