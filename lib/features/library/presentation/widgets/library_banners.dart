import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/platform/media_store_channel.dart';
import '../../../../core/theme/nyro_theme.dart';
import '../../../../core/theme/nyro_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/empty_state_view.dart';
import '../permission_controller.dart';
import 'filtered_tracks_sheet.dart';

class PermissionGateView extends ConsumerWidget {
  const PermissionGateView({super.key, required this.status});

  final AudioPermissionStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(permissionControllerProvider.notifier);

    return switch (status) {
      AudioPermissionStatus.notDetermined => EmptyStateView(
        icon: Icons.audio_file_rounded,
        title: 'Access your local music',
        message: 'NYRO reads audio files directly from Android MediaStore so your music stays on your phone, completely offline. No files are copied, uploaded, or modified.',
        primaryActionLabel: 'Allow audio access',
        onPrimaryAction: notifier.requestPermission,
      ),
      AudioPermissionStatus.permanentlyDenied => EmptyStateView(
        icon: Icons.lock_outline_rounded,
        title: 'Audio permission is turned off',
        message: 'Android blocked the permission prompt. Open App Settings, allow Music and Audio access for NYRO, then return here.',
        primaryActionLabel: 'Open app settings',
        onPrimaryAction: notifier.openSettings,
        secondaryActionLabel: 'Check permission again',
        onSecondaryAction: notifier.refreshStatus,
        isError: true,
      ),
      AudioPermissionStatus.granted => const SizedBox.shrink(),
      AudioPermissionStatus.denied => EmptyStateView(
        icon: Icons.folder_off_outlined,
        title: 'Audio permission needed',
        message: 'NYRO cannot scan or play your local music without audio access. Grant permission to load your library.',
        primaryActionLabel: 'Grant audio access',
        onPrimaryAction: notifier.requestPermission,
        secondaryActionLabel: 'Open app settings',
        onSecondaryAction: notifier.openSettings,
        isError: true,
      ),
    };
  }
}

class ScanStatusBanner extends StatelessWidget {
  const ScanStatusBanner({super.key, required this.scannedCount});

  final int scannedCount;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tokens.deck,
        border: Border(bottom: BorderSide(color: tokens.hairline)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: NyroSpacing.md,
        vertical: NyroSpacing.xs,
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: NyroSpacing.sm),
          Expanded(
            child: Text(
              scannedCount > 0
                  ? 'Scanning device audio ($scannedCount found)…'
                  : 'Scanning Android MediaStore…',
              style: Theme.of(context).textTheme.bodySmall
                  ?.merge(NyroTheme.tabularStyle)
                  .copyWith(color: tokens.inkPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Scoped empty state that watches [durationFilteredTracksProvider] only when
/// the visible library is empty, keeping the main track list free of rebuilds.
class LibraryEmptyState extends ConsumerWidget {
  const LibraryEmptyState({super.key, required this.onRescan});

  final VoidCallback onRescan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filteredCount =
        ref.watch(durationFilteredTracksProvider).value?.length ?? 0;

    if (filteredCount > 0) {
      return EmptyStateView(
        icon: Icons.filter_alt_outlined,
        title: 'All audio tracks were filtered',
        message:
            '${formatTrackCount(filteredCount)} on this phone are shorter than ${AppConstants.minAutoIncludeDurationMinutes} minutes. Review them to add any track manually.',
        primaryActionLabel: 'Review filtered tracks',
        onPrimaryAction: () => showFilteredTracksSheet(context),
        secondaryActionLabel: 'Rescan library',
        onSecondaryAction: onRescan,
      );
    }

    return EmptyStateView(
      icon: Icons.library_music_outlined,
      title: 'No audio files found',
      message: 'NYRO did not find audio files in Android MediaStore. Add local audio to your phone, then rescan.',
      primaryActionLabel: 'Rescan library',
      onPrimaryAction: onRescan,
    );
  }
}
