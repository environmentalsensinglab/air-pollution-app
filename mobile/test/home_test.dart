import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile/widgets/history_controls.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/providers/home_place.dart';
import 'package:mobile/core/services/api_client.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/aggregate.dart';
import 'package:mobile/models/polling_box.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/sensor.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:mobile/screens/dashboard_screen.dart';
import 'package:mobile/screens/graphs_screen.dart';
import 'package:mobile/screens/table_screen.dart';
import 'package:mobile/widgets/install_guide.dart';

Sensor _sensor(String id, double lat, double lon, double pm) => Sensor(
  id: id,
  providerSensorId: id.hashCode,
  name: 'Emek Zvulun $id',
  latitude: lat,
  longitude: lon,
  isActive: true,
  boxIds: const ['default'],
  latestReading: Reading(
    id: 'r$id',
    sensorId: id,
    timestamp: DateTime.now().subtract(const Duration(minutes: 2)),
    pm25: pm,
    aqiValue: aqiFromPm25(pm).round(),
    aqiCategory: 'Moderate',
    aqiColor: '#FFFF00',
    temperatureCelsius: 24,
    humidity: 52,
  ),
);

final _sensors = [
  _sensor('a', 31.900, 35.000, 18),
  _sensor('b', 31.905, 35.010, 20),
  _sensor('c', 31.895, 35.020, 16),
];

/// The server: the sensors, and hourly history with one smoky day.
class FakeApi implements ApiClient {
  final List<List<String>> aggregateCalls = [];

  /// (start, end, bucket) of each history request.
  final List<({DateTime start, DateTime end, String? bucket})> aggregateRanges =
      [];

  /// Local midnight of the smoky day.
  final DateTime smokyDay = () {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day - 3);
  }();

  @override
  Future<List<Sensor>> fetchLatestReadings() async => _sensors;

  @override
  Future<List<PollingBox>> fetchBoxes() async => PollingBox.fallback;

  @override
  Future<AggregateResult> fetchAggregate({
    required List<String> sensorIds,
    required DateTime start,
    required DateTime end,
    String? bucket,
    String tz = 'Asia/Jerusalem',
    List<String>? fields,
  }) async {
    aggregateCalls.add(sensorIds);
    aggregateRanges.add((start: start, end: end, bucket: bucket));
    final series = <String, AggregateSeries>{};
    for (final id in sensorIds) {
      final times = <DateTime>[];
      final pm = <double?>[];
      // Hourly for the Home tab; every 10 minutes for graphs, like real data.
      final step = bucket == '1h'
          ? const Duration(hours: 1)
          : const Duration(minutes: 10);
      for (var t = start.toUtc(); t.isBefore(end.toUtc()); t = t.add(step)) {
        final local = t.toLocal();
        final smoky =
            local.year == smokyDay.year &&
            local.month == smokyDay.month &&
            local.day == smokyDay.day;
        times.add(t);
        pm.add(smoky ? 90 : 10 + (local.day % 3).toDouble());
      }
      series[id] = AggregateSeries(times, {
        'pm2_5': pm,
        'aqi': [for (final v in pm) aqiFromPm25(v!).roundToDouble()],
      }, List.filled(times.length, 12));
    }
    return AggregateResult(bucket ?? '1h', series);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Widget> _app(
  Widget child, {
  required SharedPreferences prefs,
  required FakeApi api,
  String lang = 'en',
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  final sensors = SensorProvider(apiClient: api);
  await sensors.fetchLatestReadings();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: sensors),
      ChangeNotifierProvider(create: (_) => HomePlaceProvider(prefs)),
      ChangeNotifierProvider(
        create: (_) => InstallHint(prefs, inBrowser: true, installed: false),
      ),
      ChangeNotifierProvider(
        create: (_) => LocaleProvider(prefs, deviceLocale: Locale(lang)),
      ),
    ],
    child: MaterialApp(
      locale: Locale(lang),
      theme: buildTheme(brightness),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: c!,
      ),
      home: child,
    ),
  );
}

const _home = HomePlace(
  source: PlaceSource.search,
  lat: 31.901,
  lon: 35.008,
  label: "Emek Zvulun St, Modi'in",
);

Future<SharedPreferences> _prefs({HomePlace? place}) async {
  SharedPreferences.setMockInitialValues({'locale': 'en'});
  final prefs = await SharedPreferences.getInstance();
  if (place != null) HomePlaceProvider(prefs).save(place);
  return prefs;
}

void _size(WidgetTester tester, double width, [double height = 900]) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

final _sensorField = find.descendant(
  of: find.byType(MultiSensorPicker),
  matching: find.byType(InputDecorator),
);

