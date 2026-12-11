part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveSizeMixin on GetxController, _LiveDataMixin {
  StreamSubscription? _sizeSub;

  void _onSizeChanged((int, int) value) {
    final isVertical = value.$2 > value.$1;
    isPortrait.value = isVertical;
    plPlayerController.isVertical = isVertical;
  }

  void _startSizeSub() {
    if (isPortrait.value) return;
    _stopSizeSub();
    // 鸿蒙 media_kit fork 无合成的 size 流，改用 videoParams
    _sizeSub = plPlayerController.videoPlayerController?.stream.videoParams
        .listen((params) {
          final w = params.w, h = params.h;
          if (w == null || h == null || w == 0 || h == 0) return;
          _onSizeChanged((w, h));
        });
  }

  void _stopSizeSub() {
    _sizeSub?.cancel();
    _sizeSub = null;
  }

  @override
  void onClose() {
    _stopSizeSub();
    super.onClose();
  }
}
