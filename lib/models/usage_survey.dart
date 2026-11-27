import 'dart:math' as math;

/// How much a household cooks, expressed as gas burned per person per day.
///
/// Calibrated so a 12.5 kg cylinder lasts roughly six weeks for light use,
/// four weeks for daily cooking and three weeks for heavy use in a family of
/// four — the range Buea and Limbe households report.
enum CookingFrequency {
  light('light', 0.07),
  regular('regular', 0.105),
  heavy('heavy', 0.14);

  const CookingFrequency(this.id, this.kgPerPersonPerDay);

  final String id;
  final double kgPerPersonPerDay;

  static CookingFrequency fromId(String? id) => values.firstWhere(
        (frequency) => frequency.id == id,
        orElse: () => CookingFrequency.regular,
      );
}

/// Answers from the gas setup survey. Its presence in [AppState] is the opt-in:
/// no survey, no gauge.
class UsageSurvey {
  const UsageSurvey({
    required this.frequency,
    required this.sizeKg,
    required this.householdSize,
    required this.lastRefillAt,
  });

  /// Sizes the catalogue currently sells.
  static const List<double> cylinderSizes = [6, 12.5];

  final CookingFrequency frequency;
  final double sizeKg;
  final int householdSize;
  final DateTime lastRefillAt;

  /// Gas burned across the whole household per day.
  double get dailyKg =>
      frequency.kgPerPersonPerDay * householdSize.clamp(1, 20);

  UsageSurvey copyWith({
    CookingFrequency? frequency,
    double? sizeKg,
    int? householdSize,
    DateTime? lastRefillAt,
  }) =>
      UsageSurvey(
        frequency: frequency ?? this.frequency,
        sizeKg: sizeKg ?? this.sizeKg,
        householdSize: householdSize ?? this.householdSize,
        lastRefillAt: lastRefillAt ?? this.lastRefillAt,
      );

  Map<String, dynamic> toJson() => {
        'frequency': frequency.id,
        'size_kg': sizeKg,
        'household_size': householdSize,
        'last_refill_at': lastRefillAt.toIso8601String(),
      };

  /// Returns null for anything incomplete, so a corrupt entry reads as "no
  /// survey" instead of drawing a gauge from bad numbers.
  static UsageSurvey? fromJson(Map<String, dynamic> json) {
    final size = (json['size_kg'] as num?)?.toDouble();
    final household = (json['household_size'] as num?)?.toInt();
    final refill = DateTime.tryParse(json['last_refill_at'] as String? ?? '');
    if (size == null || size <= 0 || household == null || refill == null) {
      return null;
    }
    return UsageSurvey(
      frequency: CookingFrequency.fromId(json['frequency'] as String?),
      sizeKg: size,
      householdSize: household.clamp(1, 20),
      lastRefillAt: refill,
    );
  }
}

enum GasLevel { healthy, warning, urgent }

/// A point-in-time estimate of how much gas is left in the cylinder.
///
/// The burn rate is a model, not a sensor reading: the UI never presents it as
/// measured, always as an estimate.
class GasDepletion {
  const GasDepletion({
    required this.survey,
    required this.fraction,
    required this.daysLeft,
    required this.totalDays,
    required this.projection,
  });

  factory GasDepletion.estimate(UsageSurvey survey, DateTime now) {
    final daily = survey.dailyKg;
    final elapsedDays =
        now.difference(survey.lastRefillAt).inMinutes / Duration.minutesPerDay;
    final used = daily * math.max(0.0, elapsedDays);
    final remaining = (survey.sizeKg - used).clamp(0.0, survey.sizeKg);
    final fraction = remaining / survey.sizeKg;
    final daysLeft = daily <= 0 ? 0.0 : remaining / daily;
    final projection = <double>[
      for (var day = 0; day <= projectionDays; day++)
        ((remaining - daily * day) / survey.sizeKg).clamp(0.0, 1.0),
    ];
    return GasDepletion(
      survey: survey,
      fraction: fraction,
      daysLeft: daysLeft,
      totalDays: daily <= 0 ? 0 : survey.sizeKg / daily,
      projection: projection,
    );
  }

  /// Days drawn in the sparkline, today included.
  static const int projectionDays = 14;

  final UsageSurvey survey;
  final double fraction;
  final double daysLeft;
  final double totalDays;

  /// Remaining fraction for today and the next [projectionDays] days.
  final List<double> projection;

  int get percent => (fraction * 100).round();
  bool get isLow => level == GasLevel.urgent;

  GasLevel get level => fraction >= 0.5
      ? GasLevel.healthy
      : fraction >= 0.25
          ? GasLevel.warning
          : GasLevel.urgent;
}
