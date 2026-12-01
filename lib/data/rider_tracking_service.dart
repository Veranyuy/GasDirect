import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// One live position a rider's phone reported.
class RiderPositionFix {
  const RiderPositionFix({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

/// Copy for the Android foreground-service notification, so a rider always
/// knows why their position is being shared.
class RiderTrackingCopy {
  const RiderTrackingCopy({
    required this.title,
    required this.text,
    required this.channel,
  });

  final String title;
  final String text;
  final String channel;

  static const RiderTrackingCopy en = RiderTrackingCopy(
    title: 'GazDirect — Live delivery tracking active',
    text: 'Your position is shared with dispatch and the customer until the '
        'delivery ends.',
    channel: 'GazDirect live tracking',
  );

  static const RiderTrackingCopy fr = RiderTrackingCopy(
    title: 'GazDirect — Suivi de livraison actif',
    text: 'Votre position est partagée avec la centrale et le client jusqu\u2019à '
        'la fin de la livraison.',
    channel: 'Suivi de livraison GazDirect',
  );

  static RiderTrackingCopy forLocale(String locale) =>
      locale == 'fr' ? fr : en;
}

/// The device location source behind the rider tracker.
///
/// Split from [RiderTracker] so tests never touch a platform channel, and so
/// web/desktop can report "not supported" instead of failing.
abstract class RiderLocationStream {
  bool get isSupported;

  /// Whether the rider has granted a usable location permission.
  Future<bool> ensurePermission();

  Stream<RiderPositionFix> positions({required String locale});
}

/// Geolocator on Android/iOS: a foreground service with an ongoing
/// notification on Android, and background updates on iOS.
class GeolocatorRiderLocationStream implements RiderLocationStream {
  const GeolocatorRiderLocationStream();

  /// Only phone platforms run a background stream; the web preview and the
  /// desktop shells keep working with in-app alerts and manual pins.
  @override
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<bool> ensurePermission() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      return permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
    } catch (error) {
      debugPrint('GazDirect: rider location permission failed ($error)');
      return false;
    }
  }

  @override
  Stream<RiderPositionFix> positions({required String locale}) {
    final copy = RiderTrackingCopy.forLocale(locale);
    final settings = defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
            intervalDuration: const Duration(seconds: 15),
            // This is what keeps the stream alive with the screen locked.
            foregroundNotificationConfig: ForegroundNotificationConfig(
              notificationTitle: copy.title,
              notificationText: copy.text,
              notificationChannelName: copy.channel,
              notificationIcon: const AndroidResource(
                name: 'ic_launcher',
                defType: 'mipmap',
              ),
              enableWakeLock: true,
              setOngoing: true,
            ),
          )
        : AppleSettings(
            accuracy: LocationAccuracy.high,
            activityType: ActivityType.automotiveNavigation,
            distanceFilter: 10,
            pauseLocationUpdatesAutomatically: false,
            showBackgroundLocationIndicator: true,
            allowBackgroundLocationUpdates: true,
          );

    return Geolocator.getPositionStream(locationSettings: settings)
        .map(
          (position) => RiderPositionFix(
            latitude: position.latitude,
            longitude: position.longitude,
          ),
        );
  }
}

/// Streams a rider's position while they are on shift with an active delivery.
///
/// The tracker only owns the device stream and the throttle; deciding *when* a
/// rider should be tracked belongs to the app state, which starts it when a
/// rider is online and carrying a delivery and stops it when either ends.
class RiderTracker {
  RiderTracker({
    required this.onPosition,
    RiderLocationStream? locations,
    this.minInterval = const Duration(seconds: 15),
    DateTime Function()? clock,
  })  : _locations = locations ?? const GeolocatorRiderLocationStream(),
        _clock = clock ?? DateTime.now;

  /// Writes one fix to the backend. Implementations must swallow their own
  /// transport errors; a lost fix is not worth losing the shift over.
  final Future<void> Function(double latitude, double longitude) onPosition;

  /// Shortest gap between two uploads, so a fast ride does not flood Supabase.
  final Duration minInterval;

  final RiderLocationStream _locations;
  final DateTime Function() _clock;

  StreamSubscription<RiderPositionFix>? _sub;
  DateTime? _lastSent;
  bool _active = false;

  bool get isTracking => _active;

  /// Starts the background stream, or returns false when this build cannot
  /// track (web/desktop, no permission, no GPS).
  Future<bool> start({required String locale}) async {
    if (_active) return true;
    if (!_locations.isSupported) {
      debugPrint('GazDirect: live tracking is not available on this platform');
      return false;
    }
    if (!await _locations.ensurePermission()) {
      debugPrint('GazDirect: live tracking needs location permission');
      return false;
    }
    try {
      _sub = _locations
          .positions(locale: locale)
          .listen(_handleFix, onError: _handleError);
      _active = true;
      _lastSent = null;
      return true;
    } catch (error) {
      debugPrint('GazDirect: live tracking could not start ($error)');
      return false;
    }
  }

  Future<void> stop() async {
    _active = false;
    _lastSent = null;
    final sub = _sub;
    _sub = null;
    await sub?.cancel();
  }

  void _handleFix(RiderPositionFix fix) {
    if (!_active) return;
    final now = _clock();
    final last = _lastSent;
    if (last != null && now.difference(last) < minInterval) return;
    _lastSent = now;
    unawaited(_send(fix));
  }

  Future<void> _send(RiderPositionFix fix) async {
    try {
      await onPosition(fix.latitude, fix.longitude);
    } catch (error) {
      debugPrint('GazDirect: rider position not sent ($error)');
    }
  }

  void _handleError(Object error) {
    debugPrint('GazDirect: live tracking stopped ($error)');
    unawaited(stop());
  }
}
