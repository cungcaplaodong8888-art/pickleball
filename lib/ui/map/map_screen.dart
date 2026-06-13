import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:ui' as ui;
import 'dart:math' as math;
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui_utils.dart';
import '../../logic/court_provider.dart';
import '../../data/models/court_model.dart';
import '../widgets/court_metadata_widgets.dart';
import '../booking/court_booking_screen.dart';
import '../widgets/ripple_marker.dart';
import '../widgets/neon_path_layer.dart';
import '../widgets/radar_scan_layer.dart';
import '../widgets/cinematic_vfx_overlay.dart';
import '../widgets/live_user_marker.dart';
import 'cluster_detail_screen.dart';

String _safeMapText(String? raw, {String fallback = ''}) {
  final text = sanitizeText(raw).trim();
  if (text.isEmpty) return fallback;
  if (text.contains('Ã') || text.contains('Ä') || text.contains('�')) {
    return fallback;
  }
  return text;
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with TickerProviderStateMixin {
  final _searchCtrl = TextEditingController();
  final _mapCtrl = MapController();
  bool _locating = false;
  Timer? _searchDebounce;
  Position? _currentPosition;

  @override
  void initState() {
    super.initState();
    _initLocation();
    Future.microtask(() {
      if (mounted) context.read<CourtProvider>().loadCourts();
    });
  }

  Future<void> _initLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 10),
        );
        if (mounted) setState(() => _currentPosition = pos);
      }
    } catch (e) {
      debugPrint('GPS error: $e');
    }
  }

  void _animatedMapMove(LatLng destLocation, double destZoom) {
    debugPrint('DEBUG: [Map] Animated move to $destLocation (z:$destZoom)');
    final latTween = Tween<double>(begin: _mapCtrl.camera.center.latitude, end: destLocation.latitude);
    final lngTween = Tween<double>(begin: _mapCtrl.camera.center.longitude, end: destLocation.longitude);
    final zoomTween = Tween<double>(begin: _mapCtrl.camera.zoom, end: destZoom);

    final controller = AnimationController(duration: const Duration(milliseconds: 1200), vsync: this);
    final animation = CurvedAnimation(parent: controller, curve: Curves.easeInOutCubic);

    controller.addListener(() {
      if (!mounted) return;
      _mapCtrl.move(
          LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
          zoomTween.evaluate(animation));
    });

    animation.addStatusListener((status) {
      if (status == AnimationStatus.completed || status == AnimationStatus.dismissed) {
        controller.dispose();
      }
    });

    controller.forward();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _locateMe() async {
    setState(() => _locating = true);
    try {
      bool ok = await Geolocator.isLocationServiceEnabled();
      if (!ok) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return;
      
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      if (!mounted) return;
      _animatedMapMove(LatLng(pos.latitude, pos.longitude), 14.0);
      setState(() => _currentPosition = pos);
    } catch (_) {} 
    finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.bgDark,
      body: _MapTab(
        mapCtrl: _mapCtrl,
        locating: _locating,
        onLocate: _locateMe,
        animatedMove: _animatedMapMove,
        currentPosition: _currentPosition,
      ),
    );
  }
}

class _MapTab extends StatefulWidget {
  final MapController mapCtrl;
  final bool locating;
  final VoidCallback onLocate;
  final Function(LatLng, double) animatedMove;
  final Position? currentPosition;

  const _MapTab({
    required this.mapCtrl,
    required this.locating,
    required this.onLocate,
    required this.animatedMove,
    this.currentPosition,
  });

  @override
  State<_MapTab> createState() => _MapTabState();
}

class _MapTabState extends State<_MapTab> with TickerProviderStateMixin {
  Court? _selectedCourt;
  double _currentZoom = 12.5;
  List<LatLng> _routePoints = [];
  String _navDistance = '';
  String _navDuration = '';
  bool _fetchingRoute = false;
  String _navInstruction = '';
  late AnimationController _radarController;
  late AnimationController _rotationController;
  late AnimationController _userPositionController;
  late final Animation<double> _rotationAnimation;
  StreamSubscription<Position>? _positionStream;
  bool _isNavigating = false;
  double _currentRotation = 0.0;
  List<_RouteLabel> _routeLabels = [];
  Tween<double>? _bearingTween;
  Animation<LatLng>? _userPositionAnimation;
  LatLng? _animatedUserPosition;
  double _userHeading = 0.0;
  LatLng? _previousGpsSample;
  LatLng? _latestGpsSample;

  @override
  void initState() {
    super.initState();
    _radarController = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();
    _rotationController = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _userPositionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..addListener(_handleUserPositionAnimation);
    _rotationAnimation = CurvedAnimation(
      parent: _rotationController,
      curve: Curves.easeInOutCubic,
    );
    _rotationController.addListener(_handleRotationAnimation);
    if (widget.currentPosition != null) {
      final initialPos = LatLng(
        widget.currentPosition!.latitude,
        widget.currentPosition!.longitude,
      );
      _animatedUserPosition = initialPos;
      _rememberGpsSample(initialPos);
      _userHeading = _resolveUserHeading(widget.currentPosition!);
    }
  }

