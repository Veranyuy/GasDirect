/// Launch switches that can be changed at build time.
///
/// Default is the Saturday cash-on-delivery launch: MTN MoMo and Orange Money
/// stay in the codebase but are not offered or executed. Enable them with:
///
///   flutter build apk --dart-define=ENABLE_MOBILE_MONEY=true
///
/// The same flag must be set for `flutter run` when testing mobile money.
const bool kEnableMobileMoney = bool.fromEnvironment(
  'ENABLE_MOBILE_MONEY',
  defaultValue: false,
);
