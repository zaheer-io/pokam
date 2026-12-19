import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Structured location resolved from geocoding or manual pin selection.
class LocationResult {
  const LocationResult({
    required this.lat,
    required this.lng,
    required this.displayName,
    this.city = 'Kochi',
    this.locality = '',
    this.state = 'Kerala',
    this.country = 'India',
  });

  final double lat;
  final double lng;
  final String displayName;
  final String city;
  final String locality;
  final String state;
  final String country;

  Map<String, dynamic> toPayload() => {
    'lat': lat,
    'lng': lng,
    'city': city,
    'locality': locality,
    'state': state,
    'country': country,
  };
}

/// Curated Kerala/Kochi public places used for instant offline suggestions
/// and fallback when a production geocoding endpoint is not configured.
const _localPlaces = <LocationResult>[
  LocationResult(
    lat: 10.0159,
    lng: 76.3419,
    displayName: 'Kakkanad, Kochi',
    locality: 'Kakkanad',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 10.0104,
    lng: 76.3616,
    displayName: 'Infopark Phase 1, Kakkanad',
    locality: 'Infopark',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 10.0261,
    lng: 76.3085,
    displayName: 'Edappally, Kochi',
    locality: 'Edappally',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 10.0270,
    lng: 76.3079,
    displayName: 'Lulu Mall, Edappally',
    locality: 'Edappally',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 10.0320,
    lng: 76.3270,
    displayName: 'Thrikkakara, Kochi',
    locality: 'Thrikkakara',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 10.0085,
    lng: 76.3280,
    displayName: 'Vazhakkala, Kochi',
    locality: 'Vazhakkala',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 9.9946,
    lng: 76.2921,
    displayName: 'Kaloor Stadium, Kochi',
    locality: 'Kaloor',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 9.9816,
    lng: 76.2756,
    displayName: 'Marine Drive, Ernakulam',
    locality: 'Marine Drive',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 9.9658,
    lng: 76.2421,
    displayName: 'Fort Kochi Beach',
    locality: 'Fort Kochi',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 9.9675,
    lng: 76.3186,
    displayName: 'Vyttila Mobility Hub, Kochi',
    locality: 'Vyttila',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 10.1004,
    lng: 76.3570,
    displayName: 'Aluva, Ernakulam',
    locality: 'Aluva',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 9.9312,
    lng: 76.2673,
    displayName: 'Ernakulam South, Kochi',
    locality: 'Ernakulam South',
    city: 'Kochi',
  ),
  LocationResult(
    lat: 8.5241,
    lng: 76.9366,
    displayName: 'Technopark, Thiruvananthapuram',
    locality: 'Kazhakkoottam',
    city: 'Thiruvananthapuram',
  ),
  LocationResult(
    lat: 11.2588,
    lng: 75.7804,
    displayName: 'Kozhikode Beach',
    locality: 'Kozhikode Beach',
    city: 'Kozhikode',
  ),
  LocationResult(
    lat: 12.9716,
    lng: 77.5946,
    displayName: 'MG Road, Bengaluru',
    locality: 'MG Road',
    city: 'Bengaluru',
    state: 'Karnataka',
  ),
];

/// Geocoding service with debouncing, in-memory cache, and rate-limit safety.
/// Configure a production Photon/OSM autocomplete endpoint via:
///   --dart-define=GEOCODING_API_URL=https://your-geocoder.example.com
class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  static const _baseUrl = String.fromEnvironment('GEOCODING_API_URL');
  final Map<String, List<LocationResult>> _cache = {};
  DateTime _lastCall = DateTime.fromMillisecondsSinceEpoch(0);

  List<LocationResult> quickLocalSearch(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return _localPlaces.take(8).toList();
    return _localPlaces
        .where(
          (p) =>
              p.displayName.toLowerCase().contains(q) ||
              p.locality.toLowerCase().contains(q) ||
              p.city.toLowerCase().contains(q),
        )
        .take(8)
        .toList();
  }

  Future<List<LocationResult>> search(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return _localPlaces.take(8).toList();
    if (_cache.containsKey(q)) return _cache[q]!;

    final local = quickLocalSearch(q);
    if (_baseUrl.isEmpty) {
      _cache[q] = local;
      return local;
    }

    // Simple client-side rate limit: min 350ms between remote requests.
    final now = DateTime.now();
    if (now.difference(_lastCall) < const Duration(milliseconds: 350)) {
      return local;
    }
    _lastCall = now;

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final uri = Uri.parse(
        '$_baseUrl/api/?q=${Uri.encodeQueryComponent(q)}&limit=6',
      );
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', 'Pokam/0.4 (Location Picker)');
      final res = await req.close();
      if (res.statusCode != 200) return local;
      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final features = (decoded['features'] as List?) ?? const [];
      final remote = <LocationResult>[];
      for (final f in features) {
        final props = (f['properties'] as Map?) ?? const {};
        final coords = ((f['geometry'] as Map?)?['coordinates'] as List?) ?? [];
        if (coords.length < 2) continue;
        final lng = (coords[0] as num).toDouble();
        final lat = (coords[1] as num).toDouble();
        final name = (props['name'] as String?) ?? '';
        final city =
            (props['city'] as String?) ??
            (props['district'] as String?) ??
            'Kochi';
        final locality =
            (props['locality'] as String?) ??
            (props['suburb'] as String?) ??
            name;
        final state = (props['state'] as String?) ?? 'Kerala';
        final country = (props['country'] as String?) ?? 'India';
        final display = [name, city].where((s) => s.isNotEmpty).join(', ');
        remote.add(
          LocationResult(
            lat: lat,
            lng: lng,
            displayName: display.isEmpty ? city : display,
            city: city,
            locality: locality,
            state: state,
            country: country,
          ),
        );
      }
      final merged = remote.isNotEmpty ? remote : local;
      _cache[q] = merged;
      return merged;
    } catch (_) {
      return local;
    } finally {
      client.close();
    }
  }

  /// Finds the nearest structured locality/city for a manually placed pin.
  LocationResult reverseLocal(double lat, double lng) {
    LocationResult best = _localPlaces.first;
    var bestDist = double.infinity;
    for (final p in _localPlaces) {
      final dLat = p.lat - lat;
      final dLng = p.lng - lng;
      final d = dLat * dLat + dLng * dLng;
      if (d < bestDist) {
        bestDist = d;
        best = p;
      }
    }
    return LocationResult(
      lat: lat,
      lng: lng,
      displayName: best.displayName,
      city: best.city,
      locality: best.locality,
      state: best.state,
      country: best.country,
    );
  }
}
