import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:ui' as ui;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/court_provider.dart';
import '../../data/models/court_model.dart';
import 'court_detail_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  final _searchCtrl = TextEditingController();
  final _mapCtrl = MapController();
  bool _locating = false;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    Future.microtask(() {
      if (mounted) context.read<CourtProvider>().loadCourts();
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    _searchCtrl.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _locateMe() async {
    setState(() => _locating = true);
    try {
      bool ok = await Geolocator.isLocationServiceEnabled();
      if (!ok) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location services are disabled.')));
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location permission denied.')));
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
          locationSettings:
              const LocationSettings(accuracy: LocationAccuracy.high));
      if (!mounted) return;
      _mapCtrl.move(LatLng(pos.latitude, pos.longitude), 14.0);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('📍 Moved to your location'),
              duration: Duration(seconds: 2)));
    } catch (e, stack) {
      debugPrint("ERROR: $e");
      debugPrint(stack.toString());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Network error. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TextField(
            controller: _searchCtrl,
            // ── FIX: disable autofill to prevent email suggestions ──
            autofillHints: const [],
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              hintText: 'Search courts by name or city…',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        context.read<CourtProvider>().setSearch('');
                        setState(() {});
                      })
                  : null,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none),
              filled: true,
              fillColor: Colors.grey.shade100,
            ),
            onChanged: (v) {
              setState(() {});
              _searchDebounce?.cancel();
              _searchDebounce = Timer(const Duration(milliseconds: 350), () {
                context.read<CourtProvider>().setSearch(v);
              });
            },
          ),
        ),
        bottom: TabBar(
          controller: _tab,
          labelColor: ModernTheme.accentGreen,
          unselectedLabelColor: ModernTheme.textPremiumGray,
          indicatorColor: ModernTheme.accentGreen,
          tabs: const [
            Tab(icon: Icon(Icons.map_outlined, size: 18), text: 'Map'),
            Tab(icon: Icon(Icons.list_outlined, size: 18), text: 'List'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          _MapTab(mapCtrl: _mapCtrl, locating: _locating, onLocate: _locateMe),
          _ListTab(),
        ],
      ),
    );
  }
}

// ── Map Tab ───────────────────────────────────────────────────────
class _MapTab extends StatelessWidget {
  final MapController mapCtrl;
  final bool locating;
  final VoidCallback onLocate;
  const _MapTab({required this.mapCtrl, required this.locating, required this.onLocate});

  @override
  Widget build(BuildContext context) {
    return Consumer<CourtProvider>(
      builder: (ctx, provider, _) => Stack(children: [
        FlutterMap(
          mapController: mapCtrl,
          options: const MapOptions(
            initialCenter: LatLng(21.0285, 105.8542),
            initialZoom: 12.5,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.pickleball.app',
            ),
            MarkerLayer(
              markers: provider.filteredCourts.map((court) => Marker(
                point: LatLng(court.latitude, court.longitude),
                width: 56, height: 56,
                child: _CourtMarker(
                  court: court,
                  onTap: () => Navigator.push(ctx,
                      MaterialPageRoute(builder: (_) => CourtDetailScreen(court: court))),
                ),
              )).toList(),
            ),
          ],
        ),
        if (provider.isLoading)
          const Positioned(top: 12, left: 0, right: 0,
              child: Center(child: CircularProgressIndicator())),
        // Locate-me button
        Positioned(
          bottom: 80, right: 16,
          child: FloatingActionButton.small(
            onPressed: locating ? null : onLocate,
            backgroundColor: Colors.white,
            foregroundColor: ModernTheme.accentGreen,
            elevation: 4,
            tooltip: 'My Location',
            child: locating
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.my_location),
          ),
        ),
        // Status pill
        Positioned(
          bottom: 16, left: 16, right: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 8)],
            ),
            child: Row(children: [
              const Icon(Icons.sports_tennis, color: ModernTheme.accentGreen, size: 16),
              const SizedBox(width: 8),
              Text('${provider.filteredCourts.length} courts',
                  style: const TextStyle(fontWeight: FontWeight.w600,
                      color: ModernTheme.textPremiumDark)),
              const Spacer(),
              if (provider.searchQuery.isNotEmpty)
                Text('"${provider.searchQuery}"',
                    style: const TextStyle(color: Colors.grey, fontSize: 12)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _CourtMarker extends StatelessWidget {
  final Court court;
  final VoidCallback onTap;
  const _CourtMarker({required this.court, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Column(children: [
          Container(
            decoration: BoxDecoration(
              color: ModernTheme.accentGreen,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [BoxShadow(
                  color: ModernTheme.accentGreen.withValues(alpha: 0.4),
                  blurRadius: 8, offset: const Offset(0, 3))],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.sports_tennis, color: Colors.white, size: 14),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  court.name.length > 12 ? '${court.name.substring(0, 10)}…' : court.name,
                  style: const TextStyle(color: Colors.white, fontSize: 10,
                      fontWeight: FontWeight.w700),
                  maxLines: 1,
                ),
              ),
            ]),
          ),
          CustomPaint(
            painter: _TrianglePainter(ModernTheme.accentGreen),
            size: const Size(10, 5),
          ),
        ]),
      );
}

class _TrianglePainter extends CustomPainter {
  final Color color;
  _TrianglePainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final path = ui.Path()
      ..moveTo(0, 0)..lineTo(size.width, 0)..lineTo(size.width / 2, size.height)..close();
    canvas.drawPath(path, Paint()..color = color);
  }
  @override
  bool shouldRepaint(_) => false;
}

// ── List Tab ──────────────────────────────────────────────────────
class _ListTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Consumer<CourtProvider>(
      builder: (ctx, provider, _) {
        if (provider.isLoading && provider.courts.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (provider.filteredCourts.isEmpty) {
          return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.location_off, size: 56, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(provider.searchQuery.isEmpty
                    ? 'No courts yet.' : 'No courts matching "${provider.searchQuery}".',
                style: const TextStyle(color: Colors.grey, fontSize: 15)),
          ]));
        }
        return RefreshIndicator(
          onRefresh: provider.loadCourts,
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: provider.filteredCourts.length,
            itemBuilder: (_, i) => _CourtTile(court: provider.filteredCourts[i]),
          ),
        );
      },
    );
  }
}

class _CourtTile extends StatelessWidget {
  final Court court;
  const _CourtTile({required this.court});
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => CourtDetailScreen(court: court))),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: court.imageUrl != null
                    ? Image.network(court.imageUrl!, width: 56, height: 56,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _CourtIconFallback())
                    : _CourtIconFallback(),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(court.name, style: const TextStyle(fontWeight: FontWeight.bold,
                    fontSize: 15, color: ModernTheme.textPremiumDark)),
                const SizedBox(height: 3),
                Row(children: [
                  const Icon(Icons.location_on_outlined, size: 12, color: Colors.grey),
                  const SizedBox(width: 3),
                  Expanded(child: Text(
                    [court.address, court.city]
                        .where((s) => s != null && s.isNotEmpty).join(', '),
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                    maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ])),
              const Icon(Icons.chevron_right, color: Colors.grey, size: 18),
            ]),
          ),
        ),
      );
}


class _CourtIconFallback extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
        width: 56, height: 56,
        decoration: BoxDecoration(
          gradient: ModernTheme.primaryGradient,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.sports_tennis_rounded, color: Colors.white, size: 28),
      );
}
