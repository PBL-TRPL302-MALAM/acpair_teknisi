import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import '../services/location_service.dart';
import '../theme/app_colors.dart';

/// Widget peta interaktif asli berbasis ubin peta jalan OpenStreetMap (OSM)
/// yang mendukung pan/geser, pinch-to-zoom, tombol zoom (+/-), tombol pusatkan
/// rute, garis rute jalan antara koordinat teknisi & pelanggan, serta marker
/// posisi teknisi dan lokasi pelanggan yang bergerak real-time mengikuti koordinat.
class InteractiveRouteMap extends StatefulWidget {
  final double? techLat;
  final double? techLng;
  final double? customerLat;
  final double? customerLng;
  final String techLabel;
  final String customerLabel;
  final double height;
  final double initialZoom;
  final bool interactive;
  final void Function(double distanceKm, int etaMinutes)? onRouteCalculated;

  const InteractiveRouteMap({
    super.key,
    required this.techLat,
    required this.techLng,
    required this.customerLat,
    required this.customerLng,
    this.techLabel = 'Anda',
    this.customerLabel = 'Pelanggan',
    this.height = 240,
    this.initialZoom = 14.0,
    this.interactive = true,
    this.onRouteCalculated,
  });

  @override
  State<InteractiveRouteMap> createState() => _InteractiveRouteMapState();
}

class _InteractiveRouteMapState extends State<InteractiveRouteMap> {
  double? _centerLat;
  double? _centerLng;
  double? _deviceLat;
  double? _deviceLng;
  bool _isResolvingDeviceLocation = false;
  late double _zoom;
  bool _userPanned = false;
  Offset? _lastFocalPoint;
  double? _scaleStartZoom;
  List<({double lat, double lng})> _routePoints = const [];
  String? _lastRouteKey;
  int _routeRequestToken = 0;

  bool get _hasTech =>
      widget.techLat != null &&
      widget.techLng != null &&
      !widget.techLat!.isNaN &&
      !widget.techLng!.isNaN &&
      widget.techLat!.abs() > 0.0001 &&
      widget.techLng!.abs() > 0.0001;

  bool get _hasCust =>
      widget.customerLat != null &&
      widget.customerLng != null &&
      !widget.customerLat!.isNaN &&
      !widget.customerLng!.isNaN &&
      widget.customerLat!.abs() > 0.0001 &&
      widget.customerLng!.abs() > 0.0001;

  @override
  void initState() {
    super.initState();
    _zoom = widget.initialZoom;
    _recalculateBounds(forceFit: true);
    _fetchOsrmRouteIfNeeded();
    if (_centerLat == null || _centerLng == null) {
      _resolveDeviceLocationFallback();
    }
  }

