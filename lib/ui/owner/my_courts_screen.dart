import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/court_provider.dart';
import '../../data/models/court_model.dart';
import 'add_court_screen.dart';
import 'edit_court_screen.dart';
import '../widgets/skeleton_loader.dart';
import 'package:pickleball_app/ui/widgets/empty_state.dart';
import '../widgets/ripple_marker.dart';
import '../widgets/map_hud_overlay.dart';

class MyCourtsScreen extends StatefulWidget {
  const MyCourtsScreen({super.key});

  @override
  State<MyCourtsScreen> createState() => _MyCourtsScreenState();
}

class _MyCourtsScreenState extends State<MyCourtsScreen> {
  final MapController _mapController = MapController();
  final ScrollController _scrollController = ScrollController();
  Position? _currentPosition;
  bool _showMap = true;

  @override
  void initState() {
    super.initState();
    // Role Guard: Block players
    Future.microtask(() {
      final role = context.read<AuthProvider>().user?.role;
      if (role == 'player') {
         Navigator.of(context).pop();
         ScaffoldMessenger.of(context).showSnackBar(
           const SnackBar(content: Text('Chỉ dành cho chủ sân (Owner Only)'))
         );
         return;
      }
      _refresh();
      _initLocation();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition();
        if (mounted) setState(() => _currentPosition = pos);
      }
    } catch (e) {
      debugPrint('Location error: $e');
    }
  }

  void _refresh() {
    final uid = context.read<AuthProvider>().user?.id;
    Future.microtask(() => context.read<CourtProvider>().loadCourts(ownerId: uid));
  }

