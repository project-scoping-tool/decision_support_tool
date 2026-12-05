import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:decision_support_tool/services/comfort_level_drawing_service.dart';

/// Data container used by AutoFillMapDialog for the comfort-level map.
class ComfortLevelMapData {
  final double lon;
  final double lat;
  final String matchedAddress;
  final ComfortLevelDrawingResult result;

  ComfortLevelMapData({
    required this.lon,
    required this.lat,
    required this.matchedAddress,
    required this.result,
  });
}

/// Results map: highlights the matched road segment(s) (colored by Level
/// of Comfort, green = best/Level 1 to red = worst/Level 4) plus the
/// drawn project area.
class ComfortLevelMapWidget extends StatelessWidget {
  final double lat;
  final double lon;
  final String matchedAddress;
  final ComfortLevelDrawingResult result;

  const ComfortLevelMapWidget({
    Key? key,
    required this.lat,
    required this.lon,
    required this.matchedAddress,
    required this.result,
  }) : super(key: key);

  static Color _colorForLevel(int level) {
    switch (level) {
      case 1:
        return Colors.green[700]!;
      case 2:
        return Colors.lightGreen[700]!;
      case 3:
        return Colors.orange[700]!;
      default:
        return Colors.red[700]!;
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    final roadPolylines = <Polyline>[];
    for (final road in result.matchedRoads) {
      roadPolylines.add(
        Polyline(
          points: road.path.map((c) => LatLng(c[1], c[0])).toList(),
          color: _colorForLevel(road.level),
          strokeWidth: 5.0,
        ),
      );
    }

    List<LatLng>? drawnOutline;
    if (result.drawnPolygon != null && result.drawnPolygon!.length >= 2) {
      drawnOutline = result.drawnPolygon!.map((c) => LatLng(c[1], c[0])).toList();
    }

    return Dialog(
      insetPadding: const EdgeInsets.all(20.0),
      child: SizedBox(
        width: screenWidth * 0.9,
        height: screenHeight * 0.9,
        child: Column(
          children: [
            // ── Header ──────────────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 16.0,
                vertical: 12.0,
              ),
              decoration: BoxDecoration(
                color: Colors.blue[700],
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(4.0),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(
                          Icons.signpost,
                          color: Colors.white,
                          size: 24.0,
                        ),
                        const SizedBox(width: 10.0),
                        Expanded(
                          child: Text(
                            'Comfort Level Map — $matchedAddress',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18.0,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),

            // ── Map ────────────────────────────────────────────────────────────
            Expanded(
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: LatLng(lat, lon),
                  initialZoom: 15.0,
                  minZoom: 10.0,
                  maxZoom: 18.0,
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.app',
                  ),

                  // 1. Drawn project area
                  if (drawnOutline != null)
                    PolygonLayer(
                      polygons: [
                        Polygon(
                          points: drawnOutline,
                          color: Colors.blue.withOpacity(0.10),
                          borderColor: Colors.blue,
                          borderStrokeWidth: 3.0,
                          isFilled: true,
                        ),
                      ],
                    ),

                  // 2. Matched road segment(s), colored by level
                  if (roadPolylines.isNotEmpty)
                    PolylineLayer(polylines: roadPolylines),

                  // 3. Project address pin
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: LatLng(lat, lon),
                        width: 40,
                        height: 40,
                        child: const Icon(
                          Icons.location_on,
                          color: Colors.green,
                          size: 40,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ── Stats + table panel ─────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(12.0),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                border: Border(top: BorderSide(color: Colors.grey[300]!)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _statItem(
                        'Roads Used',
                        result.matchedRoads.length.toString(),
                        Colors.blue[700]!,
                      ),
                      _statItem(
                        'Avg Level',
                        result.averageLevel.toStringAsFixed(2),
                        Colors.orange[700]!,
                      ),
                      _statItem(
                        'Rounded Level',
                        result.roundedLevel.toString(),
                        Colors.green[700]!,
                      ),
                      if (result.usedNearestFallback)
                        _statItem(
                          'Nearest Dist (mi)',
                          result.nearestDistanceMiles!.toStringAsFixed(3),
                          Colors.purple[700]!,
                        ),
                    ],
                  ),
                  if (result.usedNearestFallback) ...[
                    const SizedBox(height: 6.0),
                    Text(
                      'No collector/arterial roadway was found inside your '
                      'drawn area — using the nearest one outside it.',
                      style: TextStyle(
                        fontSize: 12.0,
                        color: Colors.grey[700],
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8.0),
                  const Divider(height: 1),
                  const SizedBox(height: 6.0),

                  // Matched road table
                  SizedBox(
                    height: 100,
                    child: SingleChildScrollView(
                      child: Table(
                        columnWidths: const {
                          0: FlexColumnWidth(3),
                          1: FlexColumnWidth(1.5),
                        },
                        children: [
                          const TableRow(
                            decoration: BoxDecoration(color: Colors.transparent),
                            children: [_TH('Street'), _TH('Level')],
                          ),
                          for (final r in result.matchedRoads)
                            TableRow(
                              decoration: BoxDecoration(
                                color: _colorForLevel(
                                  r.level,
                                ).withOpacity(0.15),
                              ),
                              children: [
                                _TD(r.street.isEmpty ? 'Unnamed road' : r.street),
                                _TD('${r.level}'),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statItem(String label, String value, Color color) => Column(
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: Colors.grey[600],
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        value,
        style: TextStyle(fontSize: 15, color: color, fontWeight: FontWeight.bold),
      ),
    ],
  );
}

class _TH extends StatelessWidget {
  final String text;
  const _TH(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    child: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
    ),
  );
}

class _TD extends StatelessWidget {
  final String text;
  const _TD(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    child: Text(text, style: const TextStyle(fontSize: 11)),
  );
}
