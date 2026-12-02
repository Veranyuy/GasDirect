import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../models/location.dart';

/// Single entry point for the device GPS, so the UI never touches a platform
/// channel and tests can inject a fake.
///
/// Every failure is reported as a [LocationException]; implementations must not
/// leak raw platform errors, so the screen only picks a localized message.
abstract class LocationService {
  Future<LocationFix> currentPosition();
}

/// Geolocator-backed fix with an overall deadline.
class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService({
    this.timeout = const Duration(seconds: 15),
  });

  /// Longest wait for a usable fix before the screen offers manual pinning.
  final Duration timeout;

  /// The outer deadline only catches platforms that ignore
  /// `LocationSettings.timeLimit` (such as a pending browser prompt).
  static const Duration _deadlineSlack = Duration(seconds: 2);

  @override
  Future<LocationFix> currentPosition() async {
    try {
      await _requirePermission();

      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: timeout,
        ),
      ).timeout(timeout + _deadlineSlack);

      return LocationFix(
        latitude: position.latitude,
        longitude: position.longitude,
      );
    } on LocationException {
      rethrow;
    } on TimeoutException {
      throw const LocationException(LocationFailure.timeout);
    } catch (_) {
      // Platform refusal (web/desktop without support), a killed activity or
      // an OS error: manual pin selection still has to work.
      throw const LocationException(LocationFailure.unavailable);
    }
  }

  /// Location services on and permission granted, otherwise the reason why not.
  Future<void> _requirePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationException(LocationFailure.servicesDisabled);
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationException(LocationFailure.permissionDeniedForever);
    }
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      // Covers a plain refusal after the prompt and `unableToDetermine`.
      throw const LocationException(LocationFailure.permissionDenied);
    }
  }
}