  Future<void> _resolveDeviceLocationFallback() async {
    if (_isResolvingDeviceLocation) return;
    _isResolvingDeviceLocation = true;
    try {
      final GeoPoint? pt =
          await LocationService.getCurrentTechnicianPosition(
        syncToBackend: false,
      );
      if (!mounted) return;
      setState(() {
        _isResolvingDeviceLocation = false;
        if (pt != null && pt.isValid) {
          _deviceLat = pt.latitude;
          _deviceLng = pt.longitude;
          if (_centerLat == null || _centerLng == null) {
            _recalculateBounds(forceFit: true);
          }
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isResolvingDeviceLocation = false;
      });
    }
  }

  @override
  void didUpdateWidget(covariant InteractiveRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool coordsChanged = oldWidget.techLat != widget.techLat ||
        oldWidget.techLng != widget.techLng ||
        oldWidget.customerLat != widget.customerLat ||
        oldWidget.customerLng != widget.customerLng;
    if (coordsChanged) {
      if (!_userPanned) {
        _recalculateBounds(forceFit: true);
      }
      _fetchOsrmRouteIfNeeded();
    }
  }

  Future<void> _fetchOsrmRouteIfNeeded() async {
    if (!_hasTech || !_hasCust) {
      if (_routePoints.isNotEmpty && mounted) {
        setState(() {
          _routePoints = const [];
          _lastRouteKey = null;
        });
      }
      return;
    }

    final double tLat = widget.techLat!;
    final double tLng = widget.techLng!;
    final double cLat = widget.customerLat!;
    final double cLng = widget.customerLng!;

    final String routeKey =
        '${tLat.toStringAsFixed(4)},${tLng.toStringAsFixed(4)}->'
        '${cLat.toStringAsFixed(4)},${cLng.toStringAsFixed(4)}';
    if (routeKey == _lastRouteKey) return;
    _lastRouteKey = routeKey;

    final int requestToken = ++_routeRequestToken;
    final Uri uri = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/'
      '$tLng,$tLat;$cLng,$cLat?overview=full&geometries=geojson',
    );

    try {
      final response = await http.get(
        uri,
        headers: const {
          'Accept': 'application/json',
          'User-Agent': 'AcPairTeknisiApp/1.0',
        },
      ).timeout(const Duration(seconds: 6));

      if (!mounted || requestToken != _routeRequestToken) return;
      if (response.statusCode < 200 || response.statusCode >= 300) return;

      final dynamic decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return;
      final dynamic routes = decoded['routes'];
      if (routes is! List || routes.isEmpty) return;
      final dynamic firstRoute = routes.first;
      if (firstRoute is! Map) return;

      final dynamic geometry = firstRoute['geometry'];
      if (geometry is! Map) return;
      final dynamic coords = geometry['coordinates'];
      if (coords is! List || coords.length < 2) return;

      final List<({double lat, double lng})> parsedPoints =
          <({double lat, double lng})>[];
      for (final item in coords) {
        if (item is List && item.length >= 2) {
          final num? lngNum = item[0] is num
              ? item[0] as num
              : num.tryParse(item[0].toString());
          final num? latNum = item[1] is num
              ? item[1] as num
              : num.tryParse(item[1].toString());
          if (latNum != null && lngNum != null) {
            parsedPoints.add((
              lat: latNum.toDouble(),
              lng: lngNum.toDouble(),
            ));
          }
        }
      }

      if (parsedPoints.length < 2) return;

      final num? rawDistanceMeters = firstRoute['distance'] is num
          ? firstRoute['distance'] as num
          : num.tryParse('${firstRoute['distance'] ?? ''}');
      final num? rawDurationSec = firstRoute['duration'] is num
          ? firstRoute['duration'] as num
          : num.tryParse('${firstRoute['duration'] ?? ''}');

      if (!mounted || requestToken != _routeRequestToken) return;
      setState(() {
        _routePoints = parsedPoints;
        if (!_userPanned) {
          _recalculateBounds(forceFit: true);
        }
      });

      if (rawDistanceMeters != null && rawDurationSec != null) {
        final double distKm =
            math.max(0.1, double.parse((rawDistanceMeters / 1000.0).toStringAsFixed(1)));
        final int etaMin = math.max(1, (rawDurationSec / 60.0).ceil());
        widget.onRouteCalculated?.call(distKm, etaMin);
      }
    } catch (_) {
      // Fallback aman: tetap gunakan garis penghubung langsung bila OSRM gagal/timeout
    }
  }

  void _recalculateBounds({bool forceFit = false}) {
    if (_hasTech && _hasCust) {
      final double tLat = widget.techLat!;
      final double tLng = widget.techLng!;
      final double cLat = widget.customerLat!;
      final double cLng = widget.customerLng!;

      _centerLat = (tLat + cLat) / 2.0;
      _centerLng = (tLng + cLng) / 2.0;

      if (forceFit) {
        final double latDiff = (tLat - cLat).abs();
        final double lngDiff = (tLng - cLng).abs();
        final double maxSpan = math.max(latDiff, lngDiff);

        if (maxSpan < 0.004) {
          _zoom = 16.0;
        } else if (maxSpan < 0.012) {
          _zoom = 15.0;
        } else if (maxSpan < 0.03) {
          _zoom = 13.8;
        } else if (maxSpan < 0.07) {
          _zoom = 12.6;
        } else if (maxSpan < 0.16) {
          _zoom = 11.4;
        } else if (maxSpan < 0.4) {
          _zoom = 10.2;
        } else if (maxSpan < 1.0) {
          _zoom = 9.0;
        } else {
          _zoom = 7.5;
        }
      }
    } else if (_hasCust) {
      _centerLat = widget.customerLat!;
      _centerLng = widget.customerLng!;
      if (forceFit) _zoom = 15.0;
    } else if (_hasTech) {
      _centerLat = widget.techLat!;
      _centerLng = widget.techLng!;
      if (forceFit) _zoom = 15.0;
    } else if (_deviceLat != null && _deviceLng != null) {
      _centerLat = _deviceLat!;
      _centerLng = _deviceLng!;
      if (forceFit) _zoom = 15.0;
    }
  }

  static double _lngToWorldX(double lng, double worldSize) {
    return (lng + 180.0) / 360.0 * worldSize;
  }

  static double _latToWorldY(double lat, double worldSize) {
    final double clampedLat = lat.clamp(-85.0511, 85.0511);
    final double latRad = clampedLat * math.pi / 180.0;
    final double mercN = math.log(math.tan((math.pi / 4.0) + (latRad / 2.0)));
    return (0.5 - mercN / (2.0 * math.pi)) * worldSize;
  }

  static double _worldXToLng(double wx, double worldSize) {
    return (wx / worldSize) * 360.0 - 180.0;
  }