  @override
  void didUpdateWidget(covariant _MapTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final current = widget.currentPosition;
    final previous = oldWidget.currentPosition;
    if (current == null) return;
    if (previous == null ||
        current.latitude != previous.latitude ||
        current.longitude != previous.longitude) {
      _rememberGpsSample(
        LatLng(current.latitude, current.longitude),
      );
      _animateUserPosition(
        current,
        nextPos: LatLng(current.latitude, current.longitude),
      );
    }
  }

  @override
  void dispose() {
    _rotationController.removeListener(_handleRotationAnimation);
    _userPositionController.removeListener(_handleUserPositionAnimation);
    _radarController.dispose();
    _rotationController.dispose();
    _userPositionController.dispose();
    _positionStream?.cancel();
    super.dispose();
  }

  void _startNavigation() {
    if (_routePoints.isEmpty || widget.currentPosition == null) return;
    
    setState(() => _isNavigating = true);
    debugPrint('DEBUG: [Tactical] Navigation started. Animating to start...');

    final userLatLng = LatLng(widget.currentPosition!.latitude, widget.currentPosition!.longitude);
    
    // ── Bay về vị trí khởi hành (User position) ──
    widget.animatedMove(userLatLng, 17.5); // Cinematic zoom in

    // Start tracking user position to update orientation
    _positionStream?.cancel();
    _positionStream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 2)
    ).listen((Position pos) {
      if (mounted && _isNavigating && _selectedCourt != null) {
        _animateUserPosition(
          pos,
          nextPos: LatLng(pos.latitude, pos.longitude),
        );
        _updateOrientation(pos, LatLng(_selectedCourt!.latitude, _selectedCourt!.longitude));
      }
    });

    // Initial rotation adjustment
    _updateOrientation(widget.currentPosition!, LatLng(_selectedCourt!.latitude, _selectedCourt!.longitude));
  }

  void _stopNavigation() {
    _positionStream?.cancel();
    setState(() => _isNavigating = false);
    _animateMapOrientation(0); // Reset bearing
  }

  void _updateOrientation(Position current, LatLng dest) {
    double bearing = Geolocator.bearingBetween(
      current.latitude, current.longitude,
      dest.latitude, dest.longitude
    );
    _animateMapOrientation(bearing);
  }

  void _handleRotationAnimation() {
    final bearingTween = _bearingTween;
    if (bearingTween == null) return;
    widget.mapCtrl.rotate(bearingTween.evaluate(_rotationAnimation));
  }

  void _handleUserPositionAnimation() {
    final animation = _userPositionAnimation;
    if (animation == null || !mounted) return;
    setState(() => _animatedUserPosition = animation.value);
  }

  void _animateUserPosition(Position position, {required LatLng nextPos}) {
    _rememberGpsSample(nextPos);
    _userHeading = _resolveUserHeading(position);
    final begin = _animatedUserPosition ?? nextPos;
    _userPositionAnimation = SmoothLatLngTween(
      begin: begin,
      end: nextPos,
    ).animate(
      CurvedAnimation(
        parent: _userPositionController,
        curve: Curves.easeOutCubic,
      ),
    );
    _userPositionController
      ..stop()
      ..reset()
      ..forward();
  }

  double _resolveUserHeading(Position position) {
    final heading = position.heading;
    final speed = position.speed;
    if (heading.isFinite && heading >= 0 && speed.isFinite && speed > 0.5) {
      return heading;
    }

    final fallbackHeading = _gpsVectorHeading();
    if (fallbackHeading != null) {
      return fallbackHeading;
    }
    return _userHeading;
  }

  void _rememberGpsSample(LatLng point) {
    final latest = _latestGpsSample;
    if (latest == null) {
      _latestGpsSample = point;
      return;
    }

    final movedMeters = Geolocator.distanceBetween(
      latest.latitude,
      latest.longitude,
      point.latitude,
      point.longitude,
    );
    if (movedMeters < 1) return;

    _previousGpsSample = latest;
    _latestGpsSample = point;
  }

  double? _gpsVectorHeading() {
    final from = _previousGpsSample;
    final to = _latestGpsSample;
    if (from == null || to == null) return null;

    final movedMeters = Geolocator.distanceBetween(
      from.latitude,
      from.longitude,
      to.latitude,
      to.longitude,
    );
    if (movedMeters < 2) return null;

    final bearing = Geolocator.bearingBetween(
      from.latitude,
      from.longitude,
      to.latitude,
      to.longitude,
    );
    return bearing.isFinite ? (bearing + 360) % 360 : null;
  }

  double _computeRouteLabelAngle(LatLng location) {
    if (_routePoints.length < 2) return 0.0;

    var nearestIndex = 0;
    var nearestDistance = double.infinity;
    for (int i = 0; i < _routePoints.length; i++) {
      final point = _routePoints[i];
      final distance = math.pow(point.latitude - location.latitude, 2) +
          math.pow(point.longitude - location.longitude, 2);
      if (distance < nearestDistance) {
        nearestDistance = distance.toDouble();
        nearestIndex = i;
      }
    }

    final prevIndex = nearestIndex > 0 ? nearestIndex - 1 : nearestIndex;
    final nextIndex =
        nearestIndex < _routePoints.length - 1 ? nearestIndex + 1 : nearestIndex;
    final from = _routePoints[prevIndex];
    final to = _routePoints[nextIndex == prevIndex ? nearestIndex : nextIndex];

    double angle = math.atan2(
      -(to.latitude - from.latitude),
      to.longitude - from.longitude,
    );

    final overallAngle = math.atan2(
      -(_routePoints.last.latitude - _routePoints.first.latitude),
      _routePoints.last.longitude - _routePoints.first.longitude,
    );

    if (math.cos(angle - overallAngle) < 0) {
      angle += math.pi;
    }

    while (angle > math.pi) {
      angle -= math.pi * 2;
    }
    while (angle < -math.pi) {
      angle += math.pi * 2;
    }
    return angle;
  }

  void _animateMapOrientation(double targetBearing) {
    final startCamera = widget.mapCtrl.camera;
    final startBearing = startCamera.rotation;

    // Normalize bearing difference to avoid spinning
    double bDiff = targetBearing - startBearing;
    while (bDiff > 180) bDiff -= 360;
    while (bDiff < -180) bDiff += 360;
    final endBearing = startBearing + bDiff;

    _bearingTween = Tween<double>(begin: startBearing, end: endBearing);
    _rotationController
      ..stop()
      ..reset()
      ..forward();
  }

  Future<void> _showCourtDetailsSheet(Court court) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      builder: (sheetContext) => _PlayerCourtBottomSheet(
        court: court,
        userPosition: widget.currentPosition,
        onRouteRequested: () {
          if (!mounted) return;
          setState(() => _selectedCourt = court);
          widget.animatedMove(LatLng(court.latitude, court.longitude), 15.0);
          if (widget.currentPosition != null) {
            _fetchRoute(
              LatLng(
                widget.currentPosition!.latitude,
                widget.currentPosition!.longitude,
              ),
              LatLng(court.latitude, court.longitude),
            );
          }
        },
      ),
    );
  }

  // ── Cluster helpers ───────────────────────────────────────────
  static const double _clusterZoomThreshold = 13.0;

  /// Groups courts by clusterId. Only clusters with ≥ 2 courts are returned.
  Map<String, List<Court>> _computeClusters(List<Court> courts) {
    final Map<String, List<Court>> groups = {};
    for (final court in courts) {
      final id = court.clusterId;
      if (id == null || id.isEmpty) continue;
      groups.putIfAbsent(id, () => []).add(court);
    }
    groups.removeWhere((_, list) => list.length < 2);
    return groups;
  }

  /// Returns the set of court IDs that belong to a multi-court cluster.
  Set<String> _clusteredCourtIds(Map<String, List<Court>> clusters) {
    final ids = <String>{};
    for (final list in clusters.values) {
      for (final c in list) ids.add(c.id);
    }
    return ids;
  }

  /// Average lat/lng of a list of courts.
  LatLng _centroid(List<Court> courts) {
    final lat = courts.map((c) => c.latitude).reduce((a, b) => a + b) / courts.length;
    final lng = courts.map((c) => c.longitude).reduce((a, b) => a + b) / courts.length;
    return LatLng(lat, lng);
  }

  /// Tap a cluster: zoom to fit bounds AND push ClusterDetailScreen.
  void _handleClusterTap(List<Court> courts) {
    // Clear any selected court — it may be hidden behind a cluster marker
    if (_selectedCourt != null) {
      setState(() {
        _selectedCourt = null;
        _routePoints = [];
        _isNavigating = false;
      });
    }
    if (courts.isEmpty) return;

    // Zoom/fit the map to the cluster
    if (courts.length == 1) {
      widget.animatedMove(LatLng(courts.first.latitude, courts.first.longitude), 15.0);
    } else {
      final points = courts.map((c) => LatLng(c.latitude, c.longitude)).toList();
      try {
        widget.mapCtrl.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(points),
            padding: const EdgeInsets.all(80),
          ),
        );
      } catch (_) {
        widget.animatedMove(_centroid(courts), 14.5);
      }
    }

    // Push ClusterDetailScreen
    final clusterName = courts.first.clusterName ?? '';
    final clusterId = courts.first.clusterId ?? '';
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ClusterDetailScreen(
          clusterId: clusterId,
          clusterName: clusterName,
          courts: courts,
        ),
      ),
    );
  }

  /// Build the full list of court/cluster markers for the current zoom level.
  List<Marker> _buildCourtMarkers(List<Court> courts) {
    final markers = <Marker>[];
    final showClusters = _currentZoom < _clusterZoomThreshold;

    if (showClusters) {
      final clusters = _computeClusters(courts);
      final clusteredIds = _clusteredCourtIds(clusters);

      // Cluster markers
      for (final entry in clusters.entries) {
        final clusterCourts = entry.value;
        final center = _centroid(clusterCourts);
        final clusterName = clusterCourts.first.clusterName ?? '';
        markers.add(Marker(
          point: center,
          width: 80,
          height: 80,
          child: _PlayerClusterMarker(
            count: clusterCourts.length,
            clusterName: clusterName,
            onTap: () => _handleClusterTap(clusterCourts),
          ),
        ));
      }

      // Standalone court markers (not in any multi-court cluster)
      for (final court in courts) {
        if (clusteredIds.contains(court.id)) continue;
        markers.add(_buildSingleCourtMarker(court));
      }
    } else {
      // High zoom: show all individual court markers
      for (final court in courts) {
        markers.add(_buildSingleCourtMarker(court));
      }
    }

    return markers;
  }

  Marker _buildSingleCourtMarker(Court court) {
    final latLng = LatLng(court.latitude, court.longitude);
    return Marker(
      point: latLng,
      width: 60,
      height: 60,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => _selectedCourt = court);
          widget.mapCtrl.move(latLng, 18.0);
          _showCourtDetailsSheet(court);
        },
        child: SizedBox(
          width: 60,
          height: 60,
          child: AnimatedBuilder(
            animation: _radarController,
            builder: (context, _) {
              bool scanned = false;
              if (_animatedUserPosition != null) {
                try {
                  final userPt = _animatedUserPosition!;
                  final radarRadiusPx = _radarController.value * 300;
                  final markerPx = widget.mapCtrl.camera.getOffsetFromOrigin(latLng);
                  final userPx = widget.mapCtrl.camera.getOffsetFromOrigin(userPt);
                  scanned = ((markerPx - userPx).distance - radarRadiusPx).abs() < 25;
                } catch (_) {}
              }
              return Center(
                child: RippleMarker(
                  count: court.units.length,
                  isScanned: scanned,
                  isSelected: _selectedCourt?.id == court.id,
                  onTap: null,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _fetchRoute(LatLng start, LatLng end) async {
    setState(() { _fetchingRoute = true; _routePoints = [start, end]; });
    try {
      final url = 'https://router.project-osrm.org/route/v1/driving/${start.longitude},${start.latitude};${end.longitude},${end.latitude}?overview=full&geometries=geojson&steps=true';
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['routes'] != null && data['routes'].isNotEmpty) {
          final route = data['routes'][0];
          final geometry = route['geometry']['coordinates'] as List;
          final distance = route['distance'] as num;
          final duration = route['duration'] as num;
          String instruction = 'FOLLOW_TACTICAL_PATH';
          if (route['legs'] != null && route['legs'].isNotEmpty) {
            final leg = route['legs'][0];
            if (leg['steps'] != null && leg['steps'].isNotEmpty) {
              instruction = leg['steps'][0]['maneuver']['instruction'] ?? 'FOLLOW_PATH';
            }
          }
          setState(() {
            _routePoints = geometry.map((pt) => LatLng(pt[1], pt[0])).toList();
            _navDistance = distance < 1000 ? '${distance.round()} M' : '${(distance / 1000).toStringAsFixed(1)} KM';
            _navDuration = duration < 60 ? '${duration.round()} SEC' : '${(duration / 60).round()} MIN';
            _navInstruction = instruction.toUpperCase();
            
            // ── Dynamic Route-Label Injection ──────────────────
            _routeLabels = [];
            try {
              if (route['legs'] != null && route['legs'].isNotEmpty) {
                final steps = route['legs'][0]['steps'] as List;
                LatLng? lastLoc;
                String? lastName;
                
                for (int i = 0; i < steps.length; i++) {
                  final s = steps[i];
                  final name = s['name'] as String;
                  final loc = s['maneuver']['location'] as List;
                  final currentLatLng = LatLng(loc[1], loc[0]);
                  
                  if (name.isNotEmpty && name != lastName) {
                    double dist = lastLoc == null ? 999 : Geolocator.distanceBetween(
                      lastLoc.latitude, lastLoc.longitude, 
                      currentLatLng.latitude, currentLatLng.longitude
                    );
                    
                    if (dist >= 200) {
                      double angle = _computeRouteLabelAngle(currentLatLng);
                      if (angle.isNaN || angle.isInfinite) angle = 0.0;
                      
                      _routeLabels.add(_RouteLabel(name: name, location: currentLatLng, bearing: angle));
                      lastLoc = currentLatLng;
                      lastName = name;
                    }
                  }
                }
              }
            } catch (e) {
              debugPrint('Error processing route labels: $e');
            }
          });
        }
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _fetchingRoute = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    return Consumer<CourtProvider>(
      builder: (context, provider, _) => Stack(
        children: [
          RepaintBoundary(
            child: FlutterMap(
                mapController: widget.mapCtrl,
                options: MapOptions(
                  initialCenter: const LatLng(21.0285, 105.8542),
                  initialZoom: _currentZoom,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.doubleTapZoom,
                  ),
                  onPositionChanged: (camera, hasGesture) {
                    final newZoom = camera.zoom;
                    if ((newZoom - _currentZoom).abs() > 0.1) {
                      // Selection safety: if zooming out past cluster threshold,
                      // clear selected court if it would be hidden in a cluster
                      if (newZoom < _clusterZoomThreshold &&
                          _currentZoom >= _clusterZoomThreshold &&
                          _selectedCourt != null) {
                        final clusters = _computeClusters(provider.filteredCourts);
                        final clusteredIds = _clusteredCourtIds(clusters);
                        if (clusteredIds.contains(_selectedCourt!.id)) {
                          setState(() {
                            _selectedCourt = null;
                            _routePoints = [];
                            _isNavigating = false;
                          });
                          return;
                        }
                      }
                      setState(() => _currentZoom = newZoom);
                    }
                    if (camera.rotation != _currentRotation) {
                      setState(() => _currentRotation = camera.rotation);
                    }
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_nolabels/{z}/{x}/{y}{r}.png',
                    subdomains: const ['a', 'b', 'c', 'd'],
                    retinaMode: true,
                  ),
                RadarScanLayer(
                  userPosition: _animatedUserPosition ??
                      (widget.currentPosition != null
                          ? LatLng(
                              widget.currentPosition!.latitude,
                              widget.currentPosition!.longitude,
                            )
                          : const LatLng(21.0285, 105.8542)),
                  animationValue: _radarController.value,
                  route: _routePoints,
                ),
              if (_routePoints.isNotEmpty) 
                GlowPolylineLayer(points: _routePoints),

              TileLayer(
                urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_only_labels/{z}/{x}/{y}{r}.png',
                subdomains: const ['a', 'b', 'c', 'd'],
                retinaMode: true,
                tileBuilder: (context, tileWidget, tile) => ColorFiltered(
                  colorFilter: ColorFilter.mode(const Color(0xFF808080).withValues(alpha: _routePoints.isNotEmpty ? 0.35 : 1.0), BlendMode.srcIn),
                  child: tileWidget,
                ),
              ),
              if (_routePoints.isNotEmpty && _routeLabels.isNotEmpty)
                MarkerLayer(
                  markers: _routeLabels.map((lbl) {
                    double angle = lbl.bearing.isNaN || lbl.bearing.isInfinite ? 0.0 : lbl.bearing;
                    return Marker(
                      point: lbl.location,
                      width: 250, height: 40,
                      child: Transform.rotate(
                        angle: angle,
                        child: Text(_safeMapText(lbl.name, fallback: 'SÂN').toUpperCase(), 
                          style: TextStyle(
                            color: const Color(0xFFC5A059),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            fontFamily: 'monospace',
                            shadows: [Shadow(color: Colors.black, offset: const Offset(1, 1), blurRadius: 4)]
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              MarkerLayer(
                markers: [
                  if (_animatedUserPosition != null)
                    Marker(
                      point: _animatedUserPosition!,
                      width: 72,
                      height: 72,
                      child: AnimatedBuilder(
                        animation: _radarController,
                        builder: (context, _) => LiveUserMarker(
                          pulseValue: _radarController.value,
                          headingDegrees: _userHeading,
                          size: 72,
                        ),
                      ),
                    ),
                  // Zoom-aware court / cluster markers
                  ..._buildCourtMarkers(provider.filteredCourts),
                ],
              ),
              ],
            ),
          ),
          
          // HUD Overlays (Absolute Positioning)
          if (_selectedCourt != null && _routePoints.isNotEmpty)
            _TacticalNavPanel(
              distance: _navDistance, duration: _navDuration, instruction: _navInstruction,
              destinationName: _selectedCourt!.name, isFetching: _fetchingRoute,
              isNavigating: _isNavigating,
              onClose: () {
                if (mounted) setState(() { 
                  _selectedCourt = null; 
                  _routePoints = []; 
                  _isNavigating = false;
                  _positionStream?.cancel();
                  _animateMapOrientation(0); // Reset cinematic view
                });
              },
              onStartNavigation: _startNavigation,
            ),
          
          if (_currentZoom >= 14.5)
            Positioned(top: 100, right: 16, child: _ZoomPill(zoom: _currentZoom)),
          
          Positioned(
            bottom: 110, right: 16,
            child: Column(children: [
              _MapHudFab(icon: Icons.my_location, onPressed: widget.onLocate, isLoading: widget.locating),
              const SizedBox(height: 8),
              _MapHudFab(icon: Icons.zoom_out_map, onPressed: () {
                if (provider.filteredCourts.isNotEmpty) {
                  final pts = provider.filteredCourts.map((c) => LatLng(c.latitude, c.longitude)).toList();
                  widget.mapCtrl.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints(pts), padding: const EdgeInsets.all(70)));
                }
              }),
              const SizedBox(height: 8),
              _MapHudFab(
                icon: Icons.explore_rounded, 
                onPressed: _stopNavigation, 
                color: _currentRotation != 0 ? ModernTheme.neonCyan : ModernTheme.neonCyan.withValues(alpha: 0.4)
              ),
            ]),
          ),
          
          Positioned(bottom: 32, left: 16, child: _TargetStatusPill(count: provider.filteredCourts.length)),
          
          // ── Cinematic VFX Overlay (Optimized with RepaintBoundary) ──
          IgnorePointer(
            child: RepaintBoundary(
              child: CinematicVfxOverlay(
                showParticles: true,
                showScanlines: _routePoints.isNotEmpty,
              ),
            ),
          ),

          // ── Court Image Popup Overlay ─────────────────────
        ],
      ),
    );
  }
}

class _RouteLabel {
  final String name;
  final LatLng location;
  final double bearing;
  _RouteLabel({required this.name, required this.location, required this.bearing});
}

class _ZoomPill extends StatelessWidget {
  final double zoom;
  const _ZoomPill({required this.zoom});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: ModernTheme.neonCyan.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.3))),
    child: Text('ZOOM: ${zoom.toStringAsFixed(1)}x', style: const TextStyle(color: ModernTheme.neonCyan, fontSize: 9, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
  );
}

class _TargetStatusPill extends StatelessWidget {
  final int count;
  const _TargetStatusPill({required this.count});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: ModernTheme.glassStyle(opacity: 0.5),
        child: Row(children: [
          const Icon(Icons.radar_rounded, color: ModernTheme.neonCyan, size: 14),
          const SizedBox(width: 8),
          Text('TARGETS ACQUIRED: $count', style: const TextStyle(color: ModernTheme.neonCyan, fontSize: 10, fontWeight: FontWeight.w900, fontFamily: 'monospace')),
        ]),
      ),
    ),
  );
}

class _MapHudFab extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final bool isLoading;
  final Color? color;
  const _MapHudFab({required this.icon, this.onPressed, this.isLoading = false, this.color});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: Container(
        width: 44, height: 44,
        decoration: ModernTheme.glassStyle(opacity: 0.4),
        child: IconButton(
          icon: isLoading 
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: ModernTheme.neonCyan)) 
              : Icon(icon, color: color ?? ModernTheme.neonCyan, size: 22),
          onPressed: onPressed,
        ),
      ),
    ),
  );
}

