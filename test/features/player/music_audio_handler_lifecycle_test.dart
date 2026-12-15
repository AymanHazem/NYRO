import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:nyro/core/database/app_database.dart';
import 'package:nyro/core/database/daos/library_dao.dart';
import 'package:nyro/features/library/data/library_repository.dart';
import 'package:nyro/features/library/domain/track.dart';
import 'package:nyro/features/player/data/music_audio_handler.dart';
import 'package:nyro/features/player/data/playback_repository.dart';
import 'package:nyro/features/player/domain/playback_context.dart';
import 'package:nyro/features/playlists/data/playlist_repository.dart';

import '../../helpers/test_fakes.dart';

class _FakeAudioPlayer implements AudioPlayer {
  final StreamController<PlaybackEvent> _eventController =
      StreamController<PlaybackEvent>.broadcast();
  final StreamController<PlayerState> _stateController =
      StreamController<PlayerState>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration?> _durationController =
      StreamController<Duration?>.broadcast();
  final StreamController<PlayerException> _errorController =
      StreamController<PlayerException>.broadcast();

  bool _playing = false;
  ProcessingState _processingState = ProcessingState.idle;
  double _speed = 1.0;
  Duration _position = Duration.zero;
  int stopCallCount = 0;

  @override
  bool get playing => _playing;

  @override
  ProcessingState get processingState => _processingState;

  @override
  Duration get bufferedPosition => _position;

  @override
  Stream<PlaybackEvent> get playbackEventStream => _eventController.stream;

  @override
  Stream<PlayerState> get playerStateStream => _stateController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration?> get durationStream => _durationController.stream;

  @override
  Stream<PlayerException> get errorStream => _errorController.stream;

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    _position = initialPosition ?? Duration.zero;
    _processingState = ProcessingState.ready;
    _emitState();
    return const Duration(minutes: 3);
  }

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
  }

  @override
  double get speed => _speed;

  @override
  Future<void> play() async {
    _playing = true;
    _processingState = ProcessingState.ready;
    _emitState();
  }

  @override
  Future<void> pause() async {
    _playing = false;
    _emitState();
  }

  @override
  Future<void> stop() async {
    stopCallCount++;
    _playing = false;
    _processingState = ProcessingState.idle;
    _emitState();
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    _position = position ?? Duration.zero;
    _positionController.add(_position);
  }

  void emitTrailingIdleEvent() {
    _emitState();
  }

  void _emitState() {
    if (!_stateController.isClosed) {
      _stateController.add(PlayerState(_playing, _processingState));
    }
    if (!_eventController.isClosed) {
      _eventController.add(
        PlaybackEvent(
          processingState: _processingState,
          updatePosition: _position,
          bufferedPosition: _position,
          duration: const Duration(minutes: 3),
        ),
      );
    }
  }

  @override
  Future<void> dispose() async {
    await _eventController.close();
    await _stateController.close();
    await _positionController.close();
    await _durationController.close();
    await _errorController.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Track> _insertSampleTrack(LibraryRepository repo, int mediaId) async {
  await repo.upsertScannedBatch([
    UpsertTrackInput(
      volumeName: 'external_primary',
      mediaStoreId: mediaId,
      contentUri: 'content://media/external/audio/media/$mediaId',
      title: 'Night Drive $mediaId',
      artist: 'NYRO',
      album: 'Sessions',
      durationMs: 180000,
    ),
  ]);
  final tracks = await repo.getOrderedTracks();
  return tracks.firstWhere((t) => t.mediaStoreId == mediaId);
}

void main() {
  late AppDatabase db;
  late _FakeAudioPlayer player;
  late MusicAudioHandler handler;
  late LibraryRepository libraryRepo;
  late PlaybackRepository playbackRepo;

  setUp(() {
    db = createTestDatabase();
    player = _FakeAudioPlayer();
    libraryRepo = LibraryRepository(db.libraryDao);
    playbackRepo = PlaybackRepository(db.playbackStateDao);
    handler = MusicAudioHandler(
      playbackRepository: playbackRepo,
      libraryRepository: libraryRepo,
      playlistRepository: PlaylistRepository(db.playlistDao),
      player: player,
    );
  });

  tearDown(() async {
    await handler.disposeHandler();
    await db.close();
  });

  test('onTaskRemoved stops audio, persists position, transitions audio_service state to idle, and suppresses trailing ready events', () async {
    final track = await _insertSampleTrack(libraryRepo, 1);
    await handler.playFromSource(
      sourceTracks: [track],
      startTrackId: track.id,
      context: const PlaybackContext.library(),
    );
    await handler.seek(const Duration(seconds: 42));
    await Future<void>.delayed(Duration.zero);

    expect(handler.currentSnapshot.isPlaying, isTrue);
    expect(handler.playbackState.value.playing, isTrue);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
    expect(handler.playbackState.value.controls, isNotEmpty);

    await handler.onTaskRemoved();

    expect(player.stopCallCount, 1);
    expect(player.playing, isFalse);
    expect(handler.currentSnapshot.isPlaying, isFalse);
    expect(handler.playbackState.value.playing, isFalse);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
    expect(handler.playbackState.value.controls, isEmpty);

    final saved = await playbackRepo.loadState();
    expect(saved?.currentTrackId, track.id);
    expect(saved?.positionMs, 42000);

    // Trailing idle stream events from just_audio must never flip
    // processingState back to ready once stopped.
    player.emitTrailingIdleEvent();
    await Future<void>.delayed(Duration.zero);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
    expect(handler.playbackState.value.playing, isFalse);
  });

  test(
    'play after stop cleanly resumes playback and restores controls',
    () async {
      final track = await _insertSampleTrack(libraryRepo, 2);
      await handler.playFromSource(
        sourceTracks: [track],
        startTrackId: track.id,
        context: const PlaybackContext.library(),
      );
      await Future<void>.delayed(Duration.zero);

      await handler.stop();
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );

      await handler.play();
      await Future<void>.delayed(Duration.zero);

      expect(handler.currentSnapshot.isPlaying, isTrue);
      expect(handler.playbackState.value.playing, isTrue);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.ready,
      );
      expect(handler.playbackState.value.controls, isNotEmpty);
    },
  );
}