  static double _worldYToLat(double wy, double worldSize) {
    final double n = math.pi - 2.0 * math.pi * wy / worldSize;
    return 180.0 / math.pi * math.atan(0.5 * (math.exp(n) - math.exp(-n)));
  }

  Offset _latLngToViewport(double lat, double lng, Size size) {
    final double cLat = _centerLat ?? lat;
    final double cLng = _centerLng ?? lng;
    final double worldSize = 256.0 * math.pow(2.0, _zoom);
    final double cx = _lngToWorldX(cLng, worldSize);
    final double cy = _latToWorldY(cLat, worldSize);
    final double px = _lngToWorldX(lng, worldSize);
    final double py = _latToWorldY(lat, worldSize);
    return Offset(
      size.width / 2.0 + (px - cx),
      size.height / 2.0 + (py - cy),
    );
  }

  void _handleScaleStart(ScaleStartDetails details) {
    if (!widget.interactive || _centerLat == null || _centerLng == null) return;
    _lastFocalPoint = details.localFocalPoint;
    _scaleStartZoom = _zoom;
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    if (!widget.interactive || _centerLat == null || _centerLng == null) return;
    setState(() {
      _userPanned = true;
      if (details.scale != 1.0 && _scaleStartZoom != null) {
        final double zoomDelta = math.log(details.scale) / math.ln2;
        _zoom = (_scaleStartZoom! + zoomDelta).clamp(4.0, 18.0);
      }

      if (_lastFocalPoint != null) {
        final Offset delta = details.localFocalPoint - _lastFocalPoint!;
        _lastFocalPoint = details.localFocalPoint;

        final double worldSize = 256.0 * math.pow(2.0, _zoom);
        final double cx = _lngToWorldX(_centerLng!, worldSize) - delta.dx;
        final double cy = _latToWorldY(_centerLat!, worldSize) - delta.dy;

        _centerLng = _worldXToLng(cx, worldSize).clamp(-180.0, 180.0);
        _centerLat = _worldYToLat(cy, worldSize).clamp(-85.0, 85.0);
      }
    });
  }

  void _zoomBy(double delta) {
    setState(() {
      _userPanned = true;
      _zoom = (_zoom + delta).clamp(4.0, 18.0);
    });
  }

