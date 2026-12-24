import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/live_room/bilibili_catch_up.dart';

void main() {
  test(
    'catch-up requires persistent backlog and uses buffer minus position',
    () {
      final policy = BilibiliCatchUp();
      double sample(int gap) => policy.update(
        eligible: true,
        position: const Duration(seconds: 100),
        buffer: Duration(seconds: 100 + gap),
      );
      expect(sample(3), 1.0);
      expect(sample(5), 1.0);
      expect(sample(3), 1.0);
      expect(sample(5), 1.0);
      expect(sample(5), 1.15);
      expect(sample(10), 1.25);
      expect(sample(7), 1.25); // hysteresis
      expect(sample(5), 1.15);
      expect(sample(2), 1.0);
      expect(sample(1), 1.0);
    },
  );

  test(
    'invalid timestamps, buffering, pause, background or VOD return normal',
    () {
      final policy = BilibiliCatchUp();
      double sample({
        bool eligible = true,
        int position = 100,
        int buffer = 110,
      }) => policy.update(
        eligible: eligible,
        position: Duration(seconds: position),
        buffer: Duration(seconds: buffer),
      );
      sample();
      expect(sample(), 1.25);
      expect(sample(eligible: false), 1.0);
      expect(sample(), 1.0);
      expect(sample(), 1.25);
      expect(sample(buffer: 90), 1.0);
      expect(sample(position: -1), 1.0);
    },
  );

  test('line or room reset discards previous buffered history', () {
    final policy = BilibiliCatchUp();
    double sample() => policy.update(
      eligible: true,
      position: Duration.zero,
      buffer: const Duration(seconds: 12),
    );
    sample();
    expect(sample(), 1.25);
    policy.reset();
    expect(sample(), 1.0);
    expect(sample(), 1.25);
  });
  test('rate reset is serialized after an in-flight acceleration', () async {
    final writes = <double>[];
    final gate = Completer<void>();
    var rate = 1.0;
    final writer = BilibiliCatchUpRateWriter(
      write: (target) async {
        writes.add(target);
        if (target == 1.25) await gate.future;
        rate = target;
      },
      currentRate: () => rate,
      onError: (error) => fail('unexpected rate error: $error'),
    );
    final acceleration = writer.request(1.25);
    await Future<void>.delayed(Duration.zero);
    final reset = writer.request(1.0);
    expect(writes, [1.25]);
    gate.complete();
    await acceleration;
    await reset;
    expect(writes, [1.25, 1.0]);
    expect(rate, 1.0);
  });

  test('superseded queued acceleration is not applied after reset', () async {
    final writes = <double>[];
    final writer = BilibiliCatchUpRateWriter(
      write: (rate) async => writes.add(rate),
      currentRate: () => 1.0,
      onError: (error) => fail('unexpected rate error: $error'),
    );
    final old = writer.request(1.25);
    await writer.request(1.0);
    await old;
    expect(writes, [1.0]);
    writer.close();
    await writer.request(1.25);
    expect(writes, [1.0]);
  });
}
