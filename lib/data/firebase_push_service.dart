import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'push_service.dart';

const String _permissionAskedKey = 'gazdirect.push_permission_asked';
const String _channelId = 'gazdirect_orders';

/// Firebase Cloud Messaging, wired so an unconfigured build is simply quiet.
///
/// [create] never throws: a missing `google-services.json` /
/// `GoogleService-Info.plist`, missing web options or a missing VAPID key all
/// resolve to [DisabledPushGateway]. The rest of the app keeps running with
/// in-app alerts only.
class FirebasePushGateway implements PushGateway {
  FirebasePushGateway._(
    this._messaging,
    this._local,
    this._localReady,
    this._sync,
    this._taps,
    this._permissionAsked,
  );

  final FirebaseMessaging _messaging;
  final FlutterLocalNotificationsPlugin _local;
  final bool _localReady;
  final PushTokenSync _sync;
  final StreamController<PushTap> _taps;

  bool _permissionAsked;
  bool _disposed = false;
  _InstallationIds? _installationIds;
  String _locale = 'en';
  final List<StreamSubscription<dynamic>> _subs = [];

  @override
  bool get isReady => !_disposed;

  @override
  Stream<PushTap> get taps => _taps.stream;

  /// Builds the gateway, or the disabled one when this build has no Firebase
  /// configuration yet. [initialize] and [preferences] are seams for tests.
  static Future<PushGateway> create({
    PushTokenGateway? tokens,
    Future<void> Function()? initialize,
    Future<SharedPreferences> Function()? preferences,
  }) async {
    try {
      await (initialize ?? _initializeFirebase)();
      // A custom initializer that did not actually create an app is still an
      // unconfigured build.
      if (Firebase.apps.isEmpty) {
        debugPrint('GazDirect: push disabled (Firebase app missing)');
        return const DisabledPushGateway();
      }

      final messaging = FirebaseMessaging.instance;
      final local = FlutterLocalNotificationsPlugin();
      final controller = StreamController<PushTap>.broadcast();
      final localReady = await _initLocalNotifications(local, controller);

      var asked = false;
      try {
        final prefs = await (preferences ?? SharedPreferences.getInstance)();
        asked = prefs.getBool(_permissionAskedKey) ?? false;
      } catch (error) {
        debugPrint('GazDirect: push preference unreadable ($error)');
      }

      final installations = _InstallationIds(messaging)..start();
      final tokenGateway = tokens ?? const DisabledPushTokenGateway();
      final sync = PushTokenSync(
        gateway: tokenGateway,
        readToken: installations.read,
        platform: pushPlatformName(),
      );

      final gateway = FirebasePushGateway._(
        messaging,
        local,
        localReady,
        sync,
        controller,
        asked,
      );
      gateway._installationIds = installations;
      gateway._listen(installations);
      return gateway;
    } catch (error) {
      // No native config, no VAPID key, no FCM support on this platform: the
      // app must still start and order.
      debugPrint('GazDirect: push disabled ($error)');
      return const DisabledPushGateway();
    }
  }

  static Future<void> _initializeFirebase() async {
    if (Firebase.apps.isNotEmpty) return;
    if (kIsWeb) {
      final options = _webOptions();
      if (options == null) {
        throw StateError('Firebase web options are not configured');
      }
      await Firebase.initializeApp(options: options);
      return;
    }
    // Reads google-services.json (Android) / GoogleService-Info.plist (iOS).
    await Firebase.initializeApp();
  }