  void _resetFitBounds() {
    setState(() {
      _userPanned = false;
      _recalculateBounds(forceFit: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (_centerLat == null || _centerLng == null) {
            return ClipRect(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _MapGridFallbackPainter(),
                    ),
                  ),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isResolvingDeviceLocation) ...[
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Memuat koordinat perangkat...',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ] else ...[
                            const Icon(
                              Icons.location_off_outlined,
                              size: 17,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Koordinat lokasi belum tersedia',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          final Size size = Size(
            constraints.maxWidth.isFinite ? constraints.maxWidth : 360,
            constraints.maxHeight.isFinite ? constraints.maxHeight : widget.height,
          );

          final Offset? techOffset = _hasTech
              ? _latLngToViewport(widget.techLat!, widget.techLng!, size)
              : null;
          final Offset? custOffset = _hasCust
              ? _latLngToViewport(
                  widget.customerLat!,
                  widget.customerLng!,
                  size,
                )
              : null;
          final List<Offset> routeOffsets = _routePoints.length >= 2
              ? _routePoints
                  .map((p) => _latLngToViewport(p.lat, p.lng, size))
                  .toList(growable: false)
              : const <Offset>[];

          return GestureDetector(
            onScaleStart: _handleScaleStart,
            onScaleUpdate: _handleScaleUpdate,
            child: ClipRect(
              child: Stack(
                children: [
                  // 1. Background Grid Fallback
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _MapGridFallbackPainter(),
                    ),
                  ),

                  // 2. Real OpenStreetMap Tile Layer
                  ..._buildOsmTiles(size),

                  // 3. Route Line Connecting Technician & Customer Coordinates
                  if (techOffset != null && custOffset != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _LiveRouteLinePainter(
                            start: techOffset,
                            end: custOffset,
                            routeOffsets: routeOffsets,
                          ),
                        ),
                      ),
                    ),

                  // 4. Customer Destination Marker
                  if (custOffset != null)
                    Positioned(
                      left: custOffset.dx - 55,
                      top: custOffset.dy - 54,
                      width: 110,
                      child: IgnorePointer(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.error,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.2),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Text(
                                widget.customerLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.error,
                                  width: 2.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.error.withValues(alpha: 0.35),
                                    blurRadius: 8,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.location_on_rounded,
                                size: 17,
                                color: AppColors.error,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // 5. Technician Live GPS Marker
                  if (techOffset != null)
                    Positioned(
                      left: techOffset.dx - 55,
                      top: techOffset.dy - 54,
                      width: 110,
                      child: IgnorePointer(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.2),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Text(
                                widget.techLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        AppColors.primary.withValues(alpha: 0.38),
                                    blurRadius: 10,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.two_wheeler_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // 6. Interactive Zoom & Center Controls
                  if (widget.interactive)
                    Positioned(
                      right: 10,
                      bottom: 24,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildMapBtn(
                            icon: Icons.center_focus_strong_rounded,
                            tooltip: 'Pusatkan Rute',
                            onTap: _resetFitBounds,
                          ),
                          const SizedBox(height: 6),
                          _buildMapBtn(
                            icon: Icons.add_rounded,
                            tooltip: 'Perbesar Peta',
                            onTap: () => _zoomBy(1.0),
                          ),
                          const SizedBox(height: 6),
                          _buildMapBtn(
                            icon: Icons.remove_rounded,
                            tooltip: 'Perkecil Peta',
                            onTap: () => _zoomBy(-1.0),
                          ),
                        ],
                      ),
                    ),

                  // 7. OpenStreetMap Attribution
                  Positioned(
                    right: 6,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '© OpenStreetMap',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildOsmTiles(Size size) {
    if (_centerLat == null || _centerLng == null) return const <Widget>[];
    final int tileZoom = _zoom.floor().clamp(3, 18);
    final double scale = math.pow(2.0, _zoom - tileZoom).toDouble();
    final double scaledTileSize = 256.0 * scale;
    final int maxTileIndex = 1 << tileZoom;
    final double worldSizeAtIntZoom = 256.0 * maxTileIndex;

    final double centerTileX =
        _lngToWorldX(_centerLng!, worldSizeAtIntZoom) / 256.0;
    final double centerTileY =
        _latToWorldY(_centerLat!, worldSizeAtIntZoom) / 256.0;

    final double halfCols = (size.width / scaledTileSize) / 2.0 + 1.0;
    final double halfRows = (size.height / scaledTileSize) / 2.0 + 1.0;

    final int minX = (centerTileX - halfCols).floor();
    final int maxX = (centerTileX + halfCols).floor();
    final int minY = (centerTileY - halfRows).floor();
    final int maxY = (centerTileY + halfRows).floor();

    final List<Widget> tiles = <Widget>[];
    for (int x = minX; x <= maxX; x++) {
      for (int y = minY; y <= maxY; y++) {
        if (y < 0 || y >= maxTileIndex) continue;
        final int wrappedX = ((x % maxTileIndex) + maxTileIndex) % maxTileIndex;
        final double left =
            size.width / 2.0 + (x - centerTileX) * scaledTileSize;
        final double top =
            size.height / 2.0 + (y - centerTileY) * scaledTileSize;

        final String url =
            'https://tile.openstreetmap.org/$tileZoom/$wrappedX/$y.png';

        tiles.add(
          Positioned(
            key: ValueKey('osm_${tileZoom}_${wrappedX}_$y'),
            left: left,
            top: top,
            width: scaledTileSize + 0.6,
            height: scaledTileSize + 0.6,
            child: Image.network(
              url,
              fit: BoxFit.fill,
              headers: const {
                'User-Agent': 'AcPairTeknisiApp/1.0 (Flutter Android)',
              },
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        );
      }
    }
    return tiles;
  }

  Widget _buildMapBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(
              icon,
              size: 17,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MapGridFallbackPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = const Color(0xFFEFF6FF),
    );
    final Paint gridPaint = Paint()
      ..color = const Color(0xFFDBEAFE)
      ..strokeWidth = 1;
    const double step = 32;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LiveRouteLinePainter extends CustomPainter {
  final Offset start;
  final Offset end;
  final List<Offset> routeOffsets;

  const _LiveRouteLinePainter({
    required this.start,
    required this.end,
    this.routeOffsets = const <Offset>[],
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Paint haloPaint = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.25)
      ..strokeWidth = 9
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final Paint linePaint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 4.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final Path path = Path();
    if (routeOffsets.length >= 2) {
      path.moveTo(routeOffsets.first.dx, routeOffsets.first.dy);
      for (int i = 1; i < routeOffsets.length; i++) {
        path.lineTo(routeOffsets[i].dx, routeOffsets[i].dy);
      }
    } else {
      final Offset mid = Offset(
        (start.dx + end.dx) / 2.0,
        math.min(start.dy, end.dy) - 18.0,
      );
      path
        ..moveTo(start.dx, start.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy);
    }

    canvas.drawPath(path, haloPaint);
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant _LiveRouteLinePainter oldDelegate) {
    return oldDelegate.start != start ||
        oldDelegate.end != end ||
        !listEquals(oldDelegate.routeOffsets, routeOffsets);
  }
}