class _TacticalNavPanel extends StatelessWidget {
  final String distance, duration, instruction, destinationName;
  final bool isFetching, isNavigating;
  final VoidCallback onClose;
  final VoidCallback onStartNavigation;

  const _TacticalNavPanel({
    required this.distance, 
    required this.duration, 
    required this.instruction, 
    required this.destinationName, 
    required this.isFetching, 
    required this.isNavigating,
    required this.onClose,
    required this.onStartNavigation
  });
  @override
  Widget build(BuildContext context) => Positioned(
    top: MediaQuery.of(context).padding.top + 80, left: 16, right: 16,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: ModernTheme.glassStyle(opacity: 0.7).copyWith(
            border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.3)),
            boxShadow: isNavigating ? [
              BoxShadow(color: Colors.redAccent.withValues(alpha: 0.2), blurRadius: 20, spreadRadius: 2)
            ] : null,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Container(padding: const EdgeInsets.all(8), decoration: const BoxDecoration(color: Colors.black26, shape: BoxShape.circle), child: const Icon(Icons.navigation_rounded, color: ModernTheme.neonCyan, size: 20)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('TO: ${destinationName.toUpperCase()}', style: const TextStyle(color: ModernTheme.neonCyan, fontSize: 9, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                Text(isFetching ? 'CALCULATING...' : instruction, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900, fontFamily: 'monospace')),
              ])),
              IconButton(
                icon: Icon(
                  Icons.close_rounded, 
                  color: isNavigating ? Colors.white : Colors.white54,
                  size: isNavigating ? 26 : 20,
                ), 
                onPressed: onClose,
                style: isNavigating ? IconButton.styleFrom(
                  backgroundColor: Colors.redAccent.withValues(alpha: 0.8),
                  padding: const EdgeInsets.all(8),
                ) : null,
              ),
            ]),
            if (!isFetching) ...[
              const Divider(color: Colors.white10, height: 20),
              Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                _NavStat(label: 'DIST', value: distance),
                _NavStat(label: 'TIME', value: duration),
              ]),
              const SizedBox(height: 16),
              if (!isNavigating)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: onStartNavigation,
                    icon: const Icon(Icons.navigation_rounded, size: 18),
                    label: const Text('BẮT ĐẦU CHỈ ĐƯỜNG', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ModernTheme.neonCyan,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: ModernTheme.neonCyan.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.3)),
                  ),
                  child: const Center(
                    child: Text('LIVE TRACKING ACTIVE', style: TextStyle(color: ModernTheme.neonCyan, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 2)),
                  ),
                ),
            ],
          ]),
        ),
      ),
    ),
  );
}

