import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// A crash/error line with credentials and customer contact details removed.
class ErrorReport {
  const ErrorReport({
    required this.message,
    required this.stack,
    required this.platform,
    required this.appVersion,
    required this.context,
  });

  final String message;
  final String stack;
  final String platform;
  final String appVersion;
  final String context;

  Map<String, dynamic> toRow() => {
        'message': message,
        'stack': stack,
        'platform': platform,
        'app_version': appVersion,
        'context': context,
      };
}

/// Removes the things that must never leave a phone: phone numbers, e-mail
/// addresses, bearer tokens and JWTs. Also clamps the length, because a stack
/// trace with a giant payload is not more useful.
String sanitizeLogText(String raw, {int limit = 1000}) {
  var text = raw;
  // Cameroonian numbers, with or without the +237 country code.
  text = text.replaceAll(
    RegExp(r'(\+?237)?[\s.\-]?[26](?:[\s.\-]?[0-9]){8}'),
    '[phone]',
  );
  text = text.replaceAll(
    RegExp(r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}'),
    '[email]',
  );
  text = text.replaceAll(
    RegExp(r'eyJ[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]*'),
    '[token]',
  );
  text = text.replaceAll(
    RegExp(
      r'bearer\s+[A-Za-z0-9._\-]{10,}',
      caseSensitive: false,
    ),
    'Bearer [token]',
  );
  text = text.replaceAll(
    RegExp(
      r'(apikey|api_key|token|password|secret)=[^\s&,;]+',
      caseSensitive: false,
    ),
    r'$1=[redacted]',
  );
  text = text.replaceAll(
    RegExp(r'\b(sbp|sk|pk|eyJ)[A-Za-z0-9_\-]{16,}\b'),
    '[secret]',
  );
  if (text.length > limit) text = '${text.substring(0, limit)}…';
  return text;
}

String errorPlatformName() {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    TargetPlatform.macOS => 'macos',
    TargetPlatform.windows => 'windows',
    TargetPlatform.linux => 'linux',
    TargetPlatform.fuchsia => 'unknown',
  };
}

/// Where a report ends up. Every implementation swallows its own failures:
/// reporting must never crash the app it is reporting about.
abstract class ErrorSink {
  Future<void> log(ErrorReport report);
}

/// Stores reports in Supabase. The table's trigger attaches the caller's
/// identity, rate-limits repeats and sanitizes again server-side.
class SupabaseErrorSink implements ErrorSink {
  const SupabaseErrorSink(this._client);

  final SupabaseClient _client;

  @override
  Future<void> log(ErrorReport report) async {
    try {
      await _client.from('app_error_logs').insert(report.toRow());
    } catch (error) {
      debugPrint('GazDirect: error log not stored ($error)');
    }
  }
}

/// Optional Sentry forwarding, enabled with
/// `--dart-define=SENTRY_DSN=https://key@host/project`.
///
/// A tiny envelope sender instead of the full SDK: the app only needs crashes
/// and uncaught errors, not performance tracing or a second global handler.
class SentryErrorSink implements ErrorSink {
  const SentryErrorSink._(this._endpoint, this._authHeader, this._eventUrl);

  final Uri _endpoint;
  final String _authHeader;
  final String _eventUrl;

  /// Null when the DSN is absent or malformed, so a bad define is a no-op.
  static SentryErrorSink? fromEnvironment() =>
      fromDsn(const String.fromEnvironment('SENTRY_DSN'));

