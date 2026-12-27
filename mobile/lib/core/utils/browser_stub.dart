import 'package:mobile/core/utils/browser_types.dart';

export 'package:mobile/core/utils/browser_types.dart';

const bool isBrowser = false;

Future<({double lat, double lon})> currentPosition() =>
    Future.error(const LocationException(LocationFailure.unsupported));

bool get isInstalledApp => false;

bool get canPromptInstall => false;

Future<bool> promptInstall() async => false;

String get userAgent => '';

/// Calls [report] with the number of fingers on the screen at each new touch.
void onFingersDown(void Function(int fingers) report) {}