class _NavStat extends StatelessWidget {
  final String label, value;
  const _NavStat({required this.label, required this.value});
  @override
  Widget build(BuildContext context) => Column(children: [
    Text(label, style: TextStyle(color: ModernTheme.neonCyan.withValues(alpha: 0.5), fontSize: 8, fontFamily: 'monospace')),
    Text(value, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
  ]);
}

class _PlayerCourtBottomSheet extends StatefulWidget {
  final Court court;
  final Position? userPosition;
  final VoidCallback? onRouteRequested;
  const _PlayerCourtBottomSheet({required this.court, this.userPosition, this.onRouteRequested});
  @override
  State<_PlayerCourtBottomSheet> createState() => _PlayerCourtBottomSheetState();
}

class _PlayerCourtBottomSheetState extends State<_PlayerCourtBottomSheet> {
  bool _loading = true;
  List<dynamic> _services = [];
  @override
  void initState() { super.initState(); _loadData(); }
  Future<void> _loadData() async {
    try {
      final courtProvider = context.read<CourtProvider>();
      final svs = await courtProvider.loadCourtServices(widget.court.id);
      if (mounted) setState(() { _services = svs; _loading = false; });
    } catch (_) { if (mounted) setState(() => _loading = false); }
  }
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 15, sigmaY: 15),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.85),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.2)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 15, 20, 35),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 20),
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: widget.court.imageUrl != null 
                  ? Image.network(widget.court.imageUrl!, width: 70, height: 70, fit: BoxFit.cover) 
                  : Container(width: 70, height: 70, color: Colors.white10, child: const Icon(Icons.sports_tennis, color: ModernTheme.neonCyan)),
              ),
              const SizedBox(width: 15),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_safeMapText(widget.court.name, fallback: 'SÂN PICKLEBALL').toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                const SizedBox(height: 4),
                Row(children: [
                  const Icon(Icons.star_rounded, color: Color(0xFFC5A059), size: 16),
                  const SizedBox(width: 4),
                  Text('${widget.court.rating} (${widget.court.reviewCount} REVIEWS)', style: const TextStyle(color: Color(0xFFC5A059), fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                ]),
                const SizedBox(height: 4),
                Text(_safeMapText(widget.court.address, fallback: 'Chưa cập nhật'), style: TextStyle(color: Colors.white70, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 10),
                CourtMetadataWrap(
                  court: widget.court,
                  dark: true,
                  compact: true,
                ),
              ])),
            ]),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 20),
                child: Center(child: CircularProgressIndicator(color: ModernTheme.neonCyan, strokeWidth: 2)),
              )
            else if (_services.isNotEmpty) ...[
              const SizedBox(height: 20),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _services.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => _ServiceIcon(name: _services[i].name),
                ),
              ),
            ],
            const SizedBox(height: 25),
            Row(children: [
              Expanded(child: ElevatedButton(
                onPressed: () { 
                  Navigator.pop(context); 
                  Navigator.push(context, MaterialPageRoute(builder: (_) => CourtBookingScreen(court: widget.court)));
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ModernTheme.neonCyan, 
                  foregroundColor: Colors.black, 
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), 
                  padding: const EdgeInsets.symmetric(vertical: 16)
                ),
                child: const Text('ĐẶT SÂN NGAY', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.2)),
              )),
              const SizedBox(width: 12),
              Expanded(child: OutlinedButton(
                onPressed: () { 
                  Navigator.pop(context); 
                  widget.onRouteRequested?.call(); 
                },
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: ModernTheme.neonCyan),
                  foregroundColor: ModernTheme.neonCyan,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), 
                  padding: const EdgeInsets.symmetric(vertical: 16)
                ),
                child: const Text('CHỈ ĐƯỜNG', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2)),
              )),
            ]),
          ],
        ),
      ),
    ),
  );
}

