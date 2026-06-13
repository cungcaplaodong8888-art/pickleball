import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'dart:js' as js;

Future<Position> getCurrentPositionWeb() async {
  final completer = Completer<Position>();
  
  if (js.context['navigator'] == null || js.context['navigator']['geolocation'] == null) {
    throw Exception('Geolocation is not supported by this browser.');
  }

  js.context['navigator']['geolocation'].callMethod('getCurrentPosition', [
    (position) {
      final coords = position['coords'];
      completer.complete(Position(
        longitude: coords['longitude']?.toDouble() ?? 0.0,
        latitude: coords['latitude']?.toDouble() ?? 0.0,
        timestamp: DateTime.now(),
        accuracy: coords['accuracy']?.toDouble() ?? 0.0,
        altitude: coords['altitude']?.toDouble() ?? 0.0,
        altitudeAccuracy: 0.0,
        heading: coords['heading']?.toDouble() ?? 0.0,
        headingAccuracy: 0.0,
        speed: coords['speed']?.toDouble() ?? 0.0,
        speedAccuracy: 0.0,
      ));
    },
    (error) {
      completer.completeError('Browser Geolocation Error: ${error['message'] ?? "Unknown"}');
    }
  ]);

  return completer.future;
}