/// Opens the graphs' sensor menu, ticks [name] and closes it again.
Future<void> _pickSensor(WidgetTester tester, String name) async {
  await tester.tap(_sensorField.last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.tapAt(const Offset(2, 2));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('first visit: choose a place, saved only on this device', (
    tester,
  ) async {
    _size(tester, 390);
    final api = FakeApi();
    await tester.pumpWidget(
      await _app(
        DashboardScreen(api: api),
        prefs: await _prefs(),
        api: api,
      ),
    );
    await tester.pumpAndSettle();
    final t = AppLocalizations(const Locale('en'));
    expect(find.text(t.choosePlaceTitle), findsOneWidget);
    expect(find.text(t.searchPlace), findsOneWidget);
    expect(find.text(t.pickOnMap), findsOneWidget);
    expect(find.text(t.followSensor), findsOneWidget);
    expect(find.text(t.placePrivacyNote), findsOneWidget);
    expect(find.text(t.installBannerTitle), findsOneWidget);
    // Nothing is asked of the server before a place is chosen.
    expect(api.aggregateCalls, isEmpty);

    await tester.tap(find.text(t.skipWholeArea));
    await tester.pumpAndSettle();
    expect(find.text(t.wholeArea('Modiin')), findsOneWidget);
    expect(find.text(t.hourCardTitle), findsOneWidget);
  });

  testWidgets(
    'a saved place: the air now, this hour on other days, an unusual day left out',
    (tester) async {
      _size(tester, 390, 2400);
      final api = FakeApi();
      await tester.pumpWidget(
        await _app(
          DashboardScreen(api: api),
          prefs: await _prefs(place: _home),
          api: api,
        ),
      );
      await tester.pumpAndSettle();
      final t = AppLocalizations(const Locale('en'));

      expect(find.text(_home.label), findsOneWidget);
      expect(
        find.text(t.homeEstimated(3)),
        findsNothing,
      ); // followed by "· Updated ..."
      expect(find.textContaining(t.homeEstimated(3)), findsOneWidget);
      // Only the sensor ids go to the server, never the place.
      expect(api.aggregateCalls.single.toSet(), {'a', 'b', 'c'});

      // The smoky day is suggested for leaving out.
      final weekday = DateTime(
        api.smokyDay.year,
        api.smokyDay.month,
        api.smokyDay.day,
      );
      final hint = find.textContaining('looks unusual');
      expect(hint, findsOneWidget);
      final before = tester
          .widget<Text>(find.textContaining('the average AQI here was'))
          .data!;
      await tester.tap(find.text(t.leaveOut));
      await tester.pumpAndSettle();
      expect(find.textContaining('looks unusual'), findsNothing);
      expect(find.textContaining(t.hourCardLeftOut(1)), findsOneWidget);
      final after = tester
          .widget<Text>(find.textContaining('the average AQI here was'))
          .data!;
      expect(after, isNot(before)); // the average no longer includes it
      expect(weekday.isBefore(DateTime.now()), isTrue);

      expect(find.text(t.nearestSensors), findsOneWidget);
      expect(find.text('Emek Zvulun a'), findsOneWidget);
    },
  );

  testWidgets('a followed sensor shows that sensor and asks only for it', (
    tester,
  ) async {
    _size(tester, 390, 2400);
    final api = FakeApi();
    const place = HomePlace(
      source: PlaceSource.sensor,
      lat: 31.905,
      lon: 35.010,
      label: 'b',
      sensorId: 'b',
    );
    await tester.pumpWidget(
      await _app(
        DashboardScreen(api: api),
        prefs: await _prefs(place: place),
        api: api,
      ),
    );
    await tester.pumpAndSettle();
    final t = AppLocalizations(const Locale('en'));
    expect(find.text('Emek Zvulun b'), findsOneWidget);
    expect(find.textContaining(t.homeOneSensor), findsOneWidget);
    expect(api.aggregateCalls.single, ['b']);
  });

  for (final lang in ['en', 'he']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'Home fits every width and text size ($lang, ${brightness.name})',
        (tester) async {
          for (final width in <double>[280, 320, 360, 390, 600, 1024, 1400]) {
            for (final scale in [1.0, 2.0]) {
              _size(tester, width, 1600);
              final api = FakeApi();
              await tester.pumpWidget(
                await _app(
                  DashboardScreen(api: api),
                  prefs: await _prefs(place: _home),
                  api: api,
                  lang: lang,
                  brightness: brightness,
                  textScale: scale,
                ),
              );
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: '$width px at ${scale}x',
              );
            }
          }
        },
      );
    }
  }

  testWidgets(
    'first visit fits a 280 px phone at double text size, in Hebrew',
    (tester) async {
      _size(tester, 280, 1200);
      final api = FakeApi();
      await tester.pumpWidget(
        await _app(
          DashboardScreen(api: api),
          prefs: await _prefs(),
          api: api,
          lang: 'he',
          textScale: 2,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('in Hebrew the oldest day is on the right', (tester) async {
    _size(tester, 390, 2400);
    final api = FakeApi();
    await tester.pumpWidget(
      await _app(
        DashboardScreen(api: api),
        prefs: await _prefs(place: _home),
        api: api,
        lang: 'he',
      ),
    );
    await tester.pumpAndSettle();
    final bars = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          (w.properties.label ?? '').contains('AQI') &&
          w.properties.button == true,
    );
    expect(bars, findsNWidgets(7));
    final first = tester.getCenter(bars.first); // the oldest, built first
    final last = tester.getCenter(bars.last);
    expect(first.dx, greaterThan(last.dx));
  });

  testWidgets(
    'Table: Current is the sensor list, History picks a city then a sensor',
    (tester) async {
      _size(tester, 390);
      final api = FakeApi();
      await tester.pumpWidget(
        await _app(const TableScreen(), prefs: await _prefs(), api: api),
      );
      await tester.pumpAndSettle();
      final t = AppLocalizations(const Locale('en'));
      expect(
        find.text('Emek Zvulun a'),
        findsOneWidget,
      ); // the list, not a grid
      await tester.tap(find.text(t.history));
      await tester.pumpAndSettle();
      expect(find.text(t.cityLabel), findsOneWidget);
      expect(find.text('Modiin'), findsOneWidget); // the first city is chosen
      expect(find.text(t.pickSensor), findsWidgets);
      // Sensors are in a menu, not laid out on the screen.
      expect(find.text('Emek Zvulun a'), findsNothing);
    },
  );

  for (final lang in ['en', 'he']) {
    testWidgets(
      'the install guide fits a 280 px phone at double text size ($lang)',
      (tester) async {
        _size(tester, 280, 1600);
        final api = FakeApi();
        const iphone =
            'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';
        await tester.pumpWidget(
          await _app(
            const Scaffold(
              body: InstallGuide(userAgent: iphone, canPrompt: false),
            ),
            prefs: await _prefs(),
            api: api,
            lang: lang,
            textScale: 2,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final t = AppLocalizations(Locale(lang));
        // Guessed from the browser: iPhone and Safari steps.
        expect(find.text(t.iosSafari2), findsOneWidget);
        // The visitor can change the guess.
        await tester.tap(find.text(t.deviceAndroid));
        await tester.tap(find.text('Chrome'));
        await tester.pumpAndSettle();
        expect(find.text(t.androidChrome2), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'hovering over a graph shows the values box without errors, in either corner',
    (tester) async {
      _size(tester, 1280, 900);
      final api = FakeApi();
      await tester.pumpWidget(
        await _app(
          GraphsScreen(api: api),
          prefs: await _prefs(),
          api: api,
        ),
      );
      await tester.pumpAndSettle();
      await _pickSensor(tester, 'Emek Zvulun a');
      await tester.pump(
        const Duration(milliseconds: 400),
      ); // the reload waits 250 ms
      await tester.pumpAndSettle();
      final chart = tester.getRect(find.byType(LineChart));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: chart.center);
      addTearDown(mouse.removePointer);
      // Back and forth across the whole chart, as a hand does.
      for (var i = 0; i <= 40; i++) {
        final x = chart.left + 70 + (chart.width - 80) * ((i % 20) / 19);
        await mouse.moveTo(Offset(x, chart.center.dy));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'at x=$x');
        expect(
          find.textContaining('AQI: '),
          findsOneWidget,
          reason: 'box shown at x=$x',
        );
      }
      // Pointer under the box (top left of the plot): the box moves right.
      await mouse.moveTo(Offset(chart.left + 90, chart.center.dy));
      await tester.pump();
      await tester.pump();
      // The box's line has the value ("AQI: 23"); the legend below has none.
      final box = find.textContaining('AQI: ');
      expect(box, findsOneWidget);
      expect(tester.getCenter(box).dx, greaterThan(chart.center.dx));
      // Pointer on the right: the box is back at the left.
      await mouse.moveTo(Offset(chart.right - 20, chart.center.dy));
      await tester.pump();
      expect(tester.getCenter(box).dx, lessThan(chart.center.dx));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'scrolling on a graph zooms in around the pointer, refetches the window finer, and the buttons move and reset it',
    (tester) async {
      _size(tester, 1280, 900);
      final api = FakeApi();
      await tester.pumpWidget(
        await _app(
          GraphsScreen(api: api),
          prefs: await _prefs(),
          api: api,
        ),
      );
      await tester.pumpAndSettle();
      await _pickSensor(tester, 'Emek Zvulun a');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      final whole = api.aggregateRanges.last;
      final wholeSpan = whole.end.difference(whole.start);
      LineChartData chartData() =>
          tester.widget<LineChart>(find.byType(LineChart)).data;
      final before = chartData();
      expect(before.maxX - before.minX, closeTo(wholeSpan.inMinutes, 1));

      // Three wheel notches up, over the middle of the plot.
      final chart = tester.getRect(find.byType(LineChart));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: chart.center);
      addTearDown(mouse.removePointer);
      for (var i = 0; i < 3; i++) {
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: chart.center,
            scrollDelta: const Offset(0, -100),
          ),
        );
        await tester.pump();
      }
      final zoomed = chartData();
      final span = zoomed.maxX - zoomed.minX;
      expect(span, closeTo(wholeSpan.inMinutes * 0.8 * 0.8 * 0.8, 2));
      // The pointer's moment stays in the window.
      final pointerX =
          before.minX +
          (before.maxX - before.minX) *
              ((chart.center.dx - chart.left - 62) / (chart.width - 66));
      expect(zoomed.minX, lessThan(pointerX));
      expect(zoomed.maxX, greaterThan(pointerX));
      expect(find.byTooltip('Show the whole range'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // After a pause the window is fetched again, finer than the whole range.
      final calls = api.aggregateRanges.length;
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(api.aggregateRanges.length, calls + 1);
      final fine = api.aggregateRanges.last;
      expect(fine.bucket, 'raw');
      // The window plus half a window on each side, inside the range.
      expect(fine.start.isBefore(whole.start), isFalse);
      expect(fine.end.isAfter(whole.end), isFalse);
      expect(find.textContaining('Every reading'), findsWidgets);

      // The value axis fits the points on screen, on round numbers.
      final y = chartData();
      expect(y.minY, isNotNull);
      expect(y.maxY, greaterThan(y.minY));

      // Earlier moves the window back by half its width.
      final beforePan = chartData();
      await tester.tap(find.byTooltip('Earlier'));
      await tester.pump();
      final panned = chartData();
      expect(panned.maxX - panned.minX, closeTo(span, 1));
      expect(panned.minX, lessThan(beforePan.minX));

      // Reset shows everything again.
      await tester.tap(find.byTooltip('Show the whole range'));
      await tester.pumpAndSettle();
      final reset = chartData();
      expect(reset.maxX - reset.minX, closeTo(wholeSpan.inMinutes, 1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pinching with two fingers zooms; dragging with the mouse moves',
    (tester) async {
      _size(tester, 1280, 900);
      final api = FakeApi();
      await tester.pumpWidget(
        await _app(
          GraphsScreen(api: api),
          prefs: await _prefs(),
          api: api,
        ),
      );
      await tester.pumpAndSettle();
      await _pickSensor(tester, 'Emek Zvulun a');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      LineChartData chartData() =>
          tester.widget<LineChart>(find.byType(LineChart)).data;
      final whole = chartData().maxX - chartData().minX;
      final c = tester.getRect(find.byType(LineChart)).center;

      final a = await tester.startGesture(c - const Offset(50, 0), pointer: 1);
      final b = await tester.startGesture(c + const Offset(50, 0), pointer: 2);
      for (var i = 1; i <= 10; i++) {
        await a.moveTo(c - Offset(50.0 + i * 15, 0));
        await b.moveTo(c + Offset(50.0 + i * 15, 0));
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pump();
      final pinched = chartData();
      expect(pinched.maxX - pinched.minX, lessThan(whole * 0.5));
      expect(tester.takeException(), isNull);

      // Dragging right with the mouse shows earlier times.
      final mouse = await tester.startGesture(
        c,
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await mouse.moveBy(const Offset(200, 0));
      await tester.pump();
      await mouse.up();
      await tester.pump();
      final dragged = chartData();
      expect(dragged.minX, lessThan(pinched.minX));
      expect(
        dragged.maxX - dragged.minX,
        closeTo(pinched.maxX - pinched.minX, 1),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'on a phone the sensors are picked from a menu like History, several at '
    'once, and the graph gets most of the screen',
    (tester) async {
      _size(tester, 375, 620);
      final api = FakeApi();
      await tester.pumpWidget(
        await _app(GraphsScreen(api: api), prefs: await _prefs(), api: api),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CheckboxListTile), findsNothing);
      await tester.tap(_sensorField.last);
      await tester.pumpAndSettle();
      final boxes = find.byType(CheckboxListTile);
      await tester.tap(boxes.at(0));
      await tester.pumpAndSettle();
      await tester.tap(boxes.at(1));
      await tester.pump(const Duration(milliseconds: 400));
      // Still open after two ticks.
      expect(boxes, findsWidgets);
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(boxes, findsNothing);
      expect(find.textContaining('2 selected'), findsOneWidget);
      expect(tester.getSize(find.byType(LineChart)).height, greaterThan(250));
      expect(tester.takeException(), isNull);
    },
  );
}