class _ServiceIcon extends StatelessWidget {
  final String name;
  const _ServiceIcon({required this.name});
  @override
  Widget build(BuildContext context) {
    IconData iconData = Icons.star;
    final lower = name.toLowerCase();
    if (lower.contains('wifi')) iconData = Icons.wifi;
    if (lower.contains('xe') || lower.contains('parking')) iconData = Icons.local_parking;
    if (lower.contains('nước')) iconData = Icons.local_cafe;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: ModernTheme.ivory, borderRadius: BorderRadius.circular(8)),
      child: Icon(iconData, size: 16, color: ModernTheme.mossGreen),
    );
  }
}

// ════════════════════════════════════════════════════════════════
// Court Image Popup Overlay — Full-Screen Glassmorphic Panel
// ════════════════════════════════════════════════════════════════
class _CourtImagePopupOverlay extends StatelessWidget {
  final Court court;
  final VoidCallback onClose;
  final VoidCallback onNavigate;

  const _CourtImagePopupOverlay({
    required this.court,
    required this.onClose,
    required this.onNavigate,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = court.imageUrl != null && court.imageUrl!.isNotEmpty;
    // Generate a small gallery of the same image for demo (up to 3 cards)
    final images = hasImage ? [court.imageUrl!, court.imageUrl!, court.imageUrl!] : <String>[];

    return GestureDetector(
      onTap: onClose, // dismiss on background tap
      child: Container(
        color: Colors.black.withValues(alpha: 0.70),
        child: Center(
          child: GestureDetector(
            onTap: () {}, // absorb inner taps to prevent dismiss
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  width: MediaQuery.of(context).size.width * 0.88,
                  constraints: const BoxConstraints(maxWidth: 420),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.35), width: 1.5),
                    boxShadow: [BoxShadow(color: ModernTheme.neonCyan.withValues(alpha: 0.12), blurRadius: 40, spreadRadius: 2)],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ── Image Carousel ──
                      if (images.isNotEmpty)
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(23)),
                          child: SizedBox(
                            height: 180,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              itemCount: images.length,
                              itemBuilder: (_, i) => Stack(
                                children: [
                                  Image.network(
                                    images[i],
                                    width: MediaQuery.of(context).size.width * 0.88,
                                    height: 180,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      width: 300, height: 180,
                                      color: Colors.white.withValues(alpha: 0.05),
                                      child: const Icon(Icons.sports_tennis, color: ModernTheme.neonCyan, size: 48),
                                    ),
                                  ),
                                  // Gradient overlay on each image
                                  Positioned.fill(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.55)],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(23)),
                          child: Container(
                            height: 120,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [ModernTheme.neonCyan.withValues(alpha: 0.15), Colors.transparent],
                              ),
                            ),
                            child: const Icon(Icons.sports_tennis, size: 48, color: ModernTheme.neonCyan),
                          ),
                        ),

