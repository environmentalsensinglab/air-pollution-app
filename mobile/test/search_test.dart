import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/models/place_suggestion.dart';

void main() {
  test('suggestions parse, with and without a bounding box', () {
    final city = PlaceSuggestion.fromJson({
      'id': 'a',
      'name': 'Eilat',
      'context': '',
      'type': 'city',
      'lat': 29.55,
      'lon': 34.95,
      'bbox': [34.9, 29.5, 35.0, 29.6],
    });
    expect(city.kind, PlaceKind.city);
    expect(city.hasBounds, isTrue);
    expect(city.west, 34.9);
    expect(city.north, 29.6);
    expect(city.label, 'Eilat');

    final street = PlaceSuggestion.fromJson({
      'id': 'b',
      'name': 'Eilat',
      'context': 'Tel-Aviv',
      'type': 'street',
      'lat': 32.05,
      'lon': 34.76,
    });
    expect(street.kind, PlaceKind.street);
    expect(street.hasBounds, isFalse);
    expect(street.label, 'Eilat, Tel-Aviv');
  });

  test('choosing a suggestion sets the shown place and drops a pin', () {
    final provider = LocationSearchProvider();
    provider.beginSearch();
    expect(provider.isSearching, isTrue);

    provider.selectSuggestion(const PlaceSuggestion(
      id: 'a',
      name: 'Eilat',
      context: '',
      kind: PlaceKind.city,
      lat: 29.55,
      lon: 34.95,
      west: 34.9,
      south: 29.5,
      east: 35.0,
      north: 29.6,
    ));

    expect(provider.isSearching, isFalse);
    expect(provider.currentLocation!.displayName, 'Eilat');
    expect(provider.pins.single.label, 'Eilat');
    expect(provider.getCurrentBounds(),
        {'north': 29.6, 'south': 29.5, 'east': 35.0, 'west': 34.9});
  });

  test('a failed or empty search leaves an error the UI can show', () {
    final provider = LocationSearchProvider();
    provider.beginSearch();
    provider.endSearch(error: SearchError.notFound);
    expect(provider.searchError, SearchError.notFound);
    provider.beginSearch(); // typing again clears the old error
    expect(provider.searchError, isNull);
  });
}
