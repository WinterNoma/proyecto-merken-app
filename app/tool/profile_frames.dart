import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:pulsys/main.dart' as pulsys;

Future<void> main() async {
  if (!kProfileMode) {
    throw StateError('Use the profile build for frame measurements.');
  }
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final trace = _FrameTrace(binding);
  trace.attach();
  await pulsys.main();
}

final class _FrameTrace with WidgetsBindingObserver {
  _FrameTrace(this.binding);

  final WidgetsBinding binding;

  void attach() {
    binding.addObserver(this);
    binding.addTimingsCallback(_record);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      binding.removeTimingsCallback(_record);
      binding.removeObserver(this);
    }
  }

  void _record(List<FrameTiming> timings) {
    // Keep each log line below the Android limit, even on high-refresh displays.
    for (var first = 0; first < timings.length; first += 16) {
      final rows = timings.skip(first).take(16).map(_row);
      debugPrintSynchronously('PULSYS_FRAMES_V1 ${rows.join('|')}');
    }
  }

  String _row(FrameTiming frame) => [
    frame.frameNumber,
    frame.timestampInMicroseconds(FramePhase.rasterFinishWallTime),
    frame.buildDuration.inMicroseconds,
    frame.rasterDuration.inMicroseconds,
    frame.totalSpan.inMicroseconds,
    frame.vsyncOverhead.inMicroseconds,
    frame.layerCacheBytes,
    frame.pictureCacheBytes,
  ].join(',');
}
