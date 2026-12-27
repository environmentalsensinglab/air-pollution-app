import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/utils/stale_touches.dart';

void main() {
  late List<int> cancelled;
  late StaleTouchGuard guard;

  setUp(() {
    cancelled = [];
    guard = StaleTouchGuard(cancel: cancelled.add);
  });

  PointerDownEvent down(int p) =>
      PointerDownEvent(pointer: p, kind: PointerDeviceKind.touch);

  test('a finger the browser no longer sees is cancelled', () {
    guard.track(down(1)); // its "lifted" event never arrives
    guard.track(down(2));
    guard.release(1);
    expect(cancelled, [1]);
  });

  test('a real two-finger pinch is left alone', () {
    guard.track(down(1));
    guard.track(down(2));
    guard.release(2);
    expect(cancelled, isEmpty);
  });

  test('lifted fingers are forgotten', () {
    guard.track(down(1));
    guard.track(const PointerUpEvent(pointer: 1, kind: PointerDeviceKind.touch));
    guard.track(down(2));
    guard.release(1);
    expect(cancelled, isEmpty);
  });

  test('the mouse is not counted', () {
    guard.track(
      const PointerDownEvent(pointer: 7, kind: PointerDeviceKind.mouse),
    );
    guard.track(down(8));
    guard.release(1);
    expect(cancelled, isEmpty);
  });
}
