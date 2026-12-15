sealed class AppFailure implements Exception {
  const AppFailure(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => '$runtimeType: $message';
}

final class PermissionFailure extends AppFailure {
  const PermissionFailure(super.message, [super.cause]);
}

final class MediaStoreFailure extends AppFailure {
  const MediaStoreFailure(super.message, [super.cause]);
}

final class ScanInterruptedFailure extends AppFailure {
  const ScanInterruptedFailure(super.message, [super.cause]);
}

final class DatabaseFailure extends AppFailure {
  const DatabaseFailure(super.message, [super.cause]);
}

final class TrackUnavailableFailure extends AppFailure {
  const TrackUnavailableFailure(super.message, [super.cause]);
}

final class PlaybackFailure extends AppFailure {
  const PlaybackFailure(super.message, [super.cause]);
}

final class ValidationFailure extends AppFailure {
  const ValidationFailure(super.message, [super.cause]);
}
