import 'package:drift/drift.dart';

import '../../constants/app_constants.dart';
import '../app_database.dart';
import '../tables/tables.dart';

part 'playback_state_dao.g.dart';

@DriftAccessor(tables: [PlaybackStates])
class PlaybackStateDao extends DatabaseAccessor<AppDatabase>
    with _$PlaybackStateDaoMixin {
  PlaybackStateDao(super.db);

  Future<PlaybackStateRow?> loadState() {
    return (select(playbackStates)
          ..where((s) => s.id.equals(AppConstants.singletonRowId)))
        .getSingleOrNull();
  }

  Future<void> saveState({
    int? currentTrackId,
    String? contextType,
    String? contextId,
    required int positionMs,
    required double speed,
    required String repeatMode,
    required bool shuffleEnabled,
    int? nowMs,
  }) async {
    final safePosition = positionMs < 0 ? 0 : positionMs;
    final safeSpeed = AppConstants.normalizePlaybackSpeed(speed);
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    await into(playbackStates).insertOnConflictUpdate(
      PlaybackStatesCompanion.insert(
        id: const Value(AppConstants.singletonRowId),
        currentTrackId: Value(currentTrackId),
        contextType: Value(contextType),
        contextId: Value(contextId),
        positionMs: Value(safePosition),
        speed: Value(safeSpeed),
        repeatMode: Value(repeatMode),
        shuffleEnabled: Value(shuffleEnabled),
        updatedAtMs: timestamp,
      ),
    );
  }
}