  void _onMarkerTapped(int index) {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        index * 160.0, // Approximate height of _CourtCard + margin
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final courtProvider = context.watch<CourtProvider>();
    final courts = courtProvider.courts;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: ModernTheme.bg_(context),
      body: Column(
        children: [
          _buildHeader(context, isDark),
          if (_showMap && courts.isNotEmpty)
            SizedBox(
              height: 250,
              child: _buildMapView(courts, isDark),
            ),
          Expanded(
            child: courtProvider.isLoading
                ? _buildLoadingState()
                : courts.isEmpty
                    ? _buildEmptyState(context)
                    : _buildCourtList(courts, isDark),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _navigateToAddCourt(context),
        backgroundColor: ModernTheme.brand,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    return ClipRRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          decoration: ModernTheme.glassStyle(opacity: 0.4, radius: 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'QUẢN LÝ SÂN CỦA TÔI',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: ModernTheme.neonCyan,
                      letterSpacing: 1.5,
                      fontFamily: 'monospace',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: ModernTheme.neonCyan,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'HỆ THỐNG: ỔN ĐỊNH',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: ModernTheme.neonCyan.withValues(alpha: 0.7),
                          letterSpacing: 2.0,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                children: [
                  IconButton(
                    icon: Icon(_showMap ? Icons.radar_rounded : Icons.radar_outlined, 
                      color: _showMap ? ModernTheme.neonCyan : Colors.grey),
                    onPressed: () => setState(() => _showMap = !_showMap),
                    tooltip: 'Bật/tắt bản đồ',
                  ),
                  const SizedBox(width: 8),
                  _buildCountBadge(context),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMapView(List<Court> courts, bool isDark) {
    final center = courts.isNotEmpty 
      ? LatLng(courts.first.latitude, courts.first.longitude)
      : const LatLng(21.0285, 105.8542);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: ModernTheme.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          1.8, 0,    0,    0, -30,
          0,    1.8, 0,    0, -30,
          0,    0,    1.8, 0, -30,
          0,    0,    0,    1, 0,
        ]),
        child: MapHudOverlay(
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: center,
              initialZoom: 13,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_nolabels/{z}/{x}/{y}{r}.png',
                subdomains: const ['a', 'b', 'c', 'd'],
                userAgentPackageName: 'com.pickleball_app.app',
                retinaMode: RetinaMode.isHighDensity(context),
                tileDisplay: const TileDisplay.fadeIn(),
                tileProvider: CancellableNetworkTileProvider(),
              ),
              MarkerLayer(
                markers: [
                  // User Location
                  if (_currentPosition != null)
                    Marker(
                      point: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
                      width: 24,
                      height: 24,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.blue.withValues(alpha: 0.25),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: const BoxDecoration(color: Colors.blue, shape: BoxShape.circle),
                          ),
                        ),
                      ),
                    ),
                  // Courts
                  ...courts.map((court) => Marker(
                    point: LatLng(court.latitude, court.longitude),
                    width: 70, height: 70,
                    child: RippleMarker(
                      count: court.units.length,
                      onTap: () {
                         _mapController.move(LatLng(court.latitude, court.longitude), 14.5);
                      },
                    ),
                  )),
                ],
              ),
              // ── 03. Ultra-Slim & Deep Grey Label Stack ────────
              // Layer A: Ghostly Cyan Halo Glow (sigma 1.0, opacity 0.1)
              TileLayer(
                urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_only_labels/{z}/{x}/{y}{r}.png',
                subdomains: const ['a', 'b', 'c', 'd'],
                userAgentPackageName: 'com.pickleball_app.app',
                retinaMode: RetinaMode.isHighDensity(context),
                tileProvider: CancellableNetworkTileProvider(),
                tileBuilder: (context, tileWidget, tile) {
                  return ColorFiltered(
                    colorFilter: ColorFilter.mode(const Color(0xFF00E5FF).withValues(alpha: 0.1), BlendMode.srcIn),
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: 1.0, sigmaY: 1.0),
                      child: tileWidget,
                    ),
                  );
                },
              ),
              // Layer B: Single Sharp Neutral Grey Layer (0xFF808080)
              TileLayer(
                urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_only_labels/{z}/{x}/{y}{r}.png',
                subdomains: const ['a', 'b', 'c', 'd'],
                userAgentPackageName: 'com.pickleball_app.app',
                retinaMode: RetinaMode.isHighDensity(context),
                tileProvider: CancellableNetworkTileProvider(),
                tileBuilder: (context, tileWidget, tile) {
                  return ColorFiltered(
                    colorFilter: const ColorFilter.mode(Color(0xFF808080), BlendMode.srcIn),
                    child: tileWidget,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCountBadge(BuildContext context) {
    final count = context.select<CourtProvider, int>((p) => p.courts.length);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: ModernTheme.brand.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$count Sân',
        style: const TextStyle(
          color: ModernTheme.brand,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildCourtList(List<Court> courts, bool isDark) {
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 80),
        itemCount: courts.length,
        itemBuilder: (context, index) {
          return _TacticalCourtNode(court: courts[index], isDark: isDark);
        },
      ),
    );
  }

  Widget _buildLoadingState() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: 4,
      itemBuilder: (_, __) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: SkeletonBox(height: 120, width: double.infinity, borderRadius: 16),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return EmptyState(
      icon: Icons.location_off_rounded,
      title: 'Chưa có sân nào',
      subtitle: 'Bạn chưa thêm sân nào. Hãy bắt đầu bằng việc thêm sân đầu tiên của bạn.',
      actionLabel: 'Thêm Sân Đầu Tiên',
      onAction: () => _navigateToAddCourt(context),
    );
  }

  void _navigateToAddCourt(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddCourtScreen()),
    ).then((_) => context.read<CourtProvider>().loadCourts(
      ownerId: context.read<AuthProvider>().user?.id
    ));
  }
}

class _TacticalCourtNode extends StatelessWidget {
  final Court court;
  final bool isDark;

