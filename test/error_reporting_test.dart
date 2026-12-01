import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/error_reporting.dart';

class _FakeSink implements ErrorSink {
  final List<ErrorReport> reports = [];

  @override
  Future<void> log(ErrorReport report) async => reports.add(report);
}

void main() {
  group('sanitizing', () {
    test('removes phone numbers, e-mails and tokens', () {
      final clean = sanitizeLogText(
        'delivery to +237 677 12 34 56 failed, call 699112233, '
        'mail nadege@example.com, auth Bearer abcdef1234567890, '
        'jwt eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.c2lnbmF0dXJl',
      );

      expect(clean, contains('[phone]'));
      expect(clean, isNot(contains('677 12 34 56')));
      expect(clean, isNot(contains('699112233')));
      expect(clean, contains('[email]'));
      expect(clean, isNot(contains('nadege@example.com')));
      expect(clean, isNot(contains('abcdef1234567890')));
      expect(clean, contains('[token]'));
    });

    test('removes query-string credentials', () {
      final clean = sanitizeLogText(
        'GET /rest?apikey=sb_secret_value&token=abcdef123456 failed',
      );
      expect(clean, isNot(contains('sb_secret_value')));
      expect(clean, isNot(contains('abcdef123456')));
      expect(clean, contains('[redacted]'));
    });

    test('clamps the message length', () {
      final clean = sanitizeLogText('x' * 5000);
      expect(clean.length, lessThanOrEqualTo(1001));
    });
  });

  group('reporter', () {
    test('forwards one sanitized report per repeated error', () async {
      final sink = _FakeSink();
      final reporter = ErrorReporter(context: 'checkout')..addSink(sink);

      await reporter.report(StateError('boom 677123456'), StackTrace.current);
      await reporter.report(StateError('boom 677123456'), StackTrace.current);

      expect(sink.reports, hasLength(1));
      expect(sink.reports.single.message, contains('[phone]'));
      expect(sink.reports.single.context, 'checkout');
      expect(sink.reports.single.stack, isNotEmpty);
    });

    test('holds reports until a sink is attached', () async {
      final reporter = ErrorReporter();
      await reporter.report('startup crash', null);

      final sink = _FakeSink();
      reporter.addSink(sink);
      await Future<void>.delayed(Duration.zero);

      expect(sink.reports, hasLength(1));
      expect(sink.reports.single.message, 'startup crash');
    });

    test('caps a crash loop at twenty reports per five minutes', () async {
      final sink = _FakeSink();
      final reporter = ErrorReporter()..addSink(sink);

      for (var i = 0; i < 30; i++) {
        await reporter.report('distinct failure $i', null);
      }

      expect(sink.reports, hasLength(20));
    });

    test('an empty error is ignored', () async {
      final sink = _FakeSink();
      final reporter = ErrorReporter()..addSink(sink);

      await reporter.report('', null);
      expect(sink.reports, isEmpty);
    });
  });

  group('sentry', () {
    test('a valid DSN builds a sink, malformed ones are ignored', () {
      expect(
        SentryErrorSink.fromDsn('https://publickey@sentry.example.com/42'),
        isNotNull,
      );
      expect(SentryErrorSink.fromDsn(''), isNull);
      expect(SentryErrorSink.fromDsn('not a dsn'), isNull);
      expect(SentryErrorSink.fromDsn('http://insecure.example.com/42'), isNull);
    });
  });
}
