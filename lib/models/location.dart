/// A device GPS fix used to seed the delivery pin.
class LocationFix {
  const LocationFix({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

/// Why the device could not produce a fix.
///
/// Kept platform-agnostic so screens can show localized copy and keep manual
/// pin selection available for every case.
enum LocationFailure {
  servicesDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  unavailable,
}

class LocationException implements Exception {
  const LocationException(this.reason);

  final LocationFailure reason;

  @override
  String toString() => 'LocationException(${reason.name})';
}