                      // ── Info Panel ──
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header row: name + close button
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    _safeMapText(court.name, fallback: 'SÂN PICKLEBALL').toUpperCase(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      fontFamily: 'monospace',
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: onClose,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.08),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.close, color: Colors.white54, size: 16),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            // Rating
                            Row(children: [
                              const Icon(Icons.star_rounded, color: Color(0xFFC5A059), size: 14),
                              const SizedBox(width: 4),
                              Text(
                                '${court.rating.toStringAsFixed(1)}  •  ${court.reviewCount} REVIEWS',
                                style: const TextStyle(color: Color(0xFFC5A059), fontSize: 10, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                              ),
                            ]),
                            const SizedBox(height: 6),
                            // Address
                            Row(children: [
                              Icon(Icons.location_on_outlined, color: ModernTheme.neonCyan.withValues(alpha: 0.7), size: 13),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  _safeMapText(court.address, fallback: 'Chưa cập nhật'),
                                  style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ]),
                            const SizedBox(height: 8),
                            // Stats row
                            Row(children: [
                              _PopupStat(label: 'LANES', value: '${court.units.length}'),
                              const SizedBox(width: 20),
                              if (court.pricePerHour != null)
                                _PopupStat(label: 'PRICE/H', value: '${(court.pricePerHour! / 1000).round()}K ₫'),
                              const SizedBox(width: 20),
                              if (court.openTime != null)
                                _PopupStat(label: 'ĐANG MỞ', value: court.openTime!),
                            ]),
                            const SizedBox(height: 12),
                            CourtMetadataWrap(
                              court: court,
                              dark: true,
                              compact: true,
                            ),
                            const SizedBox(height: 16),
                            // CTA — Navigate button
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: onNavigate,
                                icon: const Icon(Icons.navigation_rounded, size: 18),
                                label: const Text(
                                  'BẮT ĐẦU CHỈ ĐƯỜNG',
                                  style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5, fontSize: 13),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: ModernTheme.neonCyan,
                                  foregroundColor: Colors.black,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  elevation: 0,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PopupStat extends StatelessWidget {
  final String label, value;
  const _PopupStat({required this.label, required this.value});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(color: ModernTheme.neonCyan.withValues(alpha: 0.5), fontSize: 8, fontFamily: 'monospace')),
      Text(value, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
    ],
  );
}

// ── Player cluster marker ─────────────────────────────────────────────────────
class _PlayerClusterMarker extends StatelessWidget {
  final int count;
  final String clusterName;
  final VoidCallback onTap;

  const _PlayerClusterMarker({
    required this.count,
    required this.clusterName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Outer glow ring
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.accent.withValues(alpha: 0.15),
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.6),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.4),
                  blurRadius: 14,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$count',
                    style: TextStyle(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      fontFamily: 'monospace',
                      height: 1.0,
                    ),
                  ),
                  Text(
                    'cơ sở',
                    style: AppTextStyles.meta.copyWith(
                      color: AppColors.accent.withValues(alpha: 0.75),
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Cluster name label
          if (clusterName.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 3),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              constraints: const BoxConstraints(maxWidth: 90),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: AppRadius.pillBR,
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                clusterName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTextStyles.meta.copyWith(
                  color: AppColors.accent,
                  fontSize: 9,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
