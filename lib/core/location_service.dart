import 'dart:convert';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

class LocationResult {
  const LocationResult({
    required this.lat,
    required this.lng,
    required this.displayName,
    required this.city,
    this.locality = '',
    this.state = '',
    this.country = '',
  });

  final double lat;
  final double lng;
  final String displayName;
  final String city;
  final String locality;
  final String state;
  final String country;

  static LocationResult? fromPayload(Object? value) {
    if (value is! Map || value['lat'] is! num || value['lng'] is! num) {
      return null;
    }
    final city = value['city'] as String? ?? '';
    final locality = value['locality'] as String? ?? '';
    final state = value['state'] as String? ?? '';
    final country = value['country'] as String? ?? '';
    final label = [
      locality,
      city,
    ].where((name) => name.trim().isNotEmpty).toSet().join(', ');
    return LocationResult(
      lat: (value['lat'] as num).toDouble(),
      lng: (value['lng'] as num).toDouble(),
      city: city,
      locality: locality,
      state: state,
      country: country,
      displayName: label.isNotEmpty ? label : 'Selected area',
    );
  }

  Map<String, dynamic> toPayload() => {
    'lat': coarseCoordinate(lat),
    'lng': coarseCoordinate(lng),
    'city': city.isEmpty ? displayName : city,
    'locality': locality,
    'state': state,
    'country': country,
  };
}

double coarseCoordinate(double value) => (value * 100).round() / 100;

enum LocationFailure { serviceOff, denied, settings, unavailable }

const _localPlaces = <LocationResult>[
  LocationResult(lat: 10.0014, lng: 76.3069, displayName: 'Palarivattom, Kochi', locality: 'Palarivattom', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 10.0085, lng: 76.3060, displayName: 'Palarivattom Metro Station, Kochi', locality: 'Palarivattom', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 10.0159, lng: 76.3419, displayName: 'Kakkanad, Kochi', locality: 'Kakkanad', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 10.0104, lng: 76.3616, displayName: 'Infopark Phase 1, Kakkanad', locality: 'Infopark', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 10.0261, lng: 76.3085, displayName: 'Edappally, Kochi', locality: 'Edappally', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 10.0270, lng: 76.3079, displayName: 'Lulu Mall, Edappally', locality: 'Edappally', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 10.0320, lng: 76.3270, displayName: 'Thrikkakara, Kochi', locality: 'Thrikkakara', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 10.0085, lng: 76.3280, displayName: 'Vazhakkala, Kochi', locality: 'Vazhakkala', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9946, lng: 76.2921, displayName: 'Kaloor, Kochi', locality: 'Kaloor', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9973, lng: 76.3007, displayName: 'Kaloor Stadium, Kochi', locality: 'Kaloor', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9816, lng: 76.2756, displayName: 'Marine Drive, Ernakulam', locality: 'Marine Drive', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9658, lng: 76.2421, displayName: 'Fort Kochi Beach, Kochi', locality: 'Fort Kochi', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9675, lng: 76.3186, displayName: 'Vyttila Mobility Hub, Kochi', locality: 'Vyttila', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9600, lng: 76.2995, displayName: 'Panampilly Nagar, Kochi', locality: 'Panampilly Nagar', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9312, lng: 76.2673, displayName: 'Ernakulam South, Kochi', locality: 'Ernakulam South', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9895, lng: 76.2869, displayName: 'Ernakulam North, Kochi', locality: 'Ernakulam North', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9746, lng: 76.2832, displayName: 'MG Road, Ernakulam', locality: 'MG Road', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9950, lng: 76.3142, displayName: 'Thammanam, Kochi', locality: 'Thammanam', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9980, lng: 76.3188, displayName: 'Vennala, Kochi', locality: 'Vennala', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 10.0056, lng: 76.3220, displayName: 'Padamugal, Kakkanad', locality: 'Padamugal', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 10.0531, lng: 76.3282, displayName: 'Kalamassery, Kochi', locality: 'Kalamassery', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9478, lng: 76.3187, displayName: 'Maradu, Kochi', locality: 'Maradu', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9469, lng: 76.3490, displayName: 'Tripunithura, Kochi', locality: 'Tripunithura', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 9.9437, lng: 76.2981, displayName: 'Thevara, Kochi', locality: 'Thevara', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 10.1004, lng: 76.3570, displayName: 'Aluva, Ernakulam', locality: 'Aluva', city: 'Kochi', state: 'Kerala', country: 'India'),
  LocationResult(lat: 8.5241, lng: 76.9366, displayName: 'Technopark, Thiruvananthapuram', locality: 'Kazhakkoottam', city: 'Thiruvananthapuram', state: 'Kerala', country: 'India'),
  LocationResult(lat: 11.2588, lng: 75.7804, displayName: 'Kozhikode Beach', locality: 'Kozhikode Beach', city: 'Kozhikode', state: 'Kerala', country: 'India'),
  LocationResult(lat: 12.9716, lng: 77.5946, displayName: 'MG Road, Bengaluru', locality: 'MG Road', city: 'Bengaluru', state: 'Karnataka', country: 'India'),
];

