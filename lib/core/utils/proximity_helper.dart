import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class ProximityHelper {
  /// Request permission and get current position once.
  /// Falls back to null if denied or disabled.
  static Future<Position?> determinePosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return null;
      }

      if (permission == LocationPermission.deniedForever) return null;

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 10),
        ),
      );
    } catch (e) {
      return null;
    }
  }

  /// Calculate distance in km between two points.
  static double getDistance(double lat1, double lon1, double lat2, double lon2) {
    const Distance distance = Distance();
    final double meter = distance.as(
      LengthUnit.Meter,
      LatLng(lat1, lon1),
      LatLng(lat2, lon2),
    );
    return meter / 1000.0;
  }

  /// Format distance string (e.g., "1.2 km" or "800 m")
  static String formatDistance(double km) {
    if (km < 1.0) {
      return '${(km * 1000).round()} m';
    }
    return '${km.toStringAsFixed(1)} km';
  }
}
