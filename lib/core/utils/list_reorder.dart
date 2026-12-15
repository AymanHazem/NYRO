/// Normalizes Flutter's legacy [ReorderableListView] target index before moving
/// an item.
///
/// When dragging an item downward (`oldIndex < newIndex`), legacy `onReorder`
/// reports `newIndex` before the removal at `oldIndex`, so we subtract 1.
int normalizeReorderIndex(int oldIndex, int newIndex, int length) {
  if (length <= 0) {
    throw RangeError('Cannot reorder an empty list.');
  }
  if (oldIndex < 0 || oldIndex >= length) {
    throw RangeError.range(oldIndex, 0, length - 1, 'oldIndex');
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

/// Converts a post-removal `onReorderItem` target index (used by
/// `material_ui`'s `ReorderableListView.builder`) into the legacy pre-removal
/// index expected by [normalizeReorderIndex] and DAO reorder methods.
int toLegacyReorderIndex(int oldIndex, int newIndex) {
  return oldIndex < newIndex ? newIndex + 1 : newIndex;
}

/// Returns a new list with the item at [oldIndex] moved to legacy [newIndex].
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

/// Splits [items] into contiguous chunks of at most [chunkSize] elements.
Iterable<List<T>> chunked<T>(List<T> items, int chunkSize) sync* {
  RangeError.checkValueInInterval(chunkSize, 1, 1 << 30, 'chunkSize');
  for (var i = 0; i < items.length; i += chunkSize) {
    final end = (i + chunkSize).clamp(0, items.length);
    yield items.sublist(i, end);
  }
}
