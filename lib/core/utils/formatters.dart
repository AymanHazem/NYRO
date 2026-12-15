export 'list_reorder.dart';

String formatDuration(Duration? duration) {
  if (duration == null || duration.isNegative) {
    return '--:--';
  }
  final totalSeconds = duration.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final paddedSeconds = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    final paddedMinutes = minutes.toString().padLeft(2, '0');
    return '$hours:$paddedMinutes:$paddedSeconds';
  }
  return '$minutes:$paddedSeconds';
}

String formatDurationMs(int? durationMs) {
  if (durationMs == null || durationMs <= 0) {
    return '--:--';
  }
  return formatDuration(Duration(milliseconds: durationMs));
}

String formatFileSize(int? bytes) {
  if (bytes == null || bytes < 0) return 'Unknown';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String formatSpeed(double speed) {
  final twoDecimals = speed.toStringAsFixed(2);
  if (twoDecimals.endsWith('0')) {
    return '${speed.toStringAsFixed(1)}x';
  }
  return '${twoDecimals}x';
}

String formatTrackCount(int count) {
  return count == 1 ? '1 track' : '$count tracks';
}

String formatPlaylistSubtitle(int trackCount, int totalDurationMs) {
  final base = formatTrackCount(trackCount);
  if (totalDurationMs <= 0) return base;
  return '$base · ${formatDurationMs(totalDurationMs)}';
}
