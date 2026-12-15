/// Normalizes Flutter's [ReorderableListView] target index before moving an item.
///
/// When dragging an item downward (`oldIndex < newIndex`), Flutter reports
/// `newIndex` before the removal at `oldIndex`, so we subtract 1.
int normalizeReorderIndex(int oldIndex, int newIndex, int length) {
  if (length <= 0) {
    throw RangeError('Cannot reorder an empty list.');
  }
  if (oldIndex < 0 || oldIndex >= length) {
    throw RangeError.index(oldIndex, List<int>.filled(length, 0), 'oldIndex');
  }
  if (newIndex < 0 || newIndex > length) {
    throw RangeError.range(newIndex, 0, length, 'newIndex');
  }
  var target = newIndex;
  if (oldIndex < target) {
    target -= 1;
  }
  return target.clamp(0, length - 1);
}

/// Returns a new list with the item at [oldIndex] moved to Flutter's [newIndex].
List<T> reorderList<T>(List<T> items, int oldIndex, int newIndex) {
  if (items.isEmpty) return const [];
  final targetIndex = normalizeReorderIndex(oldIndex, newIndex, items.length);
  if (targetIndex == oldIndex) {
    return List<T>.of(items);
  }
  final updated = List<T>.of(items);
  final moved = updated.removeAt(oldIndex);
  updated.insert(targetIndex, moved);
  return updated;
}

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
  if ((speed - speed.roundToDouble()).abs() < 0.001) {
    return '${speed.toStringAsFixed(1)}x';
  }
  final twoDecimals = speed.toStringAsFixed(2);
  if (twoDecimals.endsWith('0')) {
    return '${speed.toStringAsFixed(1)}x';
  }
  return '${twoDecimals}x';
}

String formatTrackCount(int count) {
  return count == 1 ? '1 track' : '$count tracks';
}

String formatTimestampMs(int? timestampMs) {
  if (timestampMs == null || timestampMs <= 0) return 'Never';
  final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs).toLocal();
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}
