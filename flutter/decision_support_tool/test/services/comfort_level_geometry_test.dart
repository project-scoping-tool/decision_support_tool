// Covers the geometry test the comfort-level drawing service relies on
// (GeoUtils.polylineIntersectsPolygon), and sanity-checks the real
// bundled dataset (assets/data/comfort_level.json) that
// ComfortLevelDrawingService loads from -- it's downloaded by
// data_processing/S2Q2_comfort_level/download_comfort_level_data.py from
// two external sources, so this guards against a bad re-download
// (wrong projection, empty paths, out-of-range level values) rather than
// against application logic.
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:decision_support_tool/services/geo_utils.dart';

// A simple 1-mile-ish square project area, closed ring, centered near
// (-115.0, 36.0) -- matches the scale used by
// test/services/crash_polygon_geometry_test.dart.
final _square = [
  [-115.0, 36.0],
  [-114.99, 36.0],
  [-114.99, 36.01],
  [-115.0, 36.01],
  [-115.0, 36.0],
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GeoUtils.polylineIntersectsPolygon', () {
    test('a road fully inside the polygon intersects', () {
      final road = [
        [-114.997, 36.003],
        [-114.995, 36.005],
      ];
      expect(GeoUtils.polylineIntersectsPolygon(road, _square), isTrue);
    });

    test('a road that crosses through the polygon with no vertex inside '
        'it intersects', () {
      final road = [
        [-115.005, 36.005],
        [-114.985, 36.005],
      ];
      expect(GeoUtils.polylineIntersectsPolygon(road, _square), isTrue);
    });

    test('a road entirely outside the polygon does not intersect', () {
      final road = [
        [-114.5, 36.5],
        [-114.4, 36.5],
      ];
      expect(GeoUtils.polylineIntersectsPolygon(road, _square), isFalse);
    });

    test('a road that only touches a single polygon vertex intersects', () {
      final road = [
        [-115.0, 36.0],
        [-115.01, 36.0],
      ];
      expect(GeoUtils.polylineIntersectsPolygon(road, _square), isTrue);
    });
  });

  group('bundled comfort_level.json dataset', () {
    test('every feature has a valid level (1-4) and non-empty paths', () async {
      final jsonString = await rootBundle.loadString(
        'assets/data/comfort_level.json',
      );
      final data = jsonDecode(jsonString) as Map<String, dynamic>;
      final features = data['features'] as List;

      expect(features.length, greaterThan(5000));

      var totalPaths = 0;
      for (final raw in features) {
        final f = raw as Map<String, dynamic>;
        final level = f['level'] as int;
        expect(level, inInclusiveRange(1, 4));

        final paths = f['paths'] as List;
        expect(paths, isNotEmpty);
        for (final path in paths) {
          final points = path as List;
          expect(points.length, greaterThanOrEqualTo(2));
          totalPaths++;

          for (final point in points) {
            final lon = (point[0] as num).toDouble();
            final lat = (point[1] as num).toDouble();
            // Nevada's rough bounding box -- catches a reprojection bug
            // (e.g. forgetting the Web Mercator -> lon/lat conversion
            // for the SNV source) long before it reaches the app.
            expect(lon, inInclusiveRange(-121.0, -113.0));
            expect(lat, inInclusiveRange(34.0, 43.0));
          }
        }
      }
      expect(totalPaths, greaterThan(0));
    });

    test('both source datasets contributed (Washoe BLTS + SNV levels)', () async {
      final jsonString = await rootBundle.loadString(
        'assets/data/comfort_level.json',
      );
      final data = jsonDecode(jsonString) as Map<String, dynamic>;
      final features = (data['features'] as List).cast<Map<String, dynamic>>();

      // Washoe roads sit around 39-40N; SNV roads sit around 36N. If a
      // re-download silently dropped one source, one of these counts
      // would collapse to zero.
      final washoeCount = features.where((f) {
        final paths = f['paths'] as List;
        final firstPoint = (paths.first as List).first as List;
        return (firstPoint[1] as num).toDouble() > 38.0;
      }).length;
      final snvCount = features.length - washoeCount;

      expect(washoeCount, greaterThan(1000));
      expect(snvCount, greaterThan(1000));
    });
  });
}
