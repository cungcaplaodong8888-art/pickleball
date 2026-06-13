import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
// Note: Conditional imports are handled by the compiler
import 'location_helper_web.dart' if (dart.library.io) 'location_helper_stub.dart' as web_gps;

class LocationHelper {
  static Future<Position?> getCurrentPosition() async {
    if (kIsWeb) {
      try {
        return await web_gps.getCurrentPositionWeb();
      } catch (e) {
        // Fallback to geolocator on web if native fails
        return await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 3), // STICK TO 3s AS REQUESTED
        );
      }
    } else {
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 3), // STICK TO 3s AS REQUESTED
      );
    }
  }
}
