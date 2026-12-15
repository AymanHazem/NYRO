import 'package:flutter/foundation.dart';

abstract final class AppLogger {
  static void debug(String tag, String message) {
    if (kDebugMode) {
      debugPrint('[NYRO][$tag] $message');
    }
  }

  static void error(
    String tag,
    String message, [
    Object? error,
    StackTrace? stackTrace,
  ]) {
    if (kDebugMode) {
      debugPrint(
        '[NYRO][$tag] ERROR: $message${error != null ? ' ($error)' : ''}',
      );
      if (stackTrace != null) {
        debugPrint(stackTrace.toString());
      }
    }
  }
}
