import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:decision_support_tool/services/geo_utils.dart';

class SchoolsMapData {
  final double lon;
  final double lat;
  final String matchedAddress;
  final List<Map<String, dynamic>> schoolFeatures;
  final int layerId;

  SchoolsMapData({
    required this.lon,
    required this.lat,
    required this.matchedAddress,
    required this.schoolFeatures,
    required this.layerId,
  });
}

/// Builds the map overlay for the schools result dialog from the same local
/// dataset SchoolsQueryService counts against, instead of a live ArcGIS
/// query. See data_processing/Q8/README.md. For Washoe County, each feature
/// is a point only (no campus polygon) -- see SchoolsQueryService's own
/// doc comment for why.
class SchoolsMapService {
  static const String _clarkAssetPath = 'assets/data/clark_county_schools.json';
  static const String _washoeAssetPath = 'assets/data/washoe_county_schools.json';
  static const double _bufferMiles = 0.5;

  static final Map<String, List<Map<String, dynamic>>> _cachedFeaturesByPath = {};

  static Future<SchoolsMapData> getMapData({
    required double lon,
    required double lat,
    required String matchedAddress,
    required int layerId,
    required String jurisdiction,
  }) async {
    final assetPath = jurisdiction == 'Washoe County'
        ? _washoeAssetPath
        : _clarkAssetPath;
    final features = await _loadLocalData(assetPath);

    final result = <Map<String, dynamic>>[];
    for (final f in features) {
      final ring = f['ring'] as List<List<double>>?;
      final attrs = {'NAME': f['name']};

      if (ring != null) {
        if (GeoUtils.distanceMilesToPolygon(lon, lat, ring) > _bufferMiles) {
          continue;
        }
        // Boundary polygon.
        result.add({
          'geometry': {
            'rings': [ring],
          },
          'attributes': attrs,
        });
        // Icon marker at centroid, inside the polygon.
        result.add({
          'geometry': {'x': f['lon'], 'y': f['lat']},
          'attributes': attrs,
        });
      } else {
        // Point-only feature (no campus polygon) -- just a marker.
        if (GeoUtils.distanceMilesHaversine(
              lon,
              lat,
              f['lon'] as double,
              f['lat'] as double,
            ) >
            _bufferMiles) {
          continue;
        }
        result.add({
          'geometry': {'x': f['lon'], 'y': f['lat']},
          'attributes': attrs,
        });
      }
    }

    return SchoolsMapData(
      lon: lon,
      lat: lat,
      matchedAddress: matchedAddress,
      schoolFeatures: result,
      layerId: layerId,
    );
  }

  static Future<List<Map<String, dynamic>>> _loadLocalData(
    String assetPath,
  ) async {
    final cached = _cachedFeaturesByPath[assetPath];
    if (cached != null) return cached;
    final jsonString = await rootBundle.loadString(assetPath);
    final data = jsonDecode(jsonString) as Map<String, dynamic>;
    final rawFeatures = (data['features'] as List).cast<Map<String, dynamic>>();

    final features = <Map<String, dynamic>>[];
    for (final f in rawFeatures) {
      final rawRings = f['rings'] as List?;
      final ring = (rawRings == null || rawRings.isEmpty)
          ? null
          : (rawRings[0] as List)
              .map<List<double>>(
                (p) => [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
              )
              .toList();
      final lon = f['lon'];
      final lat = f['lat'];
      if (lon is! num || lat is! num) continue;
      features.add({
        'name': f['name'],
        'lon': lon.toDouble(),
        'lat': lat.toDouble(),
        'ring': ring,
      });
    }
    _cachedFeaturesByPath[assetPath] = features;
    return features;
  }

  static void clearCache() {
    _cachedFeaturesByPath.clear();
  }
}
