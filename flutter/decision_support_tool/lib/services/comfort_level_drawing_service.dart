import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:decision_support_tool/services/geocoding_service.dart';
import 'package:decision_support_tool/services/geo_utils.dart';

// ─── Road feature model ───────────────────────────────────────────────────

class ComfortLevelRoadFeature {
  final String street;
  final int level; // 1 (highest comfort) .. 4 (lowest comfort)
  final List<List<double>> path;

  ComfortLevelRoadFeature({
    required this.street,
    required this.level,
    required this.path,
  });
}

// ─── Result model ─────────────────────────────────────────────────────────

class ComfortLevelDrawingResult {
  final String matchedAddress;
  final double lon;
  final double lat;

  /// The road segment(s) the answer was computed from: every segment
  /// that intersects the drawn project area, or — if none do — the
  /// single nearest segment outside it (mirrors the question's own
  /// instructions: average multiple roads found in the area, or use the
  /// closest one if none are found inside it).
  final List<ComfortLevelRoadFeature> matchedRoads;
  final bool usedNearestFallback;
  final double? nearestDistanceMiles;
  final double averageLevel;
  final int roundedLevel;
  final List<List<double>>? drawnPolygon;

  ComfortLevelDrawingResult({
    required this.matchedAddress,
    required this.lon,
    required this.lat,
    required this.matchedRoads,
    required this.usedNearestFallback,
    required this.nearestDistanceMiles,
    required this.averageLevel,
    required this.roundedLevel,
    this.drawnPolygon,
  });
}

/// Service that reads a local, pre-downloaded set of RTC Washoe (BLTS) and
/// RTC Southern Nevada (Level of Comfort) road segments instead of
/// querying either live ArcGIS source. See
/// data_processing/S2Q2_comfort_level/README.md for the data sources.
///
/// Matching mirrors the question's written instructions: find every
/// collector/arterial road segment that intersects the drawn project
/// area; if more than one, average their levels and round .5-up; if none
/// intersect, fall back to the single nearest segment outside the area.
class ComfortLevelDrawingService {
  static const String _assetPath = 'assets/data/comfort_level.json';

  static List<ComfortLevelRoadFeature>? _cachedRoads;

  static Future<ComfortLevelDrawingResult> calculateFromPolygon({
    required String address,
    required List<List<double>> polygonPoints,
  }) async {
    final geocode = await GeocodingService.geocodeAddress(address);
    final roads = await _loadRoads();

    final intersecting = <ComfortLevelRoadFeature>[];
    ComfortLevelRoadFeature? nearestRoad;
    double nearestDist = double.infinity;

    for (final road in roads) {
      if (GeoUtils.polylineIntersectsPolygon(road.path, polygonPoints)) {
        intersecting.add(road);
        continue;
      }
      // Only needed as a fallback if nothing intersects, but computed
      // alongside the intersection pass to avoid a second scan.
      for (final v in road.path) {
        final d = GeoUtils.distanceMilesToPolygon(
          v[0],
          v[1],
          polygonPoints,
        );
        if (d < nearestDist) {
          nearestDist = d;
          nearestRoad = road;
        }
      }
    }

    List<ComfortLevelRoadFeature> matched;
    bool usedNearestFallback;
    double? nearestDistanceMiles;

    if (intersecting.isNotEmpty) {
      matched = intersecting;
      usedNearestFallback = false;
      nearestDistanceMiles = null;
    } else if (nearestRoad != null) {
      matched = [nearestRoad];
      usedNearestFallback = true;
      nearestDistanceMiles = nearestDist;
    } else {
      throw Exception(
        'No comfort-level road data found near your drawn area.\n'
        'Try drawing closer to a collector or arterial roadway.',
      );
    }

    final avgLevel =
        matched.map((r) => r.level).reduce((a, b) => a + b) / matched.length;
    final rounded = _roundHalfUp(avgLevel);

    return ComfortLevelDrawingResult(
      matchedAddress: geocode.matchedAddress,
      lon: geocode.lon,
      lat: geocode.lat,
      matchedRoads: matched,
      usedNearestFallback: usedNearestFallback,
      nearestDistanceMiles: nearestDistanceMiles,
      averageLevel: avgLevel,
      roundedLevel: rounded,
      drawnPolygon: polygonPoints,
    );
  }

  // ── Rounding helper ────────────────────────────────────────────────────

  static int _roundHalfUp(double x) => (x + 0.5).floor().clamp(1, 4);

  // ── Local asset loading ───────────────────────────────────────────────

  static Future<List<ComfortLevelRoadFeature>> _loadRoads() async {
    if (_cachedRoads != null) return _cachedRoads!;

    final jsonString = await rootBundle.loadString(_assetPath);
    final data = jsonDecode(jsonString) as Map<String, dynamic>;
    final rawFeatures = data['features'] as List;

    final roads = <ComfortLevelRoadFeature>[];
    for (final raw in rawFeatures) {
      final f = raw as Map<String, dynamic>;
      final rawPaths = f['paths'] as List;
      for (final rawPath in rawPaths) {
        final path = (rawPath as List)
            .map<List<double>>(
              (p) => [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
            )
            .toList();
        if (path.length < 2) continue;
        roads.add(
          ComfortLevelRoadFeature(
            street: (f['street'] ?? '').toString(),
            level: (f['level'] as num).toInt(),
            path: path,
          ),
        );
      }
    }

    _cachedRoads = roads;
    return roads;
  }

  static void clearCache() {
    _cachedRoads = null;
  }
}
