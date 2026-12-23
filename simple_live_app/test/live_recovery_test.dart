import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/live_room/live_recovery.dart';

void main() {
  LiveRecovery engine() => LiveRecovery(delays: List.filled(3, Duration.zero));

  test('EOF and error coalesce; a fresh URL is resolved once', () async {
    final r = engine();
    final gate = Completer<RecoveryResult>();
    int requests = 0;
    Future<void> recover() => r.recover(
          active: () => true,
          attempt: (_) {
            requests++;
            return gate.future;
          },
          onOffline: () => fail('unexpected offline'),
          onExhausted: () => fail('unexpected exhaustion'),
        );
    final first = recover();
    await Future<void>.delayed(Duration.zero);
    await recover();
    gate.complete(RecoveryResult.reopened);
    await first;
    expect(requests, 1);
  });

  test(
    'repeated immediate EOF is bounded until actual stable playback',
    () async {
      final r = engine();
      int requests = 0;
      Future<void> recover() => r.recover(
            active: () => true,
            attempt: (_) async {
              requests++;
              return RecoveryResult.reopened;
            },
            onOffline: () => fail('unexpected offline'),
            onExhausted: () {},
          );
      for (var i = 0; i < 6; i++) {
        await recover();
      }
      expect(requests, 3);
      expect(r.exhausted, isTrue);
      r.stablePlayback();
      await recover();
      expect(requests, 4);
    },
  );

  test('temporary errors retry without falsely marking off air', () async {
    final r = engine();
    int requests = 0;
    await r.recover(
      active: () => true,
      attempt: (_) async {
        if (++requests == 1) throw StateError('temporary network error');
        return requests == 2 ? RecoveryResult.retry : RecoveryResult.reopened;
      },
      onOffline: () => fail('unexpected offline'),
      onExhausted: () => fail('unexpected exhaustion'),
    );
    expect(requests, 3);
  });

  test(
    'invalidated room ignores late response and new recovery is independent',
    () async {
      final r = engine();
      final old = Completer<void>();
      bool appliedOld = false;
      final stale = r.recover(
        active: () => true,
        attempt: (current) async {
          await old.future;
          appliedOld = current();
          return RecoveryResult.offline;
        },
        onOffline: () => fail('old room update'),
        onExhausted: () => fail('old room update'),
      );
      await Future<void>.delayed(Duration.zero);
      r.reset();
      int newRequests = 0;
      await r.recover(
        active: () => true,
        attempt: (_) async {
          newRequests++;
          return RecoveryResult.reopened;
        },
        onOffline: () => fail('new room unexpectedly offline'),
        onExhausted: () => fail('new room exhausted'),
      );
      old.complete();
      await stale;
      expect(appliedOld, isFalse);
      expect(newRequests, 1);
    },
  );

  test('exhaustion is reported exactly once, not as offline', () async {
    final r = engine();
    int terminal = 0;
    int requests = 0;
    Future<void> recover() => r.recover(
          active: () => true,
          attempt: (_) async {
            requests++;
            return RecoveryResult.retry;
          },
          onOffline: () => fail('a failed URL is not evidence of offline'),
          onExhausted: () => terminal++,
        );
    await recover();
    await recover();
    expect(requests, 3);
    expect(terminal, 1);
  });
}
