import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/live_room/danmaku_resume.dart';

void main() {
  testWidgets('actual canvas resumes after background pause', (tester) async {
    late DanmakuController canvas;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DanmakuScreen(
      createdController: (controller) => canvas = controller,
      option: DanmakuOption(),
    ))));
    canvas.addDanmaku(DanmakuContentItem('before'));
    await tester.pump(const Duration(milliseconds: 100));
    // This is the exact pause method used by canvas_danmaku's lifecycle observer.
    canvas.clear();
    canvas.pause();
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    // The app must explicitly restore the renderer when the OS resumes it.
    resumeDanmakuOnForeground(
        isForeground: () => true, controller: () => canvas);
    await tester.pump();
    canvas.addDanmaku(DanmakuContentItem('after'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    // The canvas has a 100ms asynchronous tick loop; allow pending ticks
    // to observe disposal.
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('late resume does not touch a departed or background canvas',
      (tester) async {
    var reads = 0;
    resumeDanmakuOnForeground(
        isForeground: () => false,
        controller: () {
          reads++;
          return null;
        });
    await tester.pump();
    expect(reads, 0);
  });
}
