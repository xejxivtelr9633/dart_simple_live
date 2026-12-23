import 'dart:async';

/// A live URL may expire while the room remains live. Limit each recovery
/// episode, coalesce EOF/error/watchdog signals, and cancel obsolete work.
enum RecoveryResult { reopened, offline, retry }

class LiveRecovery {
  LiveRecovery({
    this.delays = const [
      Duration.zero,
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 15),
    ],
  });

  final List<Duration> delays;
  int _generation = 0;
  int _attempts = 0;
  bool _running = false;
  bool get running => _running;
  bool get exhausted => _attempts >= delays.length;

  void reset() {
    _generation++;
    _attempts = 0;
    _running = false;
  }

  /// Only actual sustained playback, not obtaining a new URL, replenishes
  /// the budget. A server that immediately closes each URL cannot loop forever.
  void stablePlayback() {
    if (!_running) _attempts = 0;
  }

  Future<void> recover({
    required bool Function() active,
    required Future<RecoveryResult> Function(bool Function() current) attempt,
    required void Function() onOffline,
    required void Function() onExhausted,
  }) async {
    if (_running || exhausted || !active()) return;
    final generation = _generation;
    bool current() => _generation == generation && active();
    _running = true;
    try {
      while (current() && !exhausted) {
        await Future<void>.delayed(delays[_attempts++]);
        if (!current()) return;
        RecoveryResult result;
        try {
          result = await attempt(current);
        } catch (_) {
          result = RecoveryResult.retry;
        }
        if (!current()) return;
        if (result == RecoveryResult.reopened) return;
        if (result == RecoveryResult.offline) {
          onOffline();
          return;
        }
      }
      if (current() && exhausted) onExhausted();
    } finally {
      if (_generation == generation) _running = false;
    }
  }
}
