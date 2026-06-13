import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/theme/modern_theme.dart';
import '../widgets/map_hud_overlay.dart';

class MapPickerScreen extends StatefulWidget {
  final LatLng initialPosition;
  
  const MapPickerScreen({
    super.key, 
    this.initialPosition = const LatLng(21.0285, 105.8542), // Hanoi default mapping
  });

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  late final MapController _mapController;
  late LatLng _currentPosition;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    
    // If the passed position is 0,0 (ocean) or missing, default to Hanoi center
    if (widget.initialPosition.latitude == 0 && widget.initialPosition.longitude == 0) {
      _currentPosition = const LatLng(21.0285, 105.8542);
    } else {
      _currentPosition = widget.initialPosition;
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _jumpToCurrentLocation() async {
    const hanoi = LatLng(21.0285, 105.8542);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Vui lòng bật dịch vụ định vị.')));
        }
        return;
      }

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chưa cấp quyền vị trí. Quay về Hà Nội.')));
        }
        _mapController.move(hanoi, 14.0);
        setState(() => _currentPosition = hanoi);
        return;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('📍 Đang xác định vị trí (3s)...'), duration: Duration(seconds: 1)));
      }

      // STICK TO 3s TIMEOUT as requested
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 3));
          
      if (!mounted) return;
      final newLatLng = LatLng(pos.latitude, pos.longitude);
      _mapController.move(newLatLng, 15.0);
      setState(() {
        _currentPosition = newLatLng;
      });
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ Đã định vị thành công!'), duration: Duration(seconds: 2)));
    } catch (e) {
      debugPrint("GPS ERROR: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('GPS quá lâu. Quay về tâm Hà Nội...'), backgroundColor: Colors.orange));
      }
      // FALLBACK TO HANOI
      _mapController.move(hanoi, 14.0);
      setState(() => _currentPosition = hanoi);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.bgDark,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('HỆ THỐNG ĐỊNH VỊ',
            style: TextStyle(fontWeight: FontWeight.w900, color: ModernTheme.neonCyan, letterSpacing: 2)),
        backgroundColor: Colors.transparent,
        foregroundColor: ModernTheme.neonCyan,
        elevation: 0,
      ),
      body: Stack(
        children: [
          // Cinematic Tile Layer with Contrast/Brightness Boost
          ColorFiltered(
            colorFilter: const ColorFilter.matrix([
              1.4, 0,    0,    0, -30,
              0,    1.4, 0,    0, -30,
              0,    0,    1.4, 0, -30,
              0,    0,    0,    1, 0,
            ]),
            child: MapHudOverlay(
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _currentPosition,
                  initialZoom: 14.0,
                  onPositionChanged: (camera, hasGesture) {
                    setState(() {
                      _currentPosition = camera.center;
                    });
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
                    subdomains: const ['a', 'b', 'c', 'd'],
                    userAgentPackageName: 'com.pickleball.app',
                    tileProvider: CancellableNetworkTileProvider(),
                  ),
                ],
              ),
            ),
          ),
          
          // Center HUD Marker
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(color: ModernTheme.neonCyan, width: 3),
                    boxShadow: ModernTheme.neonGlow,
                  ),
                  child: Center(
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(color: ModernTheme.neonCyan, shape: BoxShape.circle),
                    ),
                  ),
                ),
                const Icon(Icons.arrow_drop_down, color: ModernTheme.neonCyan, size: 28),
              ],
            ),
          ),

          // Top Glass HUD Bar
          Positioned(
            top: MediaQuery.of(context).padding.top + 56 + 10,
            left: 16, right: 16,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: ModernTheme.glassStyle(opacity: 0.72),
                  child: Row(
                    children: [
                      const Icon(Icons.gps_fixed_rounded, color: ModernTheme.neonCyan, size: 16),
                      const SizedBox(width: 8),
                      Text(
                        'COORDINATES LOCKED: ${_currentPosition.latitude.toStringAsFixed(6)}, ${_currentPosition.longitude.toStringAsFixed(6)}',
                        style: const TextStyle(
                          color: ModernTheme.neonCyan,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Bottom Glass HUD Controls
          Positioned(
            bottom: 30,
            left: 20,
            right: 20,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: IconButton(
                          onPressed: _jumpToCurrentLocation,
                          icon: const Icon(Icons.my_location_rounded, color: ModernTheme.neonCyan),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            boxShadow: [
                              BoxShadow(color: ModernTheme.neonCyan.withValues(alpha: 0.2), blurRadius: 15, spreadRadius: 1)
                            ],
                          ),
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: ModernTheme.neonCyan,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              elevation: 0,
                            ),
                            onPressed: () => Navigator.pop(context, _currentPosition),
                            child: const Text('XÁC NHẬN VỊ TRÍ', 
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 2)),
                          ),
                        ),
                      ),
                    ],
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
