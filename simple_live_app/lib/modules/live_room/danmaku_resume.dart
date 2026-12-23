import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/widgets.dart';

/// canvas_danmaku pauses its animation on AppLifecycleState.paused, but
/// version 0.2.7 does not resume it on AppLifecycleState.resumed.
/// Run after the lifecycle notification and use the currently mounted canvas.
void resumeDanmakuOnForeground({
  required bool Function() isForeground,
  required DanmakuController? Function() controller,
}) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (isForeground()) controller()?.resume();
  });
  WidgetsBinding.instance.ensureVisualUpdate();
}
