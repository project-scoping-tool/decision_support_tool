import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:decision_support_tool/services/geocoding_service.dart';
import 'package:decision_support_tool/services/geo_utils.dart';

class SchoolsQueryResult {
  final int count;
  final String matchedAddress;
  final double lon;
  final double lat;
  final String answer;
  final int layerId;

  SchoolsQueryResult({
    required this.count,
    required this.matchedAddress,
    required this.lon,
    required this.lat,
    required this.answer,
    required this.layerId,
  });
}

/// Counts schools within a half-mile radius of an address using a local
/// dataset instead of a live ArcGIS FeatureServer query.
///
/// Local dataset: assets/data/clark_county_schools.json for Clark-County-
/// area jurisdictions (the "CCSD Campuses" layer only — polygon campus
/// footprints; that's the same single layer the previous live
/// implementation always ended up querying via
/// SchoolsQueryService._pickBestSchoolLayer(), see
/// data_processing/Q8/README.md), or assets/data/washoe_county_schools.json
/// for Washoe County. The Washoe source (Washoe County GIS Open Data's
/// "Schools" layer) is point geometry rather than campus polygons — there's
/// no equivalent building-footprint layer there — so each feature is either
/// a `rings` polygon or a `lon`/`lat` point, and both are counted within
/// the same buffer (haversine distance for points, same as bus stops).
class SchoolsQueryService {
  static const String _clarkAssetPath = 'assets/data/clark_county_schools.json';
  static const String _washoeAssetPath = 'assets/data/washoe_county_schools.json';
  static const double _bufferMiles = 0.5; // 1/2 mile radius

  /// ArcGIS layer id of "CCSD Campuses" in the Clark County source
  /// FeatureServer — kept only for the result dialog's "Data from ... layer
  /// $layerId" text. Washoe's result uses the same id for simplicity since
  /// that dialog text isn't jurisdiction-specific.
  static const int _layerId = 1;

  static final Map<String, List<List<List<double>>>> _cachedRingsByPath = {};
  static final Map<String, List<List<double>>> _cachedPointsByPath = {};

  static Future<SchoolsQueryResult> countSchoolsNearAddress(
    String address, {
    required String jurisdiction,
  }) async {
    final assetPath = jurisdiction == 'Washoe County'
        ? _washoeAssetPath
        : _clarkAssetPath;
    final geocode = await GeocodingService.geocodeAddress(address);
    final (rings, points) = await _loadCampusShapes(assetPath);

    int count = 0;
    for (final ring in rings) {
      if (GeoUtils.distanceMilesToPolygon(geocode.lon, geocode.lat, ring) <=
          _bufferMiles) {
        count++;
      }
    }
    for (final point in points) {
      if (GeoUtils.distanceMilesHaversine(
            geocode.lon,
            geocode.lat,
            point[0],
            point[1],
          ) <=
          _bufferMiles) {
        count++;
      }
    }

    String answer;
    if (count == 0) {
      answer = '0';
    } else if (count == 1) {
      answer = '1';
    } else {
      answer = '>1';
    }

    return SchoolsQueryResult(
      count: count,
      matchedAddress: geocode.matchedAddress,
      lon: geocode.lon,
      lat: geocode.lat,
      answer: answer,
      layerId: _layerId,
    );
  }

  /// Loads and caches every campus shape from [assetPath] -- the outer ring
  /// of each polygon feature, and the [lon, lat] of each point feature.
  static Future<(List<List<List<double>>>, List<List<double>>)>
  _loadCampusShapes(String assetPath) async {
    final cachedRings = _cachedRingsByPath[assetPath];
    final cachedPoints = _cachedPointsByPath[assetPath];
    if (cachedRings != null && cachedPoints != null) {
      return (cachedRings, cachedPoints);
    }
    final jsonString = await rootBundle.loadString(assetPath);
    final data = jsonDecode(jsonString) as Map<String, dynamic>;
    final features = (data['features'] as List).cast<Map<String, dynamic>>();

    final rings = <List<List<double>>>[];
    final points = <List<double>>[];
    for (final f in features) {
      final rawRings = f['rings'] as List?;
      if (rawRings != null && rawRings.isNotEmpty) {
        final outer = (rawRings[0] as List)
            .map<List<double>>(
              (p) => [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
            )
            .toList();
        rings.add(outer);
        continue;
      }
      final lon = f['lon'];
      final lat = f['lat'];
      if (lon is num && lat is num) {
        points.add([lon.toDouble(), lat.toDouble()]);
      }
    }
    _cachedRingsByPath[assetPath] = rings;
    _cachedPointsByPath[assetPath] = points;
    return (rings, points);
  }

  static void clearCache() {
    _cachedRingsByPath.clear();
    _cachedPointsByPath.clear();
  }
}
