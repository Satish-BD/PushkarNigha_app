import 'dart:math' as math;
import 'package:flutter/services.dart';

class UserPosition {
  final double lat;
  final double lng;
  final double accuracyMeters;

  const UserPosition({
    required this.lat,
    required this.lng,
    this.accuracyMeters = 25.0,
  });
}

class LocationResult {
  final UserPosition? position;
  final String? errorMessage;

  const LocationResult({this.position, this.errorMessage});
}

class LocationService {
  static const MethodChannel _channel = MethodChannel('in.gov.ap.pushkara/location');

  /// Optional override for widget tests or simulated environments.
  static Future<UserPosition> Function()? testOverride;

  static Future<LocationResult> getCurrentPosition() async {
    if (testOverride != null) {
      try {
        final pos = await testOverride!();
        return LocationResult(position: pos);
      } catch (e) {
        return LocationResult(errorMessage: e.toString());
      }
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getCurrentPosition');
      if (raw == null) {
        return const LocationResult(
          errorMessage: 'Your location is currently unavailable.',
        );
      }
      final lat = (raw['lat'] as num?)?.toDouble();
      final lng = (raw['lng'] as num?)?.toDouble();
      final acc = (raw['accuracy'] as num?)?.toDouble() ?? 25.0;
      if (lat == null || lng == null) {
        return const LocationResult(
          errorMessage: 'Your location is currently unavailable.',
        );
      }
      return LocationResult(
        position: UserPosition(lat: lat, lng: lng, accuracyMeters: acc),
      );
    } on PlatformException catch (e) {
      switch (e.code) {
        case 'PERMISSION_DENIED':
          return const LocationResult(
            errorMessage:
                'Location permission was denied. Allow location access in your device settings.',
          );
        case 'LOCATION_DISABLED':
          return const LocationResult(
            errorMessage:
                'Location services are turned off. Please enable GPS in device settings.',
          );
        case 'UNAVAILABLE':
          return const LocationResult(
            errorMessage: 'Your location is currently unavailable.',
          );
        default:
          return LocationResult(
            errorMessage: e.message ?? 'Could not get your location. Please try again.',
          );
      }
    } on MissingPluginException {
      return const LocationResult(
        errorMessage: 'Location is not supported on this platform.',
      );
    } catch (_) {
      return const LocationResult(
        errorMessage: 'Could not get your location. Please try again.',
      );
    }
  }

  static double distanceKm(double lat1, double lng1, double lat2, double lng2) {
    double toRad(double deg) => deg * math.pi / 180.0;
    final dLat = toRad(lat2 - lat1);
    final dLng = toRad(lng2 - lng1);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(toRad(lat1)) *
            math.cos(toRad(lat2)) *
            math.pow(math.sin(dLng / 2), 2);
    return 6371.0 * 2.0 * math.atan2(math.sqrt(a), math.sqrt(1.0 - a));
  }
}