  static SentryErrorSink? fromDsn(String dsn) {
    final trimmed = dsn.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return null;
    }
    final project = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    final key = uri.userInfo.split(':').first;
    if (project.isEmpty || key.isEmpty) return null;
    return SentryErrorSink._(
      Uri.parse('https://${uri.host}/api/$project/envelope/'),
      'Sentry sentry_version=7, sentry_key=$key, sentry_client=gazdirect/1.0',
      'https://${uri.host}/api/$project/store/',
    );
  }

  @override
  Future<void> log(ErrorReport report) async {
    final eventId = _eventId();
    final envelope = [
      jsonEncode({
        'event_id': eventId,
        'sent_at': DateTime.now().toUtc().toIso8601String(),
      }),
      jsonEncode({'type': 'event', 'content_type': 'application/json'}),
      jsonEncode({
        'event_id': eventId,
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'platform': 'other',
        'level': 'error',
        'logger': 'gazdirect',
        'environment': kReleaseMode ? 'production' : 'development',
        if (report.appVersion.isNotEmpty) 'release': report.appVersion,
        'exception': {
          'values': [
            {'type': 'Exception', 'value': report.message},
          ],
        },
        'extra': {'stack': report.stack, 'context': report.context},
      }),
    ].join('\n');

    try {
      final response = await http
          .post(
            _endpoint,
            headers: {
              'Content-Type': 'application/x-sentry-envelope',
              'X-Sentry-Auth': _authHeader,
            },
            body: envelope,
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode >= 300) {
        debugPrint('GazDirect: sentry rejected the report '
            '(${response.statusCode} $_eventUrl)');
      }
    } catch (error) {
      debugPrint('GazDirect: sentry unreachable ($error)');
    }
  }

  static String _eventId() {
    final random = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}

/// Captures Flutter framework errors and uncaught async errors, sanitizes them
/// once, deduplicates repeats and forwards to every configured sink.
class ErrorReporter {
  ErrorReporter({this.context = 'app'});

  /// Shown as `context` on each row, e.g. `app` or a screen name.
  final String context;

  final List<ErrorSink> _sinks = [];
  final List<ErrorReport> _pending = [];
  final Map<String, DateTime> _recent = {};
  bool _installed = false;

  /// At most one identical report per minute, 20 reports per five minutes.
  static const Duration _duplicateWindow = Duration(minutes: 1);
  static const Duration _rateWindow = Duration(minutes: 5);
  static const int _rateLimit = 20;
  static const int _maxPending = 20;

  void addSink(ErrorSink sink) {
    _sinks.add(sink);
    if (_pending.isEmpty) return;
    final queued = List<ErrorReport>.of(_pending);
    _pending.clear();
    for (final report in queued) {
      unawaited(_deliver(report));
    }
  }

  /// Hooks Flutter's two global handlers. Call once, as early as possible.
  void install() {
    if (_installed) return;
    _installed = true;
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (previous != null) {
        previous(details);
      } else {
        FlutterError.presentError(details);
      }
      unawaited(report(details.exception, details.stack));
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      unawaited(report(error, stack));
      return true;
    };
  }

  Future<void> report(
    Object error,
    StackTrace? stack, {
    String? context,
  }) async {
    final message = sanitizeLogText(error.toString());
    if (message.isEmpty) return;
    final now = DateTime.now();
    final seen = _recent[message];
    if (seen != null && now.difference(seen) < _duplicateWindow) return;
    if (_recent.length >= 80) _recent.remove(_recent.keys.first);
    _recent[message] = now;

    final report = ErrorReport(
      message: message,
      stack: sanitizeLogText(stack?.toString() ?? '', limit: 4000),
      platform: errorPlatformName(),
      appVersion: const String.fromEnvironment('APP_VERSION'),
      context: context ?? this.context,
    );

    if (_sinks.isEmpty) {
      // Supabase may not be reachable yet; keep the first few for later.
      if (_pending.length >= _maxPending) _pending.removeAt(0);
      _pending.add(report);
      return;
    }
    await _deliver(report);
  }

  Future<void> _deliver(ErrorReport report) async {
    if (_sinks.isEmpty) return;
    final cutoff = DateTime.now().subtract(_rateWindow);
    final recent = _delivered.where((at) => at.isAfter(cutoff)).toList();
    _delivered
      ..clear()
      ..addAll(recent);
    if (_delivered.length >= _rateLimit) return;
    _delivered.add(DateTime.now());
    for (final sink in _sinks) {
      try {
        await sink.log(report);
      } catch (error) {
        debugPrint('GazDirect: error sink failed ($error)');
      }
    }
  }

  final List<DateTime> _delivered = [];
}
