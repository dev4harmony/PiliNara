import 'package:PiliPlus/common/widgets/gesture/device_kind_scale_gesture_recognizer.dart';
import 'package:flutter/gestures.dart'
    show
        RecognizerCallback,
        GestureRecognizer,
        GestureDisposition,
        Offset,
        PointerCancelEvent,
        PointerDownEvent,
        PointerEvent,
        PointerMoveEvent,
        PointerUpEvent;

mixin PlayerGestureMixin on GestureRecognizer {
  bool isPosAllowed = true;

  @override
  T? invokeCallback<T>(
    String name,
    RecognizerCallback<T> callback, {
    String Function()? debugReport,
  }) {
    if (!isPosAllowed) return null;
    return super.invokeCallback(name, callback, debugReport: debugReport);
  }
}

class PlayerScaleGestureRecognizer extends DeviceKindScaleGestureRecognizer
    with PlayerGestureMixin {
  PlayerScaleGestureRecognizer({
    super.debugOwner,
    super.supportedDevices,
    super.allowedButtonsFilter,
    super.dragStartBehavior,
    super.trackpadScrollCausesScale,
    super.trackpadScrollToScaleFactor,
  });

  // 竖向双指张合时焦点几乎不动，ScaleGestureRecognizer 默认需等 spanSlop(18) 才 accept，
  // 而播放页外层 NestedScrollView 竖向 drag 只需 touchSlop(8，见 main.dart 鸿蒙配置)。
  // 若直接在第二指 down 时立即赢仲裁，会提前踢出 TwoFingerDoubleTapGestureRecognizer 导致
  // 「双指双击快捷开关弹幕」失效；改为双指发生实际移动（任一指位移达 6px，小于外层 8px）
  // 再抢赢仲裁，同时兼顾竖向双指缩放与双指双击。
  static const double _earlyAcceptMoveSlopSq = 36.0;

  final Map<int, Offset> _initialPositions = <int, Offset>{};
  bool _earlyAccepted = false;

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerDownEvent) {
      _initialPositions[event.pointer] = event.position;
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _initialPositions.remove(event.pointer);
    }
    super.handleEvent(event);
    if (event is PointerMoveEvent && pointerCount >= 2 && !_earlyAccepted) {
      final initial = _initialPositions[event.pointer];
      if (initial != null &&
          (event.position - initial).distanceSquared >=
              _earlyAcceptMoveSlopSq) {
        _earlyAccepted = true;
        resolve(GestureDisposition.accepted);
      }
    }
  }

  @override
  void stopTrackingPointer(int pointer) {
    _initialPositions.remove(pointer);
    super.stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _initialPositions.clear();
    _earlyAccepted = false;
    super.didStopTrackingLastPointer(pointer);
  }

  @override
  void dispose() {
    _initialPositions.clear();
    super.dispose();
  }
}
