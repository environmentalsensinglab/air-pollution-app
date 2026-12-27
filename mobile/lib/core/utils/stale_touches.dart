// iPhone Safari sometimes never reports that a finger left the screen. The app
// then believes it is still there, and the next one-finger drag on the map is
// read as a two-finger pinch: it zooms, slowly, instead of moving. The browser
// knows how many fingers are really down, so the forgotten ones are cancelled.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:mobile/core/utils/browser.dart';

class StaleTouchGuard {
  StaleTouchGuard({void Function(int pointer)? cancel})
      : _cancel = cancel ?? GestureBinding.instance.cancelPointer;

  final void Function(int pointer) _cancel;

  /// Fingers the app believes are down, oldest first.
  final _down = <int>{};

  void start() {
    GestureBinding.instance.pointerRouter.addGlobalRoute(track);
    // A moment later, so the new finger has reached the app too.
    onFingersDown((fingers) => Timer.run(() => release(fingers)));
  }

  void track(PointerEvent event) {
    if (event.kind != PointerDeviceKind.touch) return;
    if (event is PointerDownEvent) {
      _down.add(event.pointer);
    } else if (event is PointerUpEvent) {
      _down.remove(event.pointer);
    } else if (event is PointerCancelEvent) {
      _down.remove(event.pointer);
    }
  }

  /// Only [fingers] are really on the screen: the oldest others are gone.
  /// (A cancel carries no device kind, so it is removed from the set here.)
  void release(int fingers) {
    while (_down.length > fingers) {
      final pointer = _down.first;
      _down.remove(pointer);
      _cancel(pointer);
    }
  }
}
