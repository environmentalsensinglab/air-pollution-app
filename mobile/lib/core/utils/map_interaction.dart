import 'package:flutter_map/flutter_map.dart';

/// How every map responds to touch: one finger moves it and two fingers zoom.
/// "Tap, then hold and drag" (one-finger zoom) is off, because on a phone a
/// quick second touch to move the map zoomed it instead.
const kMapInteraction = InteractionOptions(
  flags: InteractiveFlag.all & ~InteractiveFlag.doubleTapDragZoom,
);
