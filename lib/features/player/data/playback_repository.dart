import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/daos/playback_state_dao.dart';
import '../domain/playback_context.dart';

class PlaybackRepository {
  PlaybackRepository(this._dao);

  final PlaybackStateDao _dao;

  Future<PersistedPlaybackState?> loadState() async {
    final row = await _dao.loadState();
    return row == null ? null : _fromRow(row);
  }

  Future<void> saveState({
    int? currentTrackId,
    PlaybackContext? context,
    required int positionMs,
    required double speed,
    required PlaybackRepeatMode repeatMode,
    required bool shuffleEnabled,
  }) {
    return _dao.saveState(
      currentTrackId: currentTrackId,
      contextType: context?.type.wireValue,
      contextId: context?.id,
      positionMs: positionMs,
      speed: speed,
      repeatMode: repeatMode.wireValue,
      shuffleEnabled: shuffleEnabled,
    );
  }

  static PersistedPlaybackState _fromRow(PlaybackStateRow row) {
    return PersistedPlaybackState(
      currentTrackId: row.currentTrackId,
      contextType: PlaybackContextType.fromWire(row.contextType),
      contextId: row.contextId,
      positionMs: row.positionMs < 0 ? 0 : row.positionMs,
      speed: AppConstants.normalizePlaybackSpeed(row.speed),
      repeatMode: PlaybackRepeatMode.fromWire(row.repeatMode),
      shuffleEnabled: row.shuffleEnabled,
      updatedAtMs: row.updatedAtMs,
    );
  }
}