class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();
  static const _baseUrl = String.fromEnvironment(
    'GEOCODING_API_URL',
    defaultValue: 'https://photon.komoot.io',
  );
  final _cache = <String, List<LocationResult>>{};

  final recentMeetupAreas = <LocationResult>[];

  void rememberMeetupArea(LocationResult area) {
    final coarse = LocationResult(
      lat: coarseCoordinate(area.lat),
      lng: coarseCoordinate(area.lng),
      displayName: area.locality.isNotEmpty
          ? area.locality
          : area.city.isNotEmpty
          ? area.city
          : area.displayName,
      city: area.city,
      locality: area.locality,
      state: area.state,
      country: area.country,
    );
    recentMeetupAreas.removeWhere(
      (item) => item.lat == coarse.lat && item.lng == coarse.lng,
    );
    recentMeetupAreas.insert(0, coarse);
    if (recentMeetupAreas.length > 3) recentMeetupAreas.removeLast();
  }

  List<LocationResult> publicSpots(double lat, double lng) {
    double distanceSquared(LocationResult p) =>
        (p.lat - lat) * (p.lat - lat) + (p.lng - lng) * (p.lng - lng);
    final nearby =
        _localPlaces
            .where(
              (p) =>
                  [
                    'Beach',
                    'Stadium',
                    'Marine Drive',
                    'Metro Station',
                  ].any(p.displayName.contains) &&
                  distanceSquared(p) < .0144,
            )
            .toList()
          ..sort((a, b) => distanceSquared(a).compareTo(distanceSquared(b)));
    return nearby.take(3).toList();
  }

  List<LocationResult> _localMatches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return _localPlaces
        .where(
          (p) =>
              p.displayName.toLowerCase().contains(q) ||
              p.locality.toLowerCase().contains(q) ||
              p.city.toLowerCase().contains(q),
        )
        .take(5)
        .toList();
  }

  LocationResult _nearestLocal(double lat, double lng) {
    var best = _localPlaces.first;
    var bestDist = double.infinity;
    for (final p in _localPlaces) {
      final dLat = p.lat - lat;
      final dLng = p.lng - lng;
      final d = math.sqrt(dLat * dLat + dLng * dLng);
      if (d < bestDist) {
        bestDist = d;
        best = p;
      }
    }
    return LocationResult(
      lat: lat,
      lng: lng,
      displayName: 'Near ${best.displayName}',
      city: best.city,
      locality: best.locality,
      state: best.state,
      country: best.country,
    );
  }

  Future<List<LocationResult>> search(String query) async {
    final text = query.trim();
    if (text.length < 2) return [];
    final key = text.toLowerCase();
    if (_cache.containsKey(key)) return _cache[key]!;

    final local = _localMatches(text);
    List<LocationResult> remote = const [];
    try {
      remote = await _request('api', {
        'q': text,
        'limit': '6',
        'lat': '10.0159',
        'lon': '76.3419',
      });
    } catch (_) {
      // Fall back gracefully to curated local places when network/geocoder fails.
    }

    final seen = <String>{};
    final merged = <LocationResult>[];
    for (final place in [...local, ...remote]) {
      final id = place.displayName.toLowerCase();
      if (seen.add(id)) merged.add(place);
    }
    final output = merged.take(8).toList();
    if (_cache.length >= 60) _cache.remove(_cache.keys.first);
    if (output.isNotEmpty) _cache[key] = output;
    return output;
  }

  /// Always returns a readable place name — never raw coordinates.
  Future<LocationResult> resolvePin(double lat, double lng) async {
    try {
      final results = await _request('reverse', {
        'lat': lat.toStringAsFixed(4),
        'lon': lng.toStringAsFixed(4),
        'limit': '1',
      });
      if (results.isNotEmpty) {
        final place = results.first;
        return LocationResult(
          lat: lat,
          lng: lng,
          displayName: place.displayName,
          city: place.city,
          locality: place.locality,
          state: place.state,
          country: place.country,
        );
      }
    } catch (_) {
      // Fall back to nearest named locality instead of showing coordinates.
    }
    return _nearestLocal(lat, lng);
  }

  Future<LocationResult> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw LocationFailure.serviceOff;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw LocationFailure.settings;
    }
    if (permission == LocationPermission.denied) throw LocationFailure.denied;
    final Position position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 14),
        ),
      );
    } catch (_) {
      throw LocationFailure.unavailable;
    }
    return resolvePin(
      coarseCoordinate(position.latitude),
      coarseCoordinate(position.longitude),
    );
  }

  Future<List<LocationResult>> _request(
    String route,
    Map<String, String> query,
  ) async {
    final base = Uri.parse(_baseUrl);
    final uri = base.replace(
      pathSegments: [
        ...base.pathSegments.where((s) => s.isNotEmpty),
        route,
        '',
      ],
      queryParameters: query,
    );
    final response = await http
        .get(
          uri,
          headers: const {'User-Agent': 'Pokam/0.5 (Kochi local plans)'},
        )
        .timeout(const Duration(seconds: 6));
    if (response.statusCode != 200) {
      throw StateError('Place search unavailable.');
    }
    final features =
        (jsonDecode(response.body) as Map)['features'] as List? ?? [];
    final places = <LocationResult>[];
    for (final feature in features.whereType<Map>()) {
      final coordinates =
          (feature['geometry'] as Map?)?['coordinates'] as List?;
      final props = feature['properties'] as Map?;
      if (coordinates == null ||
          coordinates.length < 2 ||
          coordinates[0] is! num ||
          coordinates[1] is! num ||
          props == null) {
        continue;
      }
      final locality = (props['locality'] ?? props['suburb'] ?? '') as String;
      final city =
          (props['city'] ?? props['district'] ?? props['county'] ?? '')
              as String;
      final state = props['state'] as String? ?? '';
      final country = props['country'] as String? ?? '';
      final display = [
        props['name'] as String? ?? '',
        locality,
        city,
        state,
        country,
      ].where((part) => part.isNotEmpty).toSet().join(', ');
      if (display.isEmpty) continue;
      places.add(
        LocationResult(
          lat: (coordinates[1] as num).toDouble(),
          lng: (coordinates[0] as num).toDouble(),
          displayName: display,
          city: city,
          locality: locality,
          state: state,
          country: country,
        ),
      );
    }
    return places;
  }
}
