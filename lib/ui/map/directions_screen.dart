import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' hide Path;
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/modern_theme.dart';
import '../../data/models/court_model.dart';
import '../widgets/live_user_marker.dart';

class DirectionsScreen extends StatefulWidget {
  final Court court;
  const DirectionsScreen({super.key, required this.court});

  @override
  State<DirectionsScreen> createState() => _DirectionsScreenState();
}

class _DirectionsScreenState extends State<DirectionsScreen>
    with TickerProviderStateMixin {
  final _mapCtrl = MapController();
  final FlutterTts _tts = FlutterTts();

  List<LatLng> _routePoints = [];
  LatLng? _myPos;
  LatLng? _animatedMyPos;
  bool _loading = true;
  String? _error;
  String _distance = '';
  String _duration = '';
  double _movementHeading = 0;
  bool _isNavigating = false;
  bool _showArrivalComplete = false;
  double _heading = 0; // hướng la bàn (độ)
  bool _povMode = false; // chế độ POV — bản đồ xoay theo hướng nhìn
  bool _isLocating = false; // Tracking re-centering status

  late final AnimationController _pulseController;
  late final AnimationController _positionController;
  late final AnimationController _cameraController;
  Animation<LatLng>? _positionAnimation;
  Tween<double>? _cameraLatTween;
  Tween<double>? _cameraLngTween;
  Tween<double>? _cameraZoomTween;
  Tween<double>? _cameraRotationTween;
  final Set<int> _announcedDistances = <int>{};
  bool _arrivalAnnounced = false;
  LatLng? _previousGpsSample;
  LatLng? _latestGpsSample;
  DateTime? _cameraStartLockUntil;
  StreamSubscription<Position>? _posStream;
  StreamSubscription<CompassEvent>? _compassSub;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _positionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _positionController.addListener(_handlePositionAnimation);
    _cameraController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _cameraController.addListener(_handleCameraAnimation);
    _configureTts();
    _initLocation();
  }

  @override
  void dispose() {
    _cancelLiveSensors();
    _positionController.removeListener(_handlePositionAnimation);
    _cameraController.removeListener(_handleCameraAnimation);
    _pulseController.dispose();
    _positionController.dispose();
    _cameraController.dispose();
    _tts.stop();
    super.dispose();
  }

  Future<void> _initLocation() async {
    setState(() { _loading = true; _error = null; });
    _announcedDistances.clear();
    _arrivalAnnounced = false;
    _isNavigating = false;
    _showArrivalComplete = false;
    _cancelLiveSensors();

    // Xin quyền vị trí
    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      if (mounted) {
        setState(() {
        _error = 'Cần quyền truy cập vị trí để dẫn đường';
        _loading = false;
      });
      }
      return;
    }

    // Đảm bảo _myPos không null — lấy ngay lập tức trước mọi thứ
    if (_myPos == null) {
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      _myPos = LatLng(pos.latitude, pos.longitude);
      _animatedMyPos = _myPos;
      _rememberGpsSample(_myPos!);
      _updateMovementHeading(pos);
    }

    // Vẽ fallback đường thẳng NGAY LẬP TỨC để user thấy phản hồi
    final dest = LatLng(widget.court.latitude, widget.court.longitude);
    if (mounted) {
      setState(() {
        _routePoints = [_myPos!, dest];
        _distance = '~${_haversine(_myPos!.latitude, _myPos!.longitude, dest.latitude, dest.longitude).toStringAsFixed(1)} km';
        _loading = false; // Hiện bản đồ ngay, không chờ OSRM
      });
      _handleVoiceGuidance(_myPos!);
      _fitBounds();
    }

    // Sau đó fetch route chi tiết từ OSRM bất đồng bộ (không await)
    _fetchRoute(_myPos!);

    // Stream vị trí realtime
    _posStream?.cancel();
    _posStream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    ).listen((p) {
      if (!mounted) return;
      final nextPos = LatLng(p.latitude, p.longitude);
      _updateMovementHeading(p);
      final previousPos = _myPos;
      final movedMeters = previousPos == null
          ? double.infinity
          : Geolocator.distanceBetween(
              previousPos.latitude,
              previousPos.longitude,
              nextPos.latitude,
              nextPos.longitude,
            );
      if (movedMeters <= 2) {
        return;
      }

      setState(() => _myPos = nextPos);
      _animateUserMarker(nextPos);
      _handleVoiceGuidance(nextPos);
      if (_povMode && !_isCameraStartLocked) {
        final followZoom = _isNavigating && _mapCtrl.camera.zoom < 18.0
            ? 18.0
            : _mapCtrl.camera.zoom;
        _animateCameraTo(
          nextPos,
          zoom: followZoom,
          rotation: -_displayHeading,
        );
      }
    });

    // Khởi động la bàn
    _startCompass();
  }

  void _startCompass() {
    _compassSub?.cancel();
    _compassSub = null;
    // flutter_compass trả về null stream trên Web/thiết bị không có sensor
    final stream = FlutterCompass.events;
    if (stream == null) {
      debugPrint('[Compass] Sensor không khả dụng trên thiết bị này');
      return;
    }
    _compassSub = stream.listen((event) {
      final heading = event.heading;
      if (heading == null || !mounted) return;
      setState(() => _heading = heading);
      // POV stays strictly 2D to keep marker hit testing aligned.
      if (_povMode && !_isCameraStartLocked) {
        final followZoom = _isNavigating && _mapCtrl.camera.zoom < 18.0
            ? 18.0
            : _mapCtrl.camera.zoom;
        _animateCameraTo(
          _animatedMyPos ?? _myPos ?? _mapCtrl.camera.center,
          zoom: followZoom,
          rotation: -_displayHeading,
        );
      }
    });
  }

  Future<void> _configureTts() async {
    await _tts.setLanguage('vi-VN');
    await _tts.setSpeechRate(0.48);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
    await _tts.awaitSpeakCompletion(true);
  }

  Future<void> _speak(String message) async {
    try {
      await _tts.stop();
      await _tts.speak(message);
    } catch (_) {}
  }

  void _handleVoiceGuidance(LatLng currentPos) {
    final dest = LatLng(widget.court.latitude, widget.court.longitude);
    final distanceMeters = Geolocator.distanceBetween(
      currentPos.latitude,
      currentPos.longitude,
      dest.latitude,
      dest.longitude,
    );

    if (!_arrivalAnnounced && distanceMeters < 10) {
      _arrivalAnnounced = true;
      if (mounted) {
        setState(() {
          _showArrivalComplete = true;
          _povMode = false;
          _isNavigating = false;
        });
      } else {
        _showArrivalComplete = true;
        _povMode = false;
        _isNavigating = false;
      }
      unawaited(
        _speak('Bạn đã đến nơi, chúc bạn chơi Pickleball vui vẻ'),
      );
      return;
    }

    for (final threshold in const [500, 200, 50]) {
      if (distanceMeters <= threshold &&
          !_announcedDistances.contains(threshold)) {
        _announcedDistances.add(threshold);
        unawaited(
          _speak(
            'Bạn đang cách sân ${widget.court.name} $threshold mét',
          ),
        );
        break;
      }
    }
  }

  void _cancelLiveSensors() {
    _posStream?.cancel();
    _posStream = null;
    _compassSub?.cancel();
    _compassSub = null;
  }

  bool get _isCameraStartLocked {
    final lockUntil = _cameraStartLockUntil;
    if (lockUntil == null) return false;
    return DateTime.now().isBefore(lockUntil);
  }

  Future<void> _startNavigationMode() async {
    LatLng? currentPos = _myPos;
    if (currentPos == null) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );
        currentPos = LatLng(pos.latitude, pos.longitude);
        _rememberGpsSample(currentPos);
        _updateMovementHeading(pos);
        if (mounted) {
          setState(() {
            _myPos = currentPos;
            _animatedMyPos = currentPos;
          });
        } else {
          _myPos = currentPos;
          _animatedMyPos = currentPos;
        }
      } catch (_) {
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      _isNavigating = true;
      _showArrivalComplete = false;
      _povMode = true;
    });
    final startingRotation = _mapCtrl.camera.rotation;
    _cameraStartLockUntil = DateTime.now().add(const Duration(milliseconds: 1800));
    // Khóa an toàn 2 giây để luôn mở quyền điều khiển camera
    Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _cameraStartLockUntil = null);
      }
    });

    _cameraController.stop();
    Future<void>.delayed(const Duration(milliseconds: 300), () async {
      debugPrint('DEBUG: [Navigation] Animating to user position: $currentPos');
      await _animateCameraToAndWait(
        currentPos!,
        zoom: 18.0,
        rotation: startingRotation,
        duration: const Duration(milliseconds: 1000), // Slightly slower for better "flying" feel
      );
      if (!mounted || !_isNavigating) return;
      await _animateCameraToAndWait(
        currentPos,
        zoom: 18.0,
        rotation: -_displayHeading,
        duration: const Duration(milliseconds: 380),
      );
    });
  }

  void _cancelNavigation() {
    _cancelLiveSensors();
    unawaited(_tts.stop());
    if (!mounted) return;
    setState(() {
      _isNavigating = false;
      _povMode = false;
      _showArrivalComplete = false;
      _routePoints = [];
      _distance = '';
      _duration = '';
      _error = null;
    });
    _cameraStartLockUntil = null;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _completeNavigation() {
    _cancelLiveSensors();
    unawaited(_tts.stop());
    if (!mounted) return;
    final currentPos = _animatedMyPos ?? _myPos ?? _mapCtrl.camera.center;
    setState(() {
      _isNavigating = false;
      _povMode = false;
      _showArrivalComplete = false;
      _routePoints = [];
      _distance = '';
      _duration = '';
      _error = null;
    });
    _cameraStartLockUntil = null;
    _animateCameraTo(
      currentPos,
      zoom: _mapCtrl.camera.zoom,
      rotation: 0,
    );
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _handlePositionAnimation() {
    final animation = _positionAnimation;
    if (animation == null || !mounted) return;
    setState(() => _animatedMyPos = animation.value);
  }

  void _handleCameraAnimation() {
    final latTween = _cameraLatTween;
    final lngTween = _cameraLngTween;
    final zoomTween = _cameraZoomTween;
    final rotationTween = _cameraRotationTween;
    if (latTween == null ||
        lngTween == null ||
        zoomTween == null ||
        rotationTween == null) {
      return;
    }

    final progress = Curves.easeOutCubic.transform(_cameraController.value);
    _mapCtrl.move(
      LatLng(
        latTween.transform(progress),
        lngTween.transform(progress),
      ),
      zoomTween.transform(progress),
    );
    _mapCtrl.rotate(rotationTween.transform(progress));
  }

  void _animateUserMarker(LatLng nextPos) {
    final begin = _animatedMyPos ?? _myPos ?? nextPos;
    _positionAnimation = SmoothLatLngTween(
      begin: begin,
      end: nextPos,
    ).animate(
      CurvedAnimation(
        parent: _positionController,
        curve: Curves.easeOutCubic,
      ),
    );
    _positionController
      ..stop()
      ..reset()
      ..forward();
  }

  void _configureCameraAnimation(
    LatLng center, {
    double? zoom,
    double? rotation,
    Duration? duration,
  }) {
    final camera = _mapCtrl.camera;
    _cameraController.stop();
    _cameraController.duration = duration ?? const Duration(milliseconds: 650);
    _cameraLatTween = Tween<double>(
      begin: camera.center.latitude,
      end: center.latitude,
    );
    _cameraLngTween = Tween<double>(
      begin: camera.center.longitude,
      end: center.longitude,
    );
    _cameraZoomTween = Tween<double>(
      begin: camera.zoom,
      end: zoom ?? camera.zoom,
    );
    _cameraRotationTween = Tween<double>(
      begin: camera.rotation,
      end: rotation ?? camera.rotation,
    );
  }

  void _animateCameraTo(
    LatLng center, {
    double? zoom,
    double? rotation,
    Duration? duration,
  }) {
    _configureCameraAnimation(
      center,
      zoom: zoom,
      rotation: rotation,
      duration: duration,
    );
    _cameraController
      ..reset()
      ..forward();
  }

  Future<void> _animateCameraToAndWait(
    LatLng center, {
    double? zoom,
    double? rotation,
    Duration? duration,
  }) async {
    final startCenter = _mapCtrl.camera.center;
    final startZoom = _mapCtrl.camera.zoom;
    final startRotation = _mapCtrl.camera.rotation;
    
    debugPrint('DEBUG: [Camera] Start animation: $startCenter (z:$startZoom, r:$startRotation) -> $center (z:$zoom, r:$rotation)');

    _configureCameraAnimation(
      center,
      zoom: zoom,
      rotation: rotation,
      duration: duration,
    );
    _cameraController.reset();

    // Cơ chế Ép Camera Bay (Force Move Fallback) — Rút ngắn xuống 350ms để phản hồi nhanh
    bool animationDone = false;
    unawaited(Future.delayed(const Duration(milliseconds: 350), () {
      if (!animationDone && mounted) {
        debugPrint('DEBUG: [Camera] Fallback: Force moving to $center');
        _mapCtrl.move(center, zoom ?? _mapCtrl.camera.zoom);
        if (rotation != null) _mapCtrl.rotate(rotation);
      }
    }));

    try {
      await _cameraController.forward().orCancel;
      animationDone = true;
      debugPrint('DEBUG: [Camera] Animation completed');
    } on TickerCanceled {
      animationDone = true;
      debugPrint('DEBUG: [Camera] Animation canceled');
    }
  }

  void _updateMovementHeading(Position pos) {
    final currentPoint = LatLng(pos.latitude, pos.longitude);
    _rememberGpsSample(currentPoint);

    final heading = pos.heading;
    final speed = pos.speed;
    if (heading.isFinite && heading >= 0 && speed.isFinite && speed > 0.5) {
      _movementHeading = heading;
      return;
    }

    final fallbackHeading = _gpsVectorHeading();
    if (fallbackHeading != null) {
      _movementHeading = fallbackHeading;
    }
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

  double get _displayHeading {
    if (_movementHeading.isFinite && _movementHeading >= 0) {
      return _movementHeading;
    }
    return _heading;
  }

  void _togglePov() {
    setState(() => _povMode = !_povMode);
    if (!_povMode) {
      // Reset về hướng Bắc khi tắt POV
      _animateCameraTo(
        _animatedMyPos ?? _myPos ?? _mapCtrl.camera.center,
        zoom: _mapCtrl.camera.zoom,
        rotation: 0,
      );
    } else if (_myPos != null) {
      // Center vào vị trí user khi bật POV
      _animateCameraTo(
        _myPos!,
        zoom: 17,
        rotation: -_displayHeading,
      );
    }
  }

  Future<void> _recenterMap() async {
    setState(() => _isLocating = true);
    try {
      // 1. Prioritize immediate move if we have any position sample
      final currentPos = _animatedMyPos ?? _myPos;
      if (currentPos != null) {
        // Khi nhấn tay, bypass lock và di chuyển ngay lập tức
        _cameraStartLockUntil = null; 
        _mapCtrl.move(
          currentPos,
          _povMode ? 17 : _mapCtrl.camera.zoom,
        );
        if (_povMode) {
          _mapCtrl.rotate(-_displayHeading);
        } else {
          _mapCtrl.rotate(0);
        }
      }

      // 2. Fetch fresh high-accuracy position and sync
      final p = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 4),
      ).timeout(const Duration(seconds: 5));
      
      if (!mounted) return;
      final nextPos = LatLng(p.latitude, p.longitude);
      setState(() {
        _myPos = nextPos;
        _cameraStartLockUntil = null; // Always unlock on manual tap
      });
      _mapCtrl.move(nextPos, _povMode ? 17.5 : _mapCtrl.camera.zoom);
    } catch (e) {
      debugPrint('[Directions] Recenter error: $e');
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  Future<void> _fetchRoute(LatLng origin) async {
    final destLat = widget.court.latitude;
    final destLng = widget.court.longitude;

    try {
      final url = 'https://router.project-osrm.org/route/v1/driving/'
          '${origin.longitude},${origin.latitude};$destLng,$destLat'
          '?overview=full&geometries=geojson';

      final res = await http.get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['code'] != 'Ok' || (data['routes'] as List).isEmpty) {
          throw Exception('Không tìm thấy tuyến đường');
        }
        final route = data['routes'][0];
        final coords = route['geometry']['coordinates'] as List;
        final points = coords
            .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
            .toList();

        final dist = (route['distance'] as num).toDouble();
        final dur  = (route['duration'] as num).toDouble();

        if (mounted) {
          setState(() {
            _routePoints = points; // Thay đường thẳng bằng route thực
            _distance = dist >= 1000
                ? '${(dist / 1000).toStringAsFixed(1)} km'
                : '${dist.toStringAsFixed(0)} m';
            _duration = dur >= 3600
                ? '${(dur / 3600).toStringAsFixed(0)}h ${((dur % 3600) / 60).toStringAsFixed(0)} phút'
                : '${(dur / 60).toStringAsFixed(0)} phút';
            _error = null;
          });
          _fitBounds();
        }
      }
      // Nếu OSRM lỗi HTTP — giữ nguyên đường thẳng đã vẽ, không làm gì thêm
    } catch (e) {
      debugPrint('[Directions] OSRM error: $e — keeping straight-line fallback');
      if (mounted) setState(() => _error = 'Hiển thị đường thẳng (không kết nối được OSRM)');
    }
  }

  /// Tự động zoom để thấy cả user lẫn điểm đến — Bỏ qua nếu đang dẫn đường
  void _fitBounds() {
    if (_routePoints.isEmpty || _isNavigating) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isNavigating) return;
      final bounds = LatLngBounds.fromPoints(_routePoints);
      _mapCtrl.fitCamera(CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.fromLTRB(40, 80, 40, 160),
      ));
    });
  }

  Future<void> _openGoogleMaps() async {
    final lat = widget.court.latitude;
    final lng = widget.court.longitude;
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1'
      '&destination=$lat,$lng'
      '&travelmode=driving',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  double _haversine(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * 3.14159265 / 180;
    final dLng = (lng2 - lng1) * 3.14159265 / 180;
    final a = (dLat / 2) * (dLat / 2) +
        (lat1 * 3.14159265 / 180) * (lat2 * 3.14159265 / 180) *
            (dLng / 2) * (dLng / 2);
    return r * 2 * (a < 1 ? a : 1);
  }

  @override
  Widget build(BuildContext context) {
    final dest = LatLng(widget.court.latitude, widget.court.longitude);

    return Scaffold(
      appBar: AppBar(
        title: Text('Đến ${widget.court.name}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(
              _povMode ? Icons.navigation : Icons.navigation_outlined,
              color: _povMode ? const Color(0xFF1A73E8) : null,
            ),
            onPressed: _togglePov,
            tooltip: _povMode ? 'Tắt POV' : 'Bật POV',
          ),
          IconButton(
            icon: const Icon(Icons.my_location_rounded),
            onPressed: _fitBounds,
            tooltip: 'Căn lại bản đồ',
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _initLocation,
            tooltip: 'Tải lại',
          ),
        ],
      ),
      body: Stack(
        children: [
          // ── Bản đồ chiếm toàn bộ — không có widget nào đè lên ngoài Positioned ──
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapCtrl,
              options: MapOptions(
                initialCenter: dest,
                initialZoom: 14,
                onTap: (_, latLng) => print('MAP CLICKED at $latLng'),
              ),
              children: [
                // Layer 1: Tiles
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.pickleball.app',
                ),
                // Layer 2: Polyline
                if (_routePoints.isNotEmpty)
                  PolylineLayer(polylines: [
                    Polyline(
                      points: _routePoints,
                      color: const Color(0xFF1A73E8),
                      strokeWidth: 5,
                      borderColor: Colors.white,
                      borderStrokeWidth: 1.5,
                    ),
                  ]),
                // Layer 3: Markers — LUÔN ở cuối danh sách children
                MarkerLayer(
                  markers: [
                    // User marker — mũi tên xoay theo la bàn
                    if (_myPos != null)
                      Marker(
                        point: _animatedMyPos ?? _myPos!,
                        width: 72,
                        height: 72,
                        child: AnimatedBuilder(
                          animation: _pulseController,
                          builder: (context, _) => LiveUserMarker(
                            pulseValue: _pulseController.value,
                            headingDegrees: _displayHeading,
                            size: 72,
                          ),
                        ),
                      ),
                    // Court marker — 60x60, HitTestBehavior.opaque
                    Marker(
                      point: dest,
                      width: 60,
                      height: 60,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          _mapCtrl.move(dest, 18.0);
                          final messenger = ScaffoldMessenger.maybeOf(context);
                          messenger
                            ?..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text(widget.court.name),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                        },
                        child: const SizedBox(
                          width: 60,
                          height: 60,
                          child: Icon(Icons.location_pin,
                              color: Colors.red, size: 48),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ── Loading overlay — dùng IgnorePointer khi không loading ──────────
          if (_myPos != null)
            Positioned(
              right: 12,
              bottom: 120,
              child: SafeArea(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _recenterMap,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isLocating)
                            const SizedBox(
                              width: 14, height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF1A73E8),
                              ),
                            )
                          else
                            const Icon(
                              Icons.my_location_rounded,
                              size: 16,
                              color: Color(0xFF1A73E8),
                            ),
                          SizedBox(width: 6),
                          Text(
                            'Re-center',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1A73E8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (!_loading && !_isNavigating && !_showArrivalComplete && _myPos != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 86,
              child: SafeArea(
                child: ElevatedButton.icon(
                  onPressed: _startNavigationMode,
                  icon: const Icon(Icons.navigation_rounded),
                  label: const Text(
                    'Bắt đầu chỉ đường',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A73E8),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 8,
                  ),
                ),
              ),
            ),
          if (_showArrivalComplete)
            Positioned(
              left: 16,
              right: 16,
              bottom: 86,
              child: SafeArea(
                child: ElevatedButton.icon(
                  onPressed: _completeNavigation,
                  icon: const Icon(Icons.check_circle_rounded),
                  label: const Text(
                    'Hoàn thành',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 8,
                  ),
                ),
              ),
            ),
          if (_loading)
            Positioned.fill(
              child: Container(
                color: Colors.black38,
                child: const Center(
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Đang tìm đường...'),
                      ]),
                    ),
                  ),
                ),
              ),
            ),

          // ── Error banner — SafeArea + Positioned, không chiếm diện tích ────
          if (_error != null && !_loading)
            Positioned(
              top: 0, left: 0, right: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Material(
                    borderRadius: BorderRadius.circular(10),
                    color: Colors.orange.shade100,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      child: Row(children: [
                        const Icon(Icons.info_outline,
                            color: Colors.orange, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_error!,
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.black87)),
                        ),
                        GestureDetector(
                          onTap: () => setState(() => _error = null),
                          child: const Icon(Icons.close,
                              size: 16, color: Colors.black54),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),

          // ── Info card ────────────────────────────────────────────────────────
          if (!_loading && _distance.isNotEmpty)
            Positioned(
              bottom: 16, left: 16, right: 16,
              child: Card(
                elevation: 8,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    const Icon(Icons.directions_car_rounded,
                        color: Color(0xFF1A73E8), size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.court.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 14),
                              overflow: TextOverflow.ellipsis),
                          Text(widget.court.address,
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 12),
                              overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(_distance,
                            style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                                color: Color(0xFF1A73E8))),
                        if (_duration.isNotEmpty)
                          Text(_duration,
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 12)),
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: _openGoogleMaps,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1A73E8),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text('Chỉ đường',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ],
                    ),
                  ]),
                ),
              ),
            ),

          // ── Nút Hủy (Đặt ở cuối cùng của Stack chính) ──
          if (_isNavigating)
            Positioned(
              left: 16,
              right: 16,
              bottom: 32,
              child: SafeArea(
                top: false,
                child: Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(30),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 220),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.4),
                              blurRadius: 32,
                              offset: const Offset(0, 16),
                            ),
                            BoxShadow(
                              color: Colors.redAccent.withValues(alpha: 0.3),
                              blurRadius: 18,
                              spreadRadius: 1,
                            ),
                          ],
                          border: Border.all(
                            color: Colors.redAccent,
                            width: 3.0,
                          ),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _cancelNavigation,
                            borderRadius: BorderRadius.circular(30),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 16,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.close_rounded,
                                    color: Colors.white,
                                    size: 30,
                                  ),
                                  SizedBox(width: 12),
                                  Text(
                                    'Hủy dẫn đường',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      letterSpacing: 0.5,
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
                ),
              ),
            ),
        ],
      ),
    );
  }
}
