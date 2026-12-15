import '../../../core/database/daos/playback_state_dao.dart';
import '../domain/playback_context.dart';

class PlaybackRepository {
  PlaybackRepository(this._dao);

  final PlaybackStateDao _dao;

  Future<PersistedPlaybackState?> loadState() async {
    final row = await _dao.loadState();
    return row == null ? null : PersistedPlaybackState.fromRow(row);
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
}
