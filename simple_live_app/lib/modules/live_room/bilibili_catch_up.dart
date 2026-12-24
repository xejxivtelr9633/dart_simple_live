/// A bounded catch-up policy for a live stream. Buffer position is a timestamp,
/// so only the difference from playback position is useful. A cache gap is not
/// a measurement of the broadcaster's real end-to-end delay.
class BilibiliCatchUp {
  static const normalRate = 1.0;
  static const catchUpRate = 1.15;
  static const fastRate = 1.25;
  static const startGap = Duration(seconds: 4);
  static const stopGap = Duration(seconds: 2);
  static const fastGap = Duration(seconds: 8);
  static const slowGap = Duration(seconds: 6);
  int _highSamples = 0;
  double _rate = normalRate;

  void reset() {
    _highSamples = 0;
    _rate = normalRate;
  }

  double update({
    required bool eligible,
    required Duration position,
    required Duration buffer,
  }) {
    final gap = buffer - position;
    if (!eligible || position.isNegative || gap <= stopGap) {
      reset();
      return _rate;
    }
    if (_rate == normalRate) {
      if (gap < startGap) {
        _highSamples = 0;
        return _rate;
      }
      // Ignore one-off cache timestamp spikes during startup or transitions.
      if (++_highSamples < 2) return _rate;
      _rate = gap >= fastGap ? fastRate : catchUpRate;
    } else if (gap >= fastGap) {
      _rate = fastRate;
    } else if (gap < slowGap) {
      _rate = catchUpRate;
    }
    return _rate;
  }
}

/// Serialize rate writes and discard a queued acceleration if a reset (or a
/// newer target rate) superseded it. Failed writes may be retried next sample.
class BilibiliCatchUpRateWriter {
  final Future<void> Function(double) write;
  final double Function() currentRate;
  final void Function(Object) onError;
  double _requestedRate = BilibiliCatchUp.normalRate;
  Future<void> _pending = Future<void>.value();
  bool _closed = false;

  BilibiliCatchUpRateWriter({
    required this.write,
    required this.currentRate,
    required this.onError,
  });

  Future<void> request(double rate) {
    if (_closed || _requestedRate == rate) return _pending;
    _requestedRate = rate;
    _pending = _pending.then((_) async {
      if (_closed || _requestedRate != rate) return;
      try {
        await write(rate);
      } catch (e) {
        if (_requestedRate == rate) _requestedRate = currentRate();
        onError(e);
      }
    });
    return _pending;
  }

  void close() {
    _closed = true;
  }
}