  const _TacticalCourtNode({required this.court, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: ModernTheme.neonCyan.withValues(alpha: 0.15),
          width: 1,
        ),
      ),
      child: Stack(
        children: [
          // Corner Brackets Decorations
          Positioned(top: 0, left: 0, child: _CornerBracket(type: _BracketType.topLeft)),
          Positioned(top: 0, right: 0, child: _CornerBracket(type: _BracketType.topRight)),
          Positioned(bottom: 0, left: 0, child: _CornerBracket(type: _BracketType.bottomLeft)),
          Positioned(bottom: 0, right: 0, child: _CornerBracket(type: _BracketType.bottomRight)),
          
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildImageScan(),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  court.name.toUpperCase(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                    color: Colors.white,
                                    fontFamily: 'monospace',
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                              _buildStatusIndicator(),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.gps_fixed_rounded, size: 12, color: ModernTheme.neonCyan),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  court.address.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.white.withValues(alpha: 0.5),
                                    fontFamily: 'monospace',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              _buildHudTag(Icons.grid_3x3_rounded, 'Số sân: ${court.subCourtCount ?? 1}'),
                              const SizedBox(width: 12),
                              _buildHudTag(Icons.radar_rounded, '${court.pricePerHour ?? 0} ₫/giờ'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24, color: Colors.white10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'TỌA ĐỘ: ${court.latitude.toStringAsFixed(4)}, ${court.longitude.toStringAsFixed(4)}',
                      style: TextStyle(
                        fontSize: 9,
                        color: ModernTheme.neonCyan.withValues(alpha: 0.4),
                        fontFamily: 'monospace',
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => EditCourtScreen(court: court)),
                        ).then((_) => context.read<CourtProvider>().loadCourts(
                          ownerId: context.read<AuthProvider>().user?.id
                        ));
                      },
                      icon: const Icon(Icons.settings_input_component_rounded, size: 14),
                      label: const Text('CẤU HÌNH', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.0)),
                      style: TextButton.styleFrom(
                        foregroundColor: ModernTheme.neonCyan,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageScan() {
    return Container(
      width: 70,
      height: 70,
      decoration: BoxDecoration(
        color: ModernTheme.surfaceD2,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.3)),
      ),
      child: Stack(
        children: [
          const Center(child: Icon(Icons.sports_tennis, color: ModernTheme.neonCyan, size: 30)),
          // Scan line simulation
          Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: ModernTheme.neonCyan.withValues(alpha: 0.5),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: ModernTheme.neonCyan.withValues(alpha: 0.1),
        border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircleAvatar(radius: 2, backgroundColor: ModernTheme.neonCyan),
          const SizedBox(width: 4),
          Text(
            'ĐANG HOẠT ĐỘNG',
            style: TextStyle(
              color: ModernTheme.neonCyan,
              fontSize: 8,
              fontWeight: FontWeight.w900,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHudTag(IconData icon, String label) {
    return Row(
      children: [
        Icon(icon, size: 12, color: ModernTheme.neonCyan.withValues(alpha: 0.6)),
        const SizedBox(width: 6),
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: Colors.white.withValues(alpha: 0.7),
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}

enum _BracketType { topLeft, topRight, bottomLeft, bottomRight }

class _CornerBracket extends StatelessWidget {
  final _BracketType type;
  const _CornerBracket({required this.type});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(10, 10),
      painter: _BracketPainter(type: type),
    );
  }
}

class _BracketPainter extends CustomPainter {
  final _BracketType type;
  _BracketPainter({required this.type});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ModernTheme.neonCyan.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final path = ui.Path();
    switch (type) {
      case _BracketType.topLeft:
        path.moveTo(0, size.height);
        path.lineTo(0, 0);
        path.lineTo(size.width, 0);
        break;
      case _BracketType.topRight:
        path.moveTo(0, 0);
        path.lineTo(size.width, 0);
        path.lineTo(size.width, size.height);
        break;
      case _BracketType.bottomLeft:
        path.moveTo(0, 0);
        path.lineTo(0, size.height);
        path.lineTo(size.width, size.height);
        break;
      case _BracketType.bottomRight:
        path.moveTo(size.width, 0);
        path.lineTo(size.width, size.height);
        path.lineTo(0, size.height);
        break;
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}