  /// Web has no google-services.json, so the project values travel as
  /// `--dart-define` flags. Missing ones mean "not configured yet".
  static FirebaseOptions? _webOptions() {
    const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
    const appId = String.fromEnvironment('FIREBASE_APP_ID');
    const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
    const senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
    const authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
    const storageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
    if (apiKey.isEmpty ||
        appId.isEmpty ||
        projectId.isEmpty ||
        senderId.isEmpty) {
      return null;
    }
    return FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: senderId,
      projectId: projectId,
      authDomain: authDomain.isEmpty ? null : authDomain,
      storageBucket: storageBucket.isEmpty ? null : storageBucket,
    );
  }

  static Future<bool> _initLocalNotifications(
    FlutterLocalNotificationsPlugin local,
    StreamController<PushTap> taps,
  ) async {
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await local.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          final tap = _tapFromPayload(response.payload);
          if (tap != null && !taps.isClosed) taps.add(tap);
        },
      );
      return true;
    } catch (error) {
      debugPrint('GazDirect: local notifications unavailable ($error)');
      return false;
    }
  }

  void _listen(_InstallationIds installations) {
    // A rotated installation id is a new row for the same device: the old one
    // keeps its history, the new one is registered for this identity.
    _subs.add(
      installations.changes.listen((_) {
        _sync.forget();
        unawaited(_sync.sync(_locale));
      }),
    );

    _subs.add(
      FirebaseMessaging.onMessage.listen((message) {
        unawaited(_showForeground(message));
      }),
    );

    _subs.add(
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final tap = _tapFromData(message.data);
        if (tap != null && !_taps.isClosed) _taps.add(tap);
      }),
    );

    unawaited(_readInitialMessage());
  }

  Future<void> _readInitialMessage() async {
    try {
      final initial = await _messaging.getInitialMessage();
      if (initial == null) return;
      final tap = _tapFromData(initial.data);
      if (tap != null && !_taps.isClosed) _taps.add(tap);
    } catch (error) {
      debugPrint('GazDirect: push launch message unreadable ($error)');
    }
  }

  Future<void> _showForeground(RemoteMessage message) async {
    if (!_localReady) return;
    final notification = message.notification;
    if (notification == null) return;
    try {
      await _local.show(
        id: notification.hashCode & 0x7fffffff,
        title: notification.title,
        body: notification.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            'Order updates',
            channelDescription: 'Depot, rider and delivery updates',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: jsonEncode(message.data),
      );
    } catch (error) {
      debugPrint('GazDirect: foreground notification failed ($error)');
    }
  }

  @override
  Future<void> ensureRegistered({required String locale}) async {
    if (_disposed) return;
    try {
      if (!_permissionAsked) {
        // Set before awaiting so a double tap cannot prompt twice.
        _permissionAsked = true;
        unawaited(_rememberAsked());
        final settings = await _messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        if (settings.authorizationStatus == AuthorizationStatus.denied) {
          debugPrint('GazDirect: notifications declined by the customer');
          return;
        }
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        await _local
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      }
      await sync(locale: locale, force: true);
    } catch (error) {
      debugPrint('GazDirect: notification permission failed ($error)');
    }
  }

  Future<void> _rememberAsked() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_permissionAskedKey, true);
    } catch (error) {
      debugPrint('GazDirect: push preference not saved ($error)');
    }
  }

  @override
  Future<void> sync({required String locale, bool force = false}) async {
    if (_disposed) return;
    _locale = locale;
    if (force) _sync.forget();
    await _sync.sync(locale);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
    await _installationIds?.dispose();
    await _taps.close();
  }
}

/// Registers this app instance with FCM and follows its installation id.
///
/// The SDK hands the id over on `onRegistered` (and again when it changes), so
/// this waits for the first one after calling `register()` instead of reading
/// a deprecated registration token.
class _InstallationIds {
  _InstallationIds(this._messaging);

  final FirebaseMessaging _messaging;
  final Completer<void> _first = Completer<void>();
  final StreamController<String> _changes = StreamController<String>.broadcast();
  StreamSubscription<String>? _sub;
  String? _current;

  Stream<String> get changes => _changes.stream;

  void start() {
    _sub = _messaging.onRegistered.listen((id) {
      final value = id.trim();
      if (value.isEmpty) return;
      final first = _current == null;
      _current = value;
      if (first) {
        if (!_first.isCompleted) _first.complete();
      } else if (!_changes.isClosed) {
        _changes.add(value);
      }
    });
  }

  /// The id, registering the instance first when it is not known yet.
  Future<String?> read() async {
    final known = _current;
    if (known != null) return known;

    try {
      if (kIsWeb) {
        const vapid = String.fromEnvironment('FIREBASE_VAPID_KEY');
        if (vapid.isEmpty) return null;
        await _messaging.register(vapidKey: vapid);
      } else {
        await _messaging.register();
      }
    } catch (error) {
      debugPrint('GazDirect: FCM registration failed ($error)');
      return null;
    }

    // A slow radio must not hang the caller: 8 seconds, then give up quietly.
    await _first.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {},
    );
    return _current;
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    await _changes.close();
  }
}

PushTap? _tapFromData(Map<String, dynamic> data) {
  final orderId = (data['order_id'] ?? '').toString().trim();
  if (orderId.isEmpty) return null;
  final type = (data['type'] ?? '').toString();
  return PushTap(orderId: orderId, refill: type == 'refill');
}

PushTap? _tapFromPayload(String? payload) {
  if (payload == null || payload.isEmpty) return null;
  try {
    final decoded = jsonDecode(payload);
    if (decoded is! Map) return null;
    return _tapFromData(Map<String, dynamic>.from(decoded));
  } catch (_) {
    return null;
  }
}
