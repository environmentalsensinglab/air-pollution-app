import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<LocaleProvider> provider(Map<String, Object> saved, String device) async {
  SharedPreferences.setMockInitialValues(saved);
  return LocaleProvider(await SharedPreferences.getInstance(),
      deviceLocale: Locale(device));
}

void main() {
  test('defaults to Hebrew on a Hebrew device, English otherwise', () async {
    expect((await provider({}, 'he')).locale.languageCode, 'he');
    expect((await provider({}, 'iw')).locale.languageCode, 'he'); // legacy code
    expect((await provider({}, 'fr')).locale.languageCode, 'en');
  });

  test('a saved choice wins over the device language', () async {
    expect((await provider({'locale': 'en'}, 'he')).locale.languageCode, 'en');
  });

  test('switching language is remembered for the next launch', () async {
    final p = await provider({}, 'en');
    p.toggle();
    expect(p.locale.languageCode, 'he');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('locale'), 'he');
  });
}
