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
    final permissionAsync = ref.watch(permissionControllerProvider);
    final permissionStatus = permissionAsync.value;
    final scanProgress =
        ref.watch(scanProgressProvider).value ?? const ScanProgressState();
    final libraryController = ref.read(libraryControllerProvider.notifier);
    final permissionController = ref.read(
      permissionControllerProvider.notifier,
    );

    final permissionLabel = switch (permissionStatus) {
      null => permissionAsync.isLoading ? 'Checking...' : 'Unavailable',
      AudioPermissionStatus.granted => 'Granted',
      AudioPermissionStatus.notDetermined => 'Not requested yet',
      AudioPermissionStatus.denied => 'Denied',
      AudioPermissionStatus.permanentlyDenied => 'Blocked in Android Settings',
    };

    final isGranted = permissionStatus?.isGranted ?? false;
    final isPermanentlyDenied =
        permissionStatus == AudioPermissionStatus.permanentlyDenied;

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
              _SettingsTile(
                endPadding: NyroSpacing.sm,
                leading: _LeadingIconBadge.icon(
                  icon: isGranted
                      ? Icons.verified_user_outlined
                      : Icons.lock_outline_rounded,
                  iconColor: isGranted
                      ? tokens.success
                      : permissionStatus == null
                      ? tokens.inkSecondary
                      : tokens.error,
                  tintColor: isGranted
                      ? tokens.successTint
                      : permissionStatus == null
                      ? tokens.surfaceHighlight
                      : tokens.errorTint,
                ),
                title: 'Android audio permission',
                subtitle: permissionLabel,
                trailing: permissionStatus == null
                    ? null
                    : isGranted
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
                        onPressed: isPermanentlyDenied
                            ? permissionController.openSettings
                            : permissionController.requestPermission,
                        child: Text(isPermanentlyDenied ? 'Settings' : 'Grant'),
                      ),
              ),
              _SettingsTile(
                leading: _LeadingIconBadge.icon(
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
              _SettingsTile(
                leading: scanProgress.isScanning
                    ? _LeadingIconBadge(
                        tintColor: tokens.surfaceHighlight,
                        child: const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : _LeadingIconBadge.icon(
                        icon: Icons.refresh_rounded,
                        iconColor: tokens.inkPrimary,
                        tintColor: tokens.surfaceHighlight,
                      ),
                title: 'Rescan music',
                subtitle: scanProgress.isScanning
                    ? 'Scanning (${scanProgress.scannedCount} found)...'
                    : 'Updates metadata and appends newly added audio files',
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
              _SettingsTile(
                verticalPadding: NyroSpacing.xs,
                leading: _LeadingIconBadge(
                  tintColor: tokens.accentTint,
                  child: const NyroEmblem(size: 20),
                ),
                title: 'NYRO',
                subtitle:
                    'Version ${AppConstants.appVersion} · Offline personal Android music player',
              ),
              _SettingsTile(
                leading: _LeadingIconBadge.icon(
                  icon: Icons.offline_pin_outlined,
                  iconColor: tokens.inkSecondary,
                  tintColor: tokens.surfaceHighlight,
                ),
                title: 'Local-only storage',
                subtitle: 'No account, no internet requirement, and no modification of original audio files on your phone.',
              ),
              _SettingsTile(
                leading: _LeadingIconBadge.icon(
                  icon: Icons.graphic_eq_rounded,
                  iconColor: tokens.inkSecondary,
                  tintColor: tokens.surfaceHighlight,
                ),
                title: 'Audio formats',
                subtitle: 'Supports device-backed MP3, M4A/AAC, WAV, FLAC, OGG, and OPUS; AMR is best-effort based on Android codecs.',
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
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(indent: 68, color: tokens.hairlineFaint),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.leading,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.endPadding = NyroSpacing.md,
    this.verticalPadding = NyroSpacing.xxs,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double endPadding;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsetsDirectional.fromSTEB(
        NyroSpacing.md,
        verticalPadding,
        endPadding,
        verticalPadding,
      ),
      leading: leading,
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

class _LeadingIconBadge extends StatelessWidget {
  const _LeadingIconBadge({required this.tintColor, required this.child});

  factory _LeadingIconBadge.icon({
    required IconData icon,
    required Color iconColor,
    required Color tintColor,
  }) {
    return _LeadingIconBadge(
      tintColor: tintColor,
      child: Icon(icon, size: 19, color: iconColor),
    );
  }

  final Color tintColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: tintColor,
        borderRadius: BorderRadius.circular(NyroRadius.sm),
      ),
      child: Center(child: child),
    );
  }
}
